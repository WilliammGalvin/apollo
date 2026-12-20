#include "registry_internal.h"
#include <dirent.h>
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef const apollo_plugin_descriptor_t *(*entry_fn)(void);

static int cmp_str(const void *a, const void *b) {
  return strcmp(*(char *const *)a, *(char *const *)b);
}

apollo_status_t apollo_load_plugin_file(apollo_registry_t *r, const char *path) {
  void *handle = dlopen(path, RTLD_NOW | RTLD_LOCAL);
  if (!handle) return APOLLO_ERR_INVALID_PLUGIN;
  entry_fn entry = (entry_fn)dlsym(handle, "apollo_driver_entry");
  if (!entry) return APOLLO_ERR_INVALID_PLUGIN;
  const apollo_plugin_descriptor_t *d = entry();
  if (!d) return APOLLO_ERR_INVALID_PLUGIN;
  /* Trust nothing beyond abi_version/struct_size until they check out. */
  if (d->abi_version != APOLLO_PLUGIN_ABI_VERSION) return APOLLO_ERR_ABI;
  if (d->struct_size < sizeof(apollo_plugin_descriptor_t)) return APOLLO_ERR_ABI;
  if (!d->name || !d->name[0] || !d->create) return APOLLO_ERR_INVALID_PLUGIN;
  if (d->capability_count > 0 && !d->capabilities) return APOLLO_ERR_INVALID_PLUGIN;
  for (size_t i = 0; i < d->capability_count; i++) {
    const apollo_capability_t *c = &d->capabilities[i];
    if (!c->id || !c->build || c->arg_count < 0 || c->arg_count > 3)
      return APOLLO_ERR_INVALID_PLUGIN;
    for (int a = 0; a < c->arg_count; a++)
      if (c->args[a].min > c->args[a].max) return APOLLO_ERR_INVALID_PLUGIN;
  }
  if (apollo_registry_find_driver(r, d->name)) return APOLLO_ERR_INVALID_PLUGIN;
  if (r->count == r->capacity) {
    size_t ncap = r->capacity ? r->capacity * 2 : 8;
    apollo_registry_entry_t *ne = realloc(r->entries, ncap * sizeof(*ne));
    if (!ne) return APOLLO_ERR_INVALID_PLUGIN;
    r->entries = ne;
    r->capacity = ncap;
  }
  r->entries[r->count].name = strdup(d->name);
  r->entries[r->count].descriptor = d;
  r->entries[r->count].dl_handle = handle;
  r->count++;
  return APOLLO_OK;
}

apollo_status_t apollo_registry_load_directory(apollo_registry_t *r, const char *dir) {
  if (!r || !dir) return APOLLO_ERR_INVALID_PLUGIN;
  DIR *dp = opendir(dir);
  if (!dp) return APOLLO_ERR_INVALID_PLUGIN;
  char **names = NULL;
  size_t count = 0, cap = 0;
  struct dirent *de;
  while ((de = readdir(dp)) != NULL) {
    size_t len = strlen(de->d_name);
    if (len > 3 && strcmp(de->d_name + len - 3, ".so") == 0) {
      if (count == cap) {
        cap = cap ? cap * 2 : 8;
        names = realloc(names, cap * sizeof(*names));
      }
      names[count++] = strdup(de->d_name);
    }
  }
  closedir(dp);
  qsort(names, count, sizeof(*names), cmp_str);
  for (size_t i = 0; i < count; i++) {
    size_t plen = strlen(dir) + 1 + strlen(names[i]) + 1;
    char *path = malloc(plen);
    snprintf(path, plen, "%s/%s", dir, names[i]);
    (void)apollo_load_plugin_file(r, path);
    free(path);
    free(names[i]);
  }
  free(names);
  return APOLLO_OK;
}
