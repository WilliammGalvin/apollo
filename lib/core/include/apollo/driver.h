#pragma once

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#define APOLLO_PLUGIN_ABI_VERSION 1

typedef enum {
  APOLLO_OK = 0,
  APOLLO_ERR_CONNECT = -1,
  APOLLO_ERR_SEND = -2,
  APOLLO_ERR_TIMEOUT = -3,
  APOLLO_ERR_UNSUPPORTED = -4,
  APOLLO_ERR_INVALID_PLUGIN = -5,
  APOLLO_ERR_ABI = -6,
  APOLLO_ERR_INVALID_ARG = -7,
  APOLLO_ERR_CANCELLED = -8
} apollo_status_t;

typedef struct { int32_t integer; } apollo_value_t;

typedef void (*apollo_discovery_sink)(void *user, const char *name,
                                      const char *address, int port);

typedef struct apollo_capability {
  const char *id;
  int arg_count;
  struct { int min, max; } args[3];
  int settle_ms;
  int (*build)(void *ctx, const apollo_value_t *args, int argc,
               char *buf, int max_len);
} apollo_capability_t;

typedef enum {
  APOLLO_THREADING_SERIAL = 0,
  APOLLO_THREADING_PER_DEVICE = 1,
  APOLLO_THREADING_PARALLEL = 2
} apollo_threading_t;

/* Ownership: create() returns a heap-allocated connector; the core
 * calls destroy(ctx) (which frees ctx only) and then free()s the
 * connector struct itself when the device closes. Never return a
 * static or stack connector. */
typedef struct apollo_connector {
  void *ctx;
  void (*destroy)(void *ctx);
  int (*send_command)(void *ctx, const char *cmd, char *response, int max_len);
} apollo_connector_t;

typedef struct apollo_plugin_descriptor {
  uint32_t abi_version;
  uint32_t struct_size;
  const char *name;
  const char *endpoint_kind;
  int default_port;
  int threading; /* apollo_threading_t */
  const apollo_capability_t *capabilities;
  size_t capability_count;
  apollo_connector_t *(*create)(const char *address, int port);
  int (*discover)(apollo_discovery_sink sink, void *user); /* may be NULL */
} apollo_plugin_descriptor_t;

/* Each plugin exports:
 *   const apollo_plugin_descriptor_t *apollo_driver_entry(void); */

#ifdef __cplusplus
}
#endif
