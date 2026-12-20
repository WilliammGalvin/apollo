#pragma once

#include "apollo/registry.h"

/* Internal accessors for the scheduler; not installed/public ABI. */
const apollo_plugin_descriptor_t *apollo_device_driver(apollo_device_t *d);
int apollo_device_settle_ms(apollo_device_t *d);
const apollo_capability_t *apollo_device_find_capability(apollo_device_t *d,
                                                        const char *capability);
