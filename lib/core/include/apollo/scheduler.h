#pragma once

#include <stdint.h>
#include "apollo/driver.h"
#include "apollo/registry.h"

#ifdef __cplusplus
extern "C" {
#endif

typedef struct apollo_job apollo_job_t;
typedef struct apollo_scheduler apollo_scheduler_t;
typedef struct {
  int worker_count;                    /* 0 = default 4 workers */
  uint64_t (*now_ms)(void *user);      /* NULL = monotonic real clock */
  void (*sleep_until_ms)(uint64_t t, void *user); /* NULL = real sleep */
  void *clock_user;
} apollo_scheduler_options_t;
apollo_scheduler_t *apollo_scheduler_new(apollo_registry_t *r,
                                         const apollo_scheduler_options_t *opts);
apollo_job_t *apollo_scheduler_submit(apollo_scheduler_t *s, apollo_device_t *d,
    const char *capability, const apollo_value_t *args, int argc);
apollo_status_t apollo_job_await(apollo_job_t *j);   /* blocks caller thread */
/* Non-blocking completion check: returns 1 when the job is terminal
 * (result stored through [result] when non-NULL), 0 while pending. */
int apollo_job_poll(apollo_job_t *j, apollo_status_t *result);
int apollo_job_cancel(apollo_job_t *j);              /* 1 if was queued */
void apollo_job_release(apollo_job_t *j);
void apollo_scheduler_cancel_all(apollo_scheduler_t *s);
void apollo_scheduler_free(apollo_scheduler_t *s);   /* joins workers */

#ifdef __cplusplus
}
#endif
