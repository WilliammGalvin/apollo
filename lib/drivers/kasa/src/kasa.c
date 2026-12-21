#include "apollo/driver.h"
#include "apollo/driver_util.h"
#include <errno.h>
#include <stdlib.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

void kasa_encrypt(const char *input, char *output, size_t len);
void kasa_decrypt(const char *input, char *output, size_t len);

typedef struct { char address[256]; int port; } kasa_ctx_t;

static void kasa_destroy(void *ctx) { free(ctx); }

static int io_status(void) {
  int e = errno;
  /* SO_RCVTIMEO/SNDTIMEO expiry surfaces as EAGAIN on Linux. */
  return (e == ETIMEDOUT || e == EAGAIN || e == EWOULDBLOCK)
             ? APOLLO_ERR_TIMEOUT
             : APOLLO_ERR_SEND;
}

static int kasa_send_command(void *ctx_, const char *cmd, char *response, int max_len) {
  kasa_ctx_t *ctx = ctx_;
  if (!ctx || !cmd || !response || max_len <= 0) return APOLLO_ERR_INVALID_ARG;
  int fd = apollo_tcp_connect(ctx->address, ctx->port, 5000);
  if (fd < 0) return APOLLO_ERR_CONNECT;
  size_t cmd_len = strlen(cmd);
  char *encrypted = malloc(cmd_len ? cmd_len : 1);
  if (!encrypted) { close(fd); return APOLLO_ERR_SEND; }
  kasa_encrypt(cmd, encrypted, cmd_len);
  int rc = APOLLO_OK;
  if (apollo_send_length_prefixed(fd, encrypted, (int)cmd_len) < 0)
    rc = io_status();
  free(encrypted);
  if (rc != APOLLO_OK) { close(fd); return rc; }

  /* Receive length-prefixed response into a scratch buffer, decrypt,
   * then copy bounded into the caller's buffer. */
  char *scratch = malloc((size_t)max_len);
  if (!scratch) { close(fd); return APOLLO_ERR_SEND; }
  int resp_len = 0;
  int rrc = apollo_recv_length_prefixed(fd, scratch, max_len, &resp_len);
  int rstatus = rrc < 0 ? io_status() : APOLLO_OK; /* save errno before close() */
  close(fd);
  if (rrc < 0) { free(scratch); return rstatus; }
  char *dec = malloc(resp_len ? (size_t)resp_len : 1);
  if (!dec) { free(scratch); return APOLLO_ERR_SEND; }
  kasa_decrypt(scratch, dec, (size_t)resp_len);
  free(scratch);
  int copy = resp_len < max_len - 1 ? resp_len : max_len - 1;
  if (copy < 0) copy = 0;
  memcpy(response, dec, copy);
  response[copy] = '\0';
  free(dec);
  return APOLLO_OK;
}

static apollo_connector_t *kasa_create(const char *address, int port) {
  kasa_ctx_t *ctx = calloc(1, sizeof(*ctx));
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
  c->destroy = kasa_destroy;
  c->send_command = kasa_send_command;
  return c;
}

#define KASA_PREFIX "{\"smartlife.iot.smartbulb.lightingservice\":{\"transition_light_state\":{"

static int build_power(void *ctx, const apollo_value_t *args, int argc, char *buf, int max_len) {
  (void)ctx; if (argc != 1) return -1;
  apollo_buf_t b; apollo_buf_init(&b, buf, max_len);
  if (apollo_buf_puts(&b, KASA_PREFIX) < 0) return -1;
  if (apollo_buf_printf(&b, "\"on_off\":%d", args[0].integer) < 0) return -1;
  return apollo_buf_puts(&b, "}}}");
}
static int build_brightness(void *ctx, const apollo_value_t *args, int argc, char *buf, int max_len) {
  (void)ctx; if (argc != 1) return -1;
  apollo_buf_t b; apollo_buf_init(&b, buf, max_len);
  if (apollo_buf_puts(&b, KASA_PREFIX) < 0) return -1;
  if (apollo_buf_printf(&b, "\"on_off\":1,\"ignore_default\":1,\"brightness\":%d", args[0].integer) < 0) return -1;
  return apollo_buf_puts(&b, "}}}");
}
static int build_hsv(void *ctx, const apollo_value_t *args, int argc, char *buf, int max_len) {
  (void)ctx; if (argc != 3) return -1;
  apollo_buf_t b; apollo_buf_init(&b, buf, max_len);
  if (apollo_buf_puts(&b, KASA_PREFIX) < 0) return -1;
  if (apollo_buf_printf(&b, "\"on_off\":1,\"ignore_default\":1,\"color_temp\":0,\"hue\":%d,\"saturation\":%d,\"brightness\":%d",
                          args[0].integer, args[1].integer, args[2].integer) < 0) return -1;
  return apollo_buf_puts(&b, "}}}");
}
static int build_color_temp(void *ctx, const apollo_value_t *args, int argc, char *buf, int max_len) {
  (void)ctx; if (argc != 1) return -1;
  apollo_buf_t b; apollo_buf_init(&b, buf, max_len);
  if (apollo_buf_puts(&b, KASA_PREFIX) < 0) return -1;
  if (apollo_buf_printf(&b, "\"on_off\":1,\"ignore_default\":1,\"color_temp\":%d,\"hue\":0,\"saturation\":0", args[0].integer) < 0) return -1;
  return apollo_buf_puts(&b, "}}}");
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
  .name = "kasa",
  .endpoint_kind = "tcp-host",
  .default_port = 9999,
  .threading = APOLLO_THREADING_PER_DEVICE,
  .capabilities = caps,
  .capability_count = 4,
  .create = kasa_create,
  .discover = NULL,
};

const apollo_plugin_descriptor_t *apollo_driver_entry(void) { return &desc; }
