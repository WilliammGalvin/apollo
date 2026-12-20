/* Parallel-threading fixture driver for scheduler lane tests. Same
 * log/block observability shape as fake_driver.c, separate symbols. */
#include "apollo/driver.h"
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#define PAR_LOG_MAX 64
static char par_log[PAR_LOG_MAX][160];
static int par_log_n = 0;
static int par_block_tokens = 0;
static pthread_mutex_t par_mu = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t par_cv = PTHREAD_COND_INITIALIZER;

int par_log_count(void) {
  pthread_mutex_lock(&par_mu);
  int n = par_log_n;
  pthread_mutex_unlock(&par_mu);
  return n;
}
const char *par_log_entry(int i) {
  pthread_mutex_lock(&par_mu);
  const char *s = (i >= 0 && i < par_log_n) ? par_log[i] : "";
  pthread_mutex_unlock(&par_mu);
  return s;
}
int par_wait_log_count(int n, int timeout_ms) {
  struct timespec ts;
  clock_gettime(CLOCK_REALTIME, &ts);
  ts.tv_sec += timeout_ms / 1000;
  ts.tv_nsec += (long)(timeout_ms % 1000) * 1000000L;
  if (ts.tv_nsec >= 1000000000L) { ts.tv_sec++; ts.tv_nsec -= 1000000000L; }
  pthread_mutex_lock(&par_mu);
  while (par_log_n < n) {
    if (pthread_cond_timedwait(&par_cv, &par_mu, &ts) != 0) break;
  }
  int ok = par_log_n >= n;
  pthread_mutex_unlock(&par_mu);
  return ok;
}
void par_block_release(int tokens) {
  pthread_mutex_lock(&par_mu);
  par_block_tokens += tokens;
  pthread_cond_broadcast(&par_cv);
  pthread_mutex_unlock(&par_mu);
}
void par_reset(void) {
  pthread_mutex_lock(&par_mu);
  par_log_n = 0;
  par_block_tokens = 0;
  pthread_cond_broadcast(&par_cv);
  pthread_mutex_unlock(&par_mu);
}

typedef struct { char address[64]; } par_ctx_t;
static void par_destroy(void *ctx) { free(ctx); }
static int par_send(void *ctxp, const char *cmd, char *response, int max_len) {
  par_ctx_t *ctx = ctxp;
  pthread_mutex_lock(&par_mu);
  if (par_log_n < PAR_LOG_MAX)
    snprintf(par_log[par_log_n++], sizeof par_log[0], "%s|%s",
             ctx ? ctx->address : "", cmd);
  pthread_cond_broadcast(&par_cv);
  if (strcmp(cmd, "block") == 0) {
    while (par_block_tokens <= 0) pthread_cond_wait(&par_cv, &par_mu);
    par_block_tokens--;
  }
  pthread_mutex_unlock(&par_mu);
  if (response && max_len > 0) snprintf(response, max_len, "ok");
  return APOLLO_OK;
}
static apollo_connector_t *par_create(const char *address, int port) {
  (void)port;
  par_ctx_t *ctx = calloc(1, sizeof(*ctx));
  if (address) snprintf(ctx->address, sizeof ctx->address, "%s", address);
  apollo_connector_t *c = calloc(1, sizeof(*c));
  c->ctx = ctx;
  c->destroy = par_destroy;
  c->send_command = par_send;
  return c;
}
static int build_word(const char *w, void *ctx, const apollo_value_t *a, int n,
                      char *b, int m) {
  (void)ctx; (void)a;
  if (n != 1 || !b || m <= 0) return -1;
  int r = snprintf(b, m, "%s", w);
  return (r < 0 || r >= m) ? -1 : 0;
}
static int build_power(void *c, const apollo_value_t *a, int n, char *b, int m) {
  return build_word(a && a[0].integer ? "on" : "off", c, a, n, b, m);
}
static int build_block(void *c, const apollo_value_t *a, int n, char *b, int m) {
  return build_word("block", c, a, n, b, m);
}
static const apollo_capability_t caps[] = {
  { .id = "power", .arg_count = 1, .args = { {0, 1} }, .settle_ms = 0, .build = build_power },
  { .id = "blocker", .arg_count = 1, .args = { {0, 1} }, .settle_ms = 0, .build = build_block },
};
static const apollo_plugin_descriptor_t desc = {
  .abi_version = APOLLO_PLUGIN_ABI_VERSION,
  .struct_size = sizeof(apollo_plugin_descriptor_t),
  .name = "fakeplugpar",
  .endpoint_kind = "none",
  .default_port = 0,
  .threading = APOLLO_THREADING_PARALLEL,
  .capabilities = caps,
  .capability_count = 2,
  .create = par_create,
  .discover = NULL,
};
const apollo_plugin_descriptor_t *apollo_driver_entry(void) { return &desc; }
