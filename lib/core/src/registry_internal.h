#pragma once

#include "apollo/registry.h"

typedef struct apollo_registry_entry {
  char *name;
  const apollo_plugin_descriptor_t *descriptor;
  void *dl_handle; /* intentionally never dlclosed */
} apollo_registry_entry_t;

struct apollo_registry {
  apollo_registry_entry_t *entries;
  size_t count;
  size_t capacity;
};

/* Implemented in loader.c. Returns APOLLO_OK and registers the plugin,
 * or a negative status without registering it. */
apollo_status_t apollo_load_plugin_file(apollo_registry_t *r, const char *path);
