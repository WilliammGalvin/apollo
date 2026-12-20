#include "apollo/driver.h"
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

static char last_command[512];
static int create_calls = 0;
static int send_calls = 0;

/* Scheduler-test observability: every send appends "<address>|<cmd>" to
 * a log; the "block" command waits until fake_block_release() grants a
 * token. Guarded by one mutex+condvar (also used with timed waits). */
#define FAKE_LOG_MAX 64
static char fake_log[FAKE_LOG_MAX][160];
static int fake_log_n = 0;
static int fake_block_tokens = 0;
static pthread_mutex_t fake_mu = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t fake_cv = PTHREAD_COND_INITIALIZER;

const char *fake_last_command(void) { return last_command; }
int fake_create_count(void) { return create_calls; }
int fake_send_count(void) { return send_calls; }
int fake_log_count(void) {
  pthread_mutex_lock(&fake_mu);
  int n = fake_log_n;
  pthread_mutex_unlock(&fake_mu);
  return n;
}
const char *fake_log_entry(int i) {
  pthread_mutex_lock(&fake_mu);
  const char *s = (i >= 0 && i < fake_log_n) ? fake_log[i] : "";
  /* Entry stays valid until the next fake_reset; tests copy via strcmp
   * before resetting. */
  pthread_mutex_unlock(&fake_mu);
  return s;
}
int fake_wait_log_count(int n, int timeout_ms) {
  struct timespec ts;
  clock_gettime(CLOCK_REALTIME, &ts);
  ts.tv_sec += timeout_ms / 1000;
  ts.tv_nsec += (long)(timeout_ms % 1000) * 1000000L;
  if (ts.tv_nsec >= 1000000000L) { ts.tv_sec++; ts.tv_nsec -= 1000000000L; }
  pthread_mutex_lock(&fake_mu);
  while (fake_log_n < n) {
    if (pthread_cond_timedwait(&fake_cv, &fake_mu, &ts) != 0) break;
  }
  int ok = fake_log_n >= n;
  pthread_mutex_unlock(&fake_mu);
  return ok;
}
void fake_block_release(int tokens) {
  pthread_mutex_lock(&fake_mu);
  fake_block_tokens += tokens;
  pthread_cond_broadcast(&fake_cv);
  pthread_mutex_unlock(&fake_mu);
}
void fake_reset(void) {
  pthread_mutex_lock(&fake_mu);
  fake_log_n = 0;
  fake_block_tokens = 0;
  last_command[0] = '\0';
  pthread_cond_broadcast(&fake_cv);
  pthread_mutex_unlock(&fake_mu);
}

typedef struct { char address[64]; } fake_ctx_t;

static void fake_destroy(void *ctx) { free(ctx); }

static int fake_send(void *ctxp, const char *cmd, char *response, int max_len) {
  fake_ctx_t *ctx = ctxp;
  send_calls++;
  snprintf(last_command, sizeof last_command, "%s", cmd);
  pthread_mutex_lock(&fake_mu);
  if (fake_log_n < FAKE_LOG_MAX)
    snprintf(fake_log[fake_log_n++], sizeof fake_log[0], "%s|%s",
             ctx ? ctx->address : "", cmd);
  pthread_cond_broadcast(&fake_cv);
  if (strcmp(cmd, "block") == 0) {
    while (fake_block_tokens <= 0) pthread_cond_wait(&fake_cv, &fake_mu);
    fake_block_tokens--;
  }
  pthread_mutex_unlock(&fake_mu);
  if (strcmp(cmd, "timeout") == 0) return APOLLO_ERR_TIMEOUT;
  if (response && max_len > 0) snprintf(response, max_len, "ok");
  return APOLLO_OK;
}

static apollo_connector_t *fake_create(const char *address, int port) {
  (void)port;
  create_calls++;
  fake_ctx_t *ctx = calloc(1, sizeof(*ctx));
  if (address) snprintf(ctx->address, sizeof ctx->address, "%s", address);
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

static int build_gate(const char *tag, void *ctx, const apollo_value_t *args,
                      int argc, char *buf, int max_len) {
  (void)ctx;
  if (argc != 1 || !buf || max_len <= 0) return -1;
  int n = snprintf(buf, max_len, "%s %d", tag, args[0].integer);
  return (n < 0 || n >= max_len) ? -1 : 0;
}
static int build_gate100(void *c, const apollo_value_t *a, int n, char *b, int m) {
  return build_gate("gate100", c, a, n, b, m);
}
static int build_gate800(void *c, const apollo_value_t *a, int n, char *b, int m) {
  return build_gate("gate800", c, a, n, b, m);
}
static int build_block(void *c, const apollo_value_t *a, int n, char *b, int m) {
  (void)c; (void)a;
  if (n != 1 || !b || m <= 0) return -1;
  if (sizeof("block") > (size_t)m) return -1;
  snprintf(b, m, "%s", "block");
  return 0;
}

static const apollo_capability_t caps[] = {
  { .id = "power", .arg_count = 1, .args = { {0, 1} }, .settle_ms = 0, .build = build_power },
  { .id = "flaky", .arg_count = 1, .args = { {0, 1} }, .settle_ms = 0, .build = build_flaky },
  { .id = "gate100", .arg_count = 1, .args = { {0, 1} }, .settle_ms = 100, .build = build_gate100 },
  { .id = "gate800", .arg_count = 1, .args = { {0, 1} }, .settle_ms = 800, .build = build_gate800 },
  { .id = "blocker", .arg_count = 1, .args = { {0, 1} }, .settle_ms = 0, .build = build_block },
};

static const apollo_plugin_descriptor_t desc = {
  .abi_version = APOLLO_PLUGIN_ABI_VERSION,
  .struct_size = sizeof(apollo_plugin_descriptor_t),
  .name = "fakeplug",
  .endpoint_kind = "none",
  .default_port = 0,
  .threading = APOLLO_THREADING_SERIAL,
  .capabilities = caps,
  .capability_count = sizeof(caps) / sizeof(caps[0]),
  .create = fake_create,
  .discover = NULL,
};

const apollo_plugin_descriptor_t *apollo_driver_entry(void) { return &desc; }
