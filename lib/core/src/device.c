#include "registry_internal.h"
#include "device_internal.h"
#include <stdlib.h>
#include <string.h>

struct apollo_device {
  const apollo_plugin_descriptor_t *driver;
  apollo_connector_t *connector;
  int settle_ms;
};

apollo_device_t *apollo_device_open(apollo_registry_t *r, const char *driver,
                                    const char *address, int port, int settle_ms,
                                    apollo_status_t *status) {
  const apollo_plugin_descriptor_t *d =
      driver ? apollo_registry_find_driver(r, driver) : NULL;
  if (!d) {
    if (status) *status = APOLLO_ERR_UNSUPPORTED;
    return NULL;
  }
  if (settle_ms < 0 || port < 0 || port > 65535) {
    if (status) *status = APOLLO_ERR_INVALID_ARG;
    return NULL;
  }
  int use_port = port == 0 ? d->default_port : port;
  apollo_connector_t *c = d->create(address ? address : "", use_port);
  if (!c || !c->send_command) {
    if (c) {
      if (c->destroy) c->destroy(c->ctx);
      free(c);
    }
    if (status) *status = APOLLO_ERR_INVALID_PLUGIN;
    return NULL;
  }
  apollo_device_t *dev = calloc(1, sizeof(*dev));
  if (!dev) {
    if (c->destroy) c->destroy(c->ctx);
    free(c);
    if (status) *status = APOLLO_ERR_INVALID_PLUGIN;
    return NULL;
  }
  dev->driver = d;
  dev->connector = c;
  dev->settle_ms = settle_ms;
  if (status) *status = APOLLO_OK;
  return dev;
}

const apollo_plugin_descriptor_t *apollo_device_driver(apollo_device_t *d) {
  return d ? d->driver : NULL;
}

int apollo_device_settle_ms(apollo_device_t *d) {
  return d ? d->settle_ms : 0;
}

const apollo_capability_t *apollo_device_find_capability(apollo_device_t *d,
                                                        const char *capability) {
  if (!d || !capability) return NULL;
  for (size_t i = 0; i < d->driver->capability_count; i++)
    if (strcmp(d->driver->capabilities[i].id, capability) == 0)
      return &d->driver->capabilities[i];
  return NULL;
}

apollo_status_t apollo_device_invoke(apollo_device_t *d, const char *capability,
                                     const apollo_value_t *args, int argc) {
  if (!d || !capability || argc < 0 || (argc > 0 && !args))
    return APOLLO_ERR_INVALID_ARG;
  const apollo_capability_t *cap = apollo_device_find_capability(d, capability);
  if (!cap) return APOLLO_ERR_UNSUPPORTED;
  if (argc != cap->arg_count) return APOLLO_ERR_INVALID_ARG;
  for (int i = 0; i < argc; i++)
    if (args[i].integer < cap->args[i].min || args[i].integer > cap->args[i].max)
      return APOLLO_ERR_INVALID_ARG;
  char cmd[512];
  if (cap->build(d->connector->ctx, args, argc, cmd, sizeof cmd) < 0)
    return APOLLO_ERR_SEND;
  char response[4096];
  int ret = d->connector->send_command(d->connector->ctx, cmd, response,
                                       sizeof response);
  if (ret < 0) return (apollo_status_t)ret;
  return APOLLO_OK;
}

apollo_status_t apollo_device_discover(apollo_registry_t *r, const char *driver,
                                       apollo_discovery_sink sink, void *user) {
  const apollo_plugin_descriptor_t *d =
      driver ? apollo_registry_find_driver(r, driver) : NULL;
  if (!d) return APOLLO_ERR_UNSUPPORTED;
  if (!d->discover) return APOLLO_ERR_UNSUPPORTED;
  int ret = d->discover(sink, user);
  return ret < 0 ? (apollo_status_t)ret : APOLLO_OK;
}

void apollo_device_close(apollo_device_t *d) {
  if (!d) return;
  if (d->connector && d->connector->destroy) d->connector->destroy(d->connector->ctx);
  free(d->connector);
  free(d);
}
