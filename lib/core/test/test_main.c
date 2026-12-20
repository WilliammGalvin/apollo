#include "apollo/driver.h"
#include "apollo/registry.h"
#include <assert.h>
#include <dlfcn.h>
#include <string.h>

const char *fake_last_command(void);

int main(void) {
  assert(APOLLO_PLUGIN_ABI_VERSION == 1);
  assert(APOLLO_ERR_UNSUPPORTED == -4 && APOLLO_ERR_ABI == -6);
  apollo_plugin_descriptor_t d0 = {0};
  assert(d0.discover == NULL);

  apollo_registry_t *r = apollo_registry_new();
  assert(r != NULL);
  assert(apollo_registry_load_plugin(r, "build/test-fixtures/libapollo_fakeplug.so") == APOLLO_OK);
  const apollo_plugin_descriptor_t *d = apollo_registry_find_driver(r, "fakeplug");
  assert(d != NULL && d->capability_count >= 1);
  assert(d->capabilities[0].id && strcmp(d->capabilities[0].id, "power") == 0);
  assert(apollo_registry_load_plugin(r, "/nonexistent.so") == APOLLO_ERR_INVALID_PLUGIN);
  apollo_registry_free(r);
  return 0;
}
