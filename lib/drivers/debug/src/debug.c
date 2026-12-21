#include "apollo/driver.h"
#include "apollo/driver_util.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef struct { char address[128]; int port; } debug_ctx_t;

static void debug_destroy(void *ctx) { free(ctx); }

static int debug_send_command(void *ctx, const char *cmd, char *response, int max_len) {
  debug_ctx_t *c = ctx;
  if (!cmd) return APOLLO_ERR_INVALID_ARG;
  printf("[DEBUG] %s:%d -> %s\n", c ? c->address : "", c ? c->port : 0, cmd);
  fflush(stdout);
  if (response && max_len > 0) snprintf(response, max_len, "ok");
  return 0;
}

static apollo_connector_t *debug_create(const char *address, int port) {
  debug_ctx_t *ctx = calloc(1, sizeof(*ctx));
  if (!ctx) return NULL;
  if (address &&
      snprintf(ctx->address, sizeof ctx->address, "%s", address) >=
          (int)sizeof ctx->address) {
    free(ctx);
    return NULL;
  }
  ctx->port = port;
  apollo_connector_t *c = calloc(1, sizeof(*c));
  if (!c) { free(ctx); return NULL; }
  c->ctx = ctx;
  c->destroy = debug_destroy;
  c->send_command = debug_send_command;
  return c;
}

static int build_power(void *ctx, const apollo_value_t *args, int argc, char *buf, int max_len) {
  (void)ctx;
  if (argc != 1) return -1;
  apollo_buf_t b; apollo_buf_init(&b, buf, max_len);
  return apollo_buf_puts(&b, args[0].integer ? "light on" : "light off");
}
static int build_brightness(void *ctx, const apollo_value_t *args, int argc, char *buf, int max_len) {
  (void)ctx;
  if (argc != 1) return -1;
  apollo_buf_t b; apollo_buf_init(&b, buf, max_len);
  return apollo_buf_printf(&b, "brightness %d", args[0].integer);
}
static int build_hsv(void *ctx, const apollo_value_t *args, int argc, char *buf, int max_len) {
  (void)ctx;
  if (argc != 3) return -1;
  apollo_buf_t b; apollo_buf_init(&b, buf, max_len);
  return apollo_buf_printf(&b, "hsv %d %d %d", args[0].integer, args[1].integer, args[2].integer);
}
static int build_color_temp(void *ctx, const apollo_value_t *args, int argc, char *buf, int max_len) {
  (void)ctx;
  if (argc != 1) return -1;
  apollo_buf_t b; apollo_buf_init(&b, buf, max_len);
  return apollo_buf_printf(&b, "temp %d", args[0].integer);
}

static int debug_discover(apollo_discovery_sink sink, void *user) {
  if (!sink) return -1;
  sink(user, "simulated-device", "127.0.0.1", 0);
  return 1;
}

static const apollo_capability_t caps[] = {
  { .id = "power", .arg_count = 1, .args = { {0, 1} }, .settle_ms = 0, .build = build_power },
  { .id = "brightness", .arg_count = 1, .args = { {0, 100} }, .settle_ms = 0, .build = build_brightness },
  { .id = "hsv", .arg_count = 3, .args = { {0, 360}, {0, 100}, {0, 100} }, .settle_ms = 0, .build = build_hsv },
  { .id = "color_temp", .arg_count = 1, .args = { {1800, 10000} }, .settle_ms = 0, .build = build_color_temp },
};

static const apollo_plugin_descriptor_t desc = {
  .abi_version = APOLLO_PLUGIN_ABI_VERSION,
  .struct_size = sizeof(apollo_plugin_descriptor_t),
  .name = "debug",
  .endpoint_kind = "none",
  .default_port = 0,
  .threading = APOLLO_THREADING_PARALLEL,
  .capabilities = caps,
  .capability_count = 4,
  .create = debug_create,
  .discover = debug_discover,
};

const apollo_plugin_descriptor_t *apollo_driver_entry(void) { return &desc; }
