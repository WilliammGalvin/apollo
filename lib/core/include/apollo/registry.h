#pragma once
#include "apollo/light.h"

typedef apollo_connector_t *(*connector_factory)(void);

void apollo_register_connector(const char *name, connector_factory factory);
apollo_connector_t *apollo_create_connector(const char *name);
