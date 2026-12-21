// Simulated power-only plug: proof driver for the device registry /
// checker platform. NOT a real vendor protocol — send_command only
// appends the built command to $SIMPLUG_LOG when set, else discards it.
#include "apollo/driver.h"
#include "apollo/driver_util.h"

#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <ctime>

namespace {

struct PlugCtx {
  char address[64];
  int port;
};

void plug_destroy(void *ctx) { std::free(ctx); }

int plug_send_command(void *ctxp, const char *cmd, char *response, int max_len) {
  PlugCtx *ctx = static_cast<PlugCtx *>(ctxp);
  if (!cmd) return APOLLO_ERR_INVALID_ARG;
  if (const char *log = std::getenv("SIMPLUG_LOG")) {
    std::FILE *f = std::fopen(log, "a");
    if (!f) return APOLLO_ERR_SEND;
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    long long ms = (long long)ts.tv_sec * 1000LL + ts.tv_nsec / 1000000LL;
    int w = std::fprintf(f, "%lld %s %s\n", ms, ctx ? ctx->address : "", cmd);
    int cr = std::fclose(f);
    if (w < 0 || cr != 0) return APOLLO_ERR_SEND;
  }
  if (response && max_len > 0) std::snprintf(response, max_len, "ok");
  return APOLLO_OK;
}

apollo_connector_t *plug_create(const char *address, int port) {
  PlugCtx *ctx = static_cast<PlugCtx *>(std::calloc(1, sizeof(PlugCtx)));
  if (!ctx) return nullptr;
  if (address &&
      std::snprintf(ctx->address, sizeof ctx->address, "%s", address) >=
          (int)sizeof ctx->address) {
    std::free(ctx);
    return nullptr;
  }
  ctx->port = port;
  apollo_connector_t *c =
      static_cast<apollo_connector_t *>(std::calloc(1, sizeof(*c)));
  if (!c) {
    std::free(ctx);
    return nullptr;
  }
  c->ctx = ctx;
  c->destroy = plug_destroy;
  c->send_command = plug_send_command;
  return c;
}

int build_power(void *ctx, const apollo_value_t *args, int argc, char *buf,
                int max_len) {
  (void)ctx;
  if (argc != 1) return -1;
  apollo_buf_t b;
  apollo_buf_init(&b, buf, max_len);
  return apollo_buf_puts(&b, args[0].integer ? "power on" : "power off");
}

const apollo_capability_t caps[] = {
    {.id = "power", .arg_count = 1, .args = {{0, 1}}, .settle_ms = 0, .build = build_power},
};

const apollo_plugin_descriptor_t desc = {
    .abi_version = APOLLO_PLUGIN_ABI_VERSION,
    .struct_size = sizeof(apollo_plugin_descriptor_t),
    .name = "simulated_plug",
    .endpoint_kind = "none",
    .default_port = 0,
    .threading = APOLLO_THREADING_SERIAL,
    .capabilities = caps,
    .capability_count = 1,
    .create = plug_create,
    .discover = nullptr,
};

} // namespace

extern "C" const apollo_plugin_descriptor_t *apollo_driver_entry(void) {
  return &desc;
}
