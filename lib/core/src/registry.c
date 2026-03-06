#include "apollo/registry.h"
#include "apollo/light.h"
#include <stdio.h>
#include <string.h>

#define MAX_CONNECTORS 32

static struct {
  const char *name;
  connector_factory factory;
} registry[MAX_CONNECTORS];

static int registry_count = 0;

void apollo_register_connector(const char *name, connector_factory factory) {
  if (registry_count < MAX_CONNECTORS) {
    registry[registry_count].name = name;
    registry[registry_count].factory = factory;
    registry_count++;
  }
}

apollo_connector_t *apollo_create_connector(const char *name) {
  for (int i = 0; i < registry_count; ++i) {
    if (strcmp(registry[i].name, name) == 0) {
      return registry[i].factory();
    }
  }

  fprintf(stderr, "Unknown connector: %s\n", name);
  return NULL;
}
