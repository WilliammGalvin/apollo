#include "registry_internal.h"
#include <stdlib.h>
#include <string.h>

apollo_registry_t *apollo_registry_new(void) {
  apollo_registry_t *r = calloc(1, sizeof(apollo_registry_t));
  if (!r) return NULL;
  pthread_mutex_init(&r->mu, NULL);
  return r;
}

void apollo_registry_free(apollo_registry_t *r) {
  if (!r) return;
  for (size_t i = 0; i < r->count; i++) free(r->entries[i].name);
  free(r->entries);
  pthread_mutex_destroy(&r->mu);
  free(r);
}

apollo_status_t apollo_registry_load_plugin(apollo_registry_t *r, const char *so_path) {
  if (!r || !so_path) return APOLLO_ERR_INVALID_ARG;
  return apollo_load_plugin_file(r, so_path);
}

const apollo_plugin_descriptor_t *apollo_registry_find_driver_locked(
    apollo_registry_t *r, const char *name) {
  if (!r || !name) return NULL;
  for (size_t i = 0; i < r->count; i++)
    if (r->entries[i].name && strcmp(r->entries[i].name, name) == 0)
      return r->entries[i].descriptor;
  return NULL;
}

const apollo_plugin_descriptor_t *apollo_registry_find_driver(apollo_registry_t *r, const char *name) {
  if (!r || !name) return NULL;
  pthread_mutex_lock(&r->mu);
  const apollo_plugin_descriptor_t *d = apollo_registry_find_driver_locked(r, name);
  pthread_mutex_unlock(&r->mu);
  return d;
}

size_t apollo_registry_driver_count(apollo_registry_t *r) {
  if (!r) return 0;
  pthread_mutex_lock(&r->mu);
  size_t n = r->count;
  pthread_mutex_unlock(&r->mu);
  return n;
}
