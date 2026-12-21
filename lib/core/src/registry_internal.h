#pragma once

#include "apollo/registry.h"
#include <pthread.h>

typedef struct apollo_registry_entry {
  char *name;
  const apollo_plugin_descriptor_t *descriptor;
  void *dl_handle; /* intentionally never dlclosed */
} apollo_registry_entry_t;

struct apollo_registry {
  pthread_mutex_t mu; /* guards entries/count/capacity */
  apollo_registry_entry_t *entries;
  size_t count;
  size_t capacity;
}; /* append-only: entries are never removed or reordered after insert */

/* Implemented in loader.c. Returns APOLLO_OK and registers the plugin,
 * or a negative status without registering it. */
apollo_status_t apollo_load_plugin_file(apollo_registry_t *r, const char *path);

/* Caller must hold r->mu. */
const apollo_plugin_descriptor_t *apollo_registry_find_driver_locked(
    apollo_registry_t *r, const char *name);
