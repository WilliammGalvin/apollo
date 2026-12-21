#include "registry_internal.h"
#include <dirent.h>
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef const apollo_plugin_descriptor_t *(*entry_fn)(void);

/* Upper bound on declared capabilities: a descriptor is untrusted
 * input, and the validation loop itself must never walk off the
 * plugin's array chasing a huge claimed count. */
#define APOLLO_MAX_CAPABILITIES 64

static int cmp_str(const void *a, const void *b) {
  return strcmp(*(char *const *)a, *(char *const *)b);
}

apollo_status_t apollo_load_plugin_file(apollo_registry_t *r, const char *path) {
  void *handle = dlopen(path, RTLD_NOW | RTLD_LOCAL);
  if (!handle) return APOLLO_ERR_INVALID_PLUGIN;
  entry_fn entry = (entry_fn)dlsym(handle, "apollo_driver_entry");
  if (!entry) { dlclose(handle); return APOLLO_ERR_INVALID_PLUGIN; }
  const apollo_plugin_descriptor_t *d = entry();
  if (!d) { dlclose(handle); return APOLLO_ERR_INVALID_PLUGIN; }
  /* Trust nothing beyond abi_version/struct_size until they check out. */
  if (d->abi_version != APOLLO_PLUGIN_ABI_VERSION) { dlclose(handle); return APOLLO_ERR_ABI; }
  if (d->struct_size < sizeof(apollo_plugin_descriptor_t)) { dlclose(handle); return APOLLO_ERR_ABI; }
  if (!d->name || !d->name[0] || !d->create || !d->endpoint_kind ||
      d->threading < APOLLO_THREADING_SERIAL ||
      d->threading > APOLLO_THREADING_PARALLEL ||
      d->default_port < 0 || d->default_port > 65535 ||
      d->capability_count > APOLLO_MAX_CAPABILITIES ||
      (d->capability_count > 0 && !d->capabilities)) {
    dlclose(handle);
    return APOLLO_ERR_INVALID_PLUGIN;
  }
  for (size_t i = 0; i < d->capability_count; i++) {
    const apollo_capability_t *c = &d->capabilities[i];
    if (!c->id || !c->id[0] || !c->build || c->arg_count < 0 ||
        c->arg_count > 3 || c->settle_ms < 0) {
      dlclose(handle);
      return APOLLO_ERR_INVALID_PLUGIN;
    }
    for (size_t k = 0; k < i; k++)
      if (strcmp(d->capabilities[k].id, c->id) == 0) {
        dlclose(handle);
        return APOLLO_ERR_INVALID_PLUGIN;
      }
    for (int a = 0; a < c->arg_count; a++)
      if (c->args[a].min > c->args[a].max) {
        dlclose(handle);
        return APOLLO_ERR_INVALID_PLUGIN;
      }
  }
  pthread_mutex_lock(&r->mu);
  if (apollo_registry_find_driver_locked(r, d->name)) {
    pthread_mutex_unlock(&r->mu);
    dlclose(handle);
    return APOLLO_ERR_INVALID_PLUGIN;
  }
  if (r->count == r->capacity) {
    size_t ncap = r->capacity ? r->capacity * 2 : 8;
    apollo_registry_entry_t *ne = realloc(r->entries, ncap * sizeof(*ne));
    if (!ne) {
      pthread_mutex_unlock(&r->mu);
      dlclose(handle);
      return APOLLO_ERR_INVALID_PLUGIN;
    }
    r->entries = ne;
    r->capacity = ncap;
  }
  char *name_copy = strdup(d->name);
  if (!name_copy) {
    pthread_mutex_unlock(&r->mu);
    dlclose(handle);
    return APOLLO_ERR_INVALID_PLUGIN;
  }
  r->entries[r->count].name = name_copy;
  r->entries[r->count].descriptor = d;
  r->entries[r->count].dl_handle = handle;
  r->count++;
  pthread_mutex_unlock(&r->mu);
  return APOLLO_OK;
}

apollo_status_t apollo_registry_load_directory(apollo_registry_t *r, const char *dir) {
  if (!r || !dir) return APOLLO_ERR_INVALID_ARG;
  DIR *dp = opendir(dir);
  if (!dp) return APOLLO_ERR_INVALID_PLUGIN;
  char **names = NULL;
  size_t count = 0, cap = 0;
  struct dirent *de;
  apollo_status_t first_err = APOLLO_OK;
  while ((de = readdir(dp)) != NULL) {
    size_t len = strlen(de->d_name);
    if (len > 3 && strcmp(de->d_name + len - 3, ".so") == 0) {
      if (count == cap) {
        cap = cap ? cap * 2 : 8;
        char **nn = realloc(names, cap * sizeof(*nn));
        if (!nn) { first_err = APOLLO_ERR_INVALID_PLUGIN; break; }
        names = nn;
      }
      names[count] = strdup(de->d_name);
      if (!names[count]) { first_err = APOLLO_ERR_INVALID_PLUGIN; break; }
      count++;
    }
  }
  closedir(dp);
  if (count > 1) qsort(names, count, sizeof(*names), cmp_str);
  for (size_t i = 0; i < count; i++) {
    size_t plen = strlen(dir) + 1 + strlen(names[i]) + 1;
    char *path = malloc(plen);
    if (!path) {
      if (first_err == APOLLO_OK) first_err = APOLLO_ERR_INVALID_PLUGIN;
      free(names[i]);
      continue;
    }
    snprintf(path, plen, "%s/%s", dir, names[i]);
    apollo_status_t st = apollo_load_plugin_file(r, path);
    if (st != APOLLO_OK && first_err == APOLLO_OK) first_err = st;
    free(path);
    free(names[i]);
  }
  free(names);
  return first_err;
}
