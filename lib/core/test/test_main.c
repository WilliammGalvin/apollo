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

  apollo_status_t st;
  apollo_device_t *dev = apollo_device_open(r, "fakeplug", "ignored", 0, 0, &st);
  assert(dev != NULL && st == APOLLO_OK);
  apollo_value_t on = {1};
  assert(apollo_device_invoke(dev, "power", &on, 1) == APOLLO_OK);
  /* fake driver recorded the command; read it via the plugin's own export */
  void *fh = dlopen("build/test-fixtures/libapollo_fakeplug.so", RTLD_NOW);
  assert(fh != NULL);
  const char *(*fake_last)(void) = (const char *(*)(void))dlsym(fh, "fake_last_command");
  assert(fake_last && strcmp(fake_last(), "on") == 0);
  apollo_value_t bad = {7};
  assert(apollo_device_invoke(dev, "power", &bad, 1) == APOLLO_ERR_INVALID_ARG);
  assert(apollo_device_invoke(dev, "brightness", &on, 1) == APOLLO_ERR_UNSUPPORTED);
  assert(apollo_device_invoke(dev, "flaky", &on, 1) == APOLLO_ERR_TIMEOUT);
  apollo_device_t *nope = apollo_device_open(r, "nosuchdriver", "x", 0, 0, &st);
  assert(nope == NULL && st == APOLLO_ERR_UNSUPPORTED);
  apollo_device_close(dev);
  apollo_registry_free(r);
  return 0;
}
