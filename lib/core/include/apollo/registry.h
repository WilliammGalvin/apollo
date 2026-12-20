#pragma once

#include <stddef.h>
#include "apollo/driver.h"

#ifdef __cplusplus
extern "C" {
#endif

typedef struct apollo_registry apollo_registry_t;
apollo_registry_t *apollo_registry_new(void);
void apollo_registry_free(apollo_registry_t *r); /* never dlcloses */
apollo_status_t apollo_registry_load_plugin(apollo_registry_t *r, const char *so_path);
apollo_status_t apollo_registry_load_directory(apollo_registry_t *r, const char *dir);
const apollo_plugin_descriptor_t *apollo_registry_find_driver(apollo_registry_t *r, const char *name);
size_t apollo_registry_driver_count(apollo_registry_t *r);

typedef struct apollo_device apollo_device_t;
apollo_device_t *apollo_device_open(apollo_registry_t *r, const char *driver,
    const char *address, int port, int settle_ms, apollo_status_t *status);
apollo_status_t apollo_device_invoke(apollo_device_t *d, const char *capability,
    const apollo_value_t *args, int argc);
apollo_status_t apollo_device_discover(apollo_registry_t *r, const char *driver,
    apollo_discovery_sink sink, void *user);
void apollo_device_close(apollo_device_t *d);

#ifdef __cplusplus
}
#endif
