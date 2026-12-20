#include "apollo/driver.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static char last_command[512];
static int create_calls = 0;
static int send_calls = 0;

const char *fake_last_command(void) { return last_command; }
int fake_create_count(void) { return create_calls; }
int fake_send_count(void) { return send_calls; }

typedef struct { char cmd[64]; } fake_ctx_t;

static void fake_destroy(void *ctx) { free(ctx); }

static int fake_send(void *ctx, const char *cmd, char *response, int max_len) {
  (void)ctx;
  send_calls++;
  snprintf(last_command, sizeof last_command, "%s", cmd);
  if (strcmp(cmd, "timeout") == 0) return APOLLO_ERR_TIMEOUT;
  if (response && max_len > 0) snprintf(response, max_len, "ok");
  return APOLLO_OK;
}

static apollo_connector_t *fake_create(const char *address, int port) {
  (void)address; (void)port;
  create_calls++;
  fake_ctx_t *ctx = calloc(1, sizeof(*ctx));
  apollo_connector_t *c = calloc(1, sizeof(*c));
  c->ctx = ctx;
  c->destroy = fake_destroy;
  c->send_command = fake_send;
  return c;
}

static int build_power(void *ctx, const apollo_value_t *args, int argc,
                       char *buf, int max_len) {
  (void)ctx;
  if (argc != 1 || !buf || max_len <= 0) return -1;
  const char *s = args[0].integer ? "on" : "off";
  if ((int)strlen(s) + 1 > max_len) return -1;
  snprintf(buf, max_len, "%s", s);
  return 0;
}

static int build_flaky(void *ctx, const apollo_value_t *args, int argc,
                       char *buf, int max_len) {
  (void)ctx; (void)args;
  if (argc != 1 || !buf || max_len <= 0) return -1;
  if ((int)strlen("timeout") + 1 > max_len) return -1;
  snprintf(buf, max_len, "%s", "timeout");
  return 0;
}

static const apollo_capability_t caps[] = {
  { .id = "power", .arg_count = 1, .args = { {0, 1} }, .settle_ms = 0, .build = build_power },
  { .id = "flaky", .arg_count = 1, .args = { {0, 1} }, .settle_ms = 0, .build = build_flaky },
};

static const apollo_plugin_descriptor_t desc = {
  .abi_version = APOLLO_PLUGIN_ABI_VERSION,
  .struct_size = sizeof(apollo_plugin_descriptor_t),
  .name = "fakeplug",
  .endpoint_kind = "none",
  .default_port = 0,
  .threading = APOLLO_THREADING_SERIAL,
  .capabilities = caps,
  .capability_count = 2,
  .create = fake_create,
  .discover = NULL,
};

const apollo_plugin_descriptor_t *apollo_driver_entry(void) { return &desc; }
