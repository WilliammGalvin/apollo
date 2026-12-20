#include "registry_internal.h"
#include <stdlib.h>
#include <string.h>

apollo_registry_t *apollo_registry_new(void) {
  return calloc(1, sizeof(apollo_registry_t));
}

void apollo_registry_free(apollo_registry_t *r) {
  if (!r) return;
  for (size_t i = 0; i < r->count; i++) free(r->entries[i].name);
  free(r->entries);
  free(r);
}

apollo_status_t apollo_registry_load_plugin(apollo_registry_t *r, const char *so_path) {
  if (!r || !so_path) return APOLLO_ERR_INVALID_PLUGIN;
  return apollo_load_plugin_file(r, so_path);
}

const apollo_plugin_descriptor_t *apollo_registry_find_driver(apollo_registry_t *r, const char *name) {
  if (!r || !name) return NULL;
  for (size_t i = 0; i < r->count; i++)
    if (strcmp(r->entries[i].name, name) == 0) return r->entries[i].descriptor;
  return NULL;
}

size_t apollo_registry_driver_count(apollo_registry_t *r) {
  return r ? r->count : 0;
}
