/* C-core job scheduler (spec section 10.1).
 *
 * Invariants: per-device FIFO with no same-device overlap; round-robin
 * across devices (least-recently served first, insertion order as
 * tiebreak); settle gate after a job completes:
 *   next dispatchable at last_completion + max(prev capability settle,
 *                                              device settle)
 * on a monotonic clock (injectable for C unit tests only). Threading
 * lanes: serial = one lane per driver name, per-device = the device
 * itself, parallel = no lane beyond per-device serialization.
 * Only queued jobs cancel; running jobs always complete. */
#include "apollo/scheduler.h"
#include "device_internal.h"

#include <pthread.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

typedef enum { JOB_QUEUED, JOB_RUNNING, JOB_DONE, JOB_CANCELLED } job_state_t;

struct apollo_job {
  pthread_mutex_t mu;
  pthread_cond_t cv;
  job_state_t state;
  apollo_status_t result;
  int refs; /* caller ref + scheduler ref while queued/running */
  apollo_scheduler_t *sched;
  struct dev_state *dev;
  apollo_job_t *next; /* device FIFO link, valid while QUEUED */
  char *capability;
  apollo_value_t *args;
  int argc;
  int cap_settle_ms;
};

typedef struct dev_state {
  apollo_device_t *device;
  char *driver_name;
  int threading;
  int device_settle_ms;
  apollo_job_t *head, *tail;
  int running;
  int has_completion;
  uint64_t last_completion_ms;
  int last_cap_settle_ms;
  uint64_t last_served_seq;   /* 0 = never served */
  uint64_t first_seen_seq;    /* insertion-order tiebreak */
  struct dev_state *next;
} dev_state_t;

struct apollo_scheduler {
  pthread_mutex_t mu;
  pthread_cond_t cv;
  apollo_scheduler_options_t opts;
  pthread_t *workers;
  int worker_count;
  int shutdown;
  dev_state_t *devs;
  uint64_t next_seq; /* shared counter for first_seen / served order */
};

/* ---- clock helpers ---- */

static uint64_t real_now_ms(void *user) {
  (void)user;
  struct timespec ts;
  clock_gettime(CLOCK_MONOTONIC, &ts);
  return (uint64_t)ts.tv_sec * 1000u + (uint64_t)ts.tv_nsec / 1000000u;
}
static uint64_t sched_now(apollo_scheduler_t *s) {
  if (s->opts.now_ms) return s->opts.now_ms(s->opts.clock_user);
  return real_now_ms(NULL);
}
/* ---- job lifetime ---- */

static void job_unref(apollo_job_t *j) {
  pthread_mutex_lock(&j->mu);
  int dead = --j->refs <= 0;
  pthread_mutex_unlock(&j->mu);
  if (dead) {
    pthread_mutex_destroy(&j->mu);
    pthread_cond_destroy(&j->cv);
    free(j->capability);
    free(j->args);
    free(j);
  }
}

static void job_finish_locked(apollo_scheduler_t *s, apollo_job_t *j,
                              job_state_t st, apollo_status_t res) {
  /* sched mu held; job mu order is sched -> job everywhere */
  pthread_mutex_lock(&j->mu);
  j->state = st;
  j->result = res;
  pthread_cond_broadcast(&j->cv);
  pthread_mutex_unlock(&j->mu);
  (void)s;
}

/* Remove a queued job from its device FIFO and cancel it. sched mu held. */
static void cancel_queued_locked(apollo_scheduler_t *s, apollo_job_t *j) {
  dev_state_t *d = j->dev;
  apollo_job_t *prev = NULL, *cur = d->head;
  while (cur && cur != j) { prev = cur; cur = cur->next; }
  if (cur) {
    if (prev) prev->next = j->next; else d->head = j->next;
    if (d->tail == j) d->tail = prev;
    j->next = NULL;
  }
  job_finish_locked(s, j, JOB_CANCELLED, APOLLO_ERR_CANCELLED);
  pthread_cond_broadcast(&s->cv);
}

/* ---- dispatch selection (sched mu held) ---- */

static uint64_t gate_ready_at(dev_state_t *d) {
  if (!d->has_completion) return 0;
  int settle = d->last_cap_settle_ms > d->device_settle_ms
                   ? d->last_cap_settle_ms
                   : d->device_settle_ms;
  if (settle < 0) settle = 0;
  __uint128_t t = (__uint128_t)d->last_completion_ms + (uint64_t)settle;
  return t > UINT64_MAX ? UINT64_MAX : (uint64_t)t;
}

static int lane_free(apollo_scheduler_t *s, dev_state_t *d) {
  if (d->threading != APOLLO_THREADING_SERIAL) return 1;
  for (dev_state_t *o = s->devs; o; o = o->next) {
    if (o != d && o->running && strcmp(o->driver_name, d->driver_name) == 0)
      return 0;
  }
  return 1;
}

/* Pick the ready device least-recently served (insertion order breaks
 * ties). Also computes the earliest gate time among blocked heads. */
static dev_state_t *pick_ready(apollo_scheduler_t *s, uint64_t now,
                               uint64_t *earliest_gate) {
  dev_state_t *best = NULL;
  *earliest_gate = UINT64_MAX;
  for (dev_state_t *d = s->devs; d; d = d->next) {
    if (!d->head || d->running) continue;
    uint64_t ready = gate_ready_at(d);
    if (ready > now) {
      if (ready < *earliest_gate) *earliest_gate = ready;
      continue;
    }
    if (!lane_free(s, d)) continue;
    if (!best || d->last_served_seq < best->last_served_seq ||
        (d->last_served_seq == best->last_served_seq &&
         d->first_seen_seq < best->first_seen_seq))
      best = d;
  }
  return best;
}

static void *worker_main(void *arg) {
  apollo_scheduler_t *s = arg;
  for (;;) {
    pthread_mutex_lock(&s->mu);
    apollo_job_t *job = NULL;
    while (!job) {
      if (s->shutdown) {
        pthread_mutex_unlock(&s->mu);
        return NULL;
      }
      uint64_t now = sched_now(s);
      uint64_t earliest;
      dev_state_t *d = pick_ready(s, now, &earliest);
      if (!d) {
        if (earliest != UINT64_MAX && s->opts.sleep_until_ms) {
          /* Injected clock: sleep outside the lock. Fake clocks
           * advance instantly; real ones are throttled by the
           * timedwait path below instead. */
          pthread_mutex_unlock(&s->mu);
          s->opts.sleep_until_ms(earliest, s->opts.clock_user);
          pthread_mutex_lock(&s->mu);
        } else if (earliest != UINT64_MAX && !s->opts.now_ms) {
          struct timespec ts;
          clock_gettime(CLOCK_MONOTONIC, &ts);
          uint64_t delta = earliest > now ? earliest - now : 0;
          ts.tv_sec += (time_t)(delta / 1000);
          ts.tv_nsec += (long)(delta % 1000) * 1000000L;
          if (ts.tv_nsec >= 1000000000L) { ts.tv_sec++; ts.tv_nsec -= 1000000000L; }
          pthread_cond_timedwait(&s->cv, &s->mu, &ts);
        } else if (earliest != UINT64_MAX && s->opts.sleep_until_ms == NULL) {
          /* Custom clock without a sleep hook: brief timed wait on the
           * real monotonic clock (test clocks provide sleep hooks). */
          struct timespec ts = {0, 1000000L};
          pthread_cond_timedwait(&s->cv, &s->mu, &ts);
        } else {
          pthread_cond_wait(&s->cv, &s->mu);
        }
        continue;
      }
      job = d->head;
      d->head = job->next;
      if (d->tail == job) d->tail = NULL;
      job->next = NULL;
      d->running = 1;
      d->last_served_seq = ++s->next_seq;
      pthread_mutex_lock(&job->mu);
      job->state = JOB_RUNNING;
      pthread_mutex_unlock(&job->mu);
    }
    dev_state_t *d = job->dev;
    pthread_mutex_unlock(&s->mu);

    apollo_status_t res = apollo_device_invoke(d->device, job->capability,
                                               job->args, job->argc);

    pthread_mutex_lock(&s->mu);
    uint64_t done_at = sched_now(s);
    d->running = 0;
    /* The settle gate arms only when the command completed; a job the
     * core rejected (bad args/capability) never reached the device. */
    if (res == APOLLO_OK) {
      d->has_completion = 1;
      d->last_completion_ms = done_at;
      d->last_cap_settle_ms = job->cap_settle_ms;
    }
    job_finish_locked(s, job, JOB_DONE, res);
    pthread_cond_broadcast(&s->cv);
    pthread_mutex_unlock(&s->mu);
    job_unref(job); /* drop the scheduler ref */
  }
}

/* ---- public API ---- */

apollo_scheduler_t *apollo_scheduler_new(apollo_registry_t *r,
                                         const apollo_scheduler_options_t *opts) {
  (void)r;
  apollo_scheduler_t *s = calloc(1, sizeof(*s));
  if (!s) return NULL;
  pthread_mutex_init(&s->mu, NULL);
  pthread_cond_init(&s->cv, NULL);
  if (opts) s->opts = *opts;
  int wc = s->opts.worker_count > 0 ? s->opts.worker_count : 4;
  s->workers = calloc((size_t)wc, sizeof(pthread_t));
  if (!s->workers) { free(s); return NULL; }
  s->worker_count = wc;
  for (int i = 0; i < wc; i++) {
    if (pthread_create(&s->workers[i], NULL, worker_main, s) != 0) {
      s->worker_count = i;
      break;
    }
  }
  if (s->worker_count == 0) {
    free(s->workers);
    pthread_mutex_destroy(&s->mu);
    pthread_cond_destroy(&s->cv);
    free(s);
    return NULL;
  }
  return s;
}

static dev_state_t *dev_state_for(apollo_scheduler_t *s, apollo_device_t *dev) {
  /* sched mu held */
  for (dev_state_t *d = s->devs; d; d = d->next)
    if (d->device == dev) return d;
  const apollo_plugin_descriptor_t *drv = apollo_device_driver(dev);
  dev_state_t *d = calloc(1, sizeof(*d));
  if (!d) return NULL;
  d->device = dev;
  d->driver_name = strdup(drv && drv->name ? drv->name : "");
  if (!d->driver_name) { free(d); return NULL; }
  d->threading = drv ? drv->threading : APOLLO_THREADING_PER_DEVICE;
  d->device_settle_ms = apollo_device_settle_ms(dev);
  d->first_seen_seq = ++s->next_seq;
  /* append: list order = insertion order */
  if (!s->devs) s->devs = d;
  else {
    dev_state_t *t = s->devs;
    while (t->next) t = t->next;
    t->next = d;
  }
  return d;
}

apollo_job_t *apollo_scheduler_submit(apollo_scheduler_t *s, apollo_device_t *d,
                                      const char *capability,
                                      const apollo_value_t *args, int argc) {
  if (!s || !d || !capability || argc < 0 || (argc > 0 && !args)) return NULL;
  apollo_job_t *j = calloc(1, sizeof(*j));
  if (!j) return NULL;
  pthread_mutex_init(&j->mu, NULL);
  pthread_cond_init(&j->cv, NULL);
  j->state = JOB_QUEUED;
  j->result = APOLLO_OK;
  j->refs = 2; /* caller + scheduler */
  j->sched = s;
  j->capability = strdup(capability);
  j->argc = argc;
  if (!j->capability) {
    pthread_mutex_destroy(&j->mu);
    pthread_cond_destroy(&j->cv);
    free(j);
    return NULL;
  }
  if (argc > 0) {
    j->args = malloc(sizeof(apollo_value_t) * (size_t)argc);
    if (!j->args) {
      free(j->capability);
      pthread_mutex_destroy(&j->mu);
      pthread_cond_destroy(&j->cv);
      free(j);
      return NULL;
    }
    memcpy(j->args, args, sizeof(apollo_value_t) * (size_t)argc);
  }
  const apollo_capability_t *cap = apollo_device_find_capability(d, capability);
  j->cap_settle_ms = cap ? cap->settle_ms : 0;

  pthread_mutex_lock(&s->mu);
  if (s->shutdown) {
    pthread_mutex_unlock(&s->mu);
    pthread_mutex_lock(&j->mu);
    j->state = JOB_CANCELLED;
    j->result = APOLLO_ERR_CANCELLED;
    pthread_mutex_unlock(&j->mu);
    job_unref(j); /* scheduler ref */
    return j;
  }
  j->dev = dev_state_for(s, d);
  if (!j->dev) {
    pthread_mutex_unlock(&s->mu);
    pthread_mutex_lock(&j->mu);
    j->state = JOB_CANCELLED;
    j->result = APOLLO_ERR_CANCELLED;
    pthread_mutex_unlock(&j->mu);
    job_unref(j); /* scheduler ref */
    return j;
  }
  /* FIFO append */
  j->next = NULL;
  if (j->dev->tail) j->dev->tail->next = j; else j->dev->head = j;
  j->dev->tail = j;
  pthread_cond_broadcast(&s->cv);
  pthread_mutex_unlock(&s->mu);
  return j;
}

apollo_status_t apollo_job_await(apollo_job_t *j) {
  if (!j) return APOLLO_ERR_INVALID_ARG;
  pthread_mutex_lock(&j->mu);
  while (j->state == JOB_QUEUED || j->state == JOB_RUNNING)
    pthread_cond_wait(&j->cv, &j->mu);
  apollo_status_t r = j->result;
  pthread_mutex_unlock(&j->mu);
  return r;
}

int apollo_job_poll(apollo_job_t *j, apollo_status_t *result) {
  if (!j) return 0;
  pthread_mutex_lock(&j->mu);
  job_state_t st = j->state;
  apollo_status_t r = j->result;
  pthread_mutex_unlock(&j->mu);
  if (st == JOB_QUEUED || st == JOB_RUNNING) return 0;
  if (result) *result = r;
  return 1;
}

int apollo_job_cancel(apollo_job_t *j) {
  if (!j) return 0;
  /* Terminal jobs (the only kind that can outlive their scheduler)
   * are answered from the job's own mutex without touching sched. */
  pthread_mutex_lock(&j->mu);
  job_state_t pre = j->state;
  pthread_mutex_unlock(&j->mu);
  if (pre != JOB_QUEUED) return 0;
  apollo_scheduler_t *s = j->sched;
  pthread_mutex_lock(&s->mu);
  pthread_mutex_lock(&j->mu);
  job_state_t st = j->state;
  pthread_mutex_unlock(&j->mu);
  if (st != JOB_QUEUED) {
    pthread_mutex_unlock(&s->mu);
    return 0;
  }
  cancel_queued_locked(s, j);
  pthread_mutex_unlock(&s->mu);
  job_unref(j); /* scheduler ref */
  return 1;
}

void apollo_job_release(apollo_job_t *j) {
  if (!j) return;
  /* Releasing a still-queued job cancels it (and drops the scheduler
   * ref via the cancel path); a running job is left to its awaiter. */
  pthread_mutex_lock(&j->mu);
  job_state_t st = j->state;
  pthread_mutex_unlock(&j->mu);
  if (st == JOB_QUEUED) (void)apollo_job_cancel(j);
  job_unref(j); /* caller ref */
}

void apollo_scheduler_cancel_all(apollo_scheduler_t *s) {
  if (!s) return;
  pthread_mutex_lock(&s->mu);
  /* Collect first: cancellation unlinks jobs from the FIFOs. */
  apollo_job_t *pending = NULL;
  for (dev_state_t *d = s->devs; d; d = d->next) {
    while (d->head) {
      apollo_job_t *j = d->head;
      d->head = j->next;
      j->next = pending;
      pending = j;
      /* Mark terminal while still holding s->mu, before the lock is
       * ever dropped: a concurrent apollo_job_cancel then observes
       * JOB_CANCELLED and cannot drop the scheduler ref a second time. */
      pthread_mutex_lock(&j->mu);
      j->state = JOB_CANCELLED;
      j->result = APOLLO_ERR_CANCELLED;
      pthread_cond_broadcast(&j->cv);
      pthread_mutex_unlock(&j->mu);
    }
    d->tail = NULL;
  }
  pthread_cond_broadcast(&s->cv);
  pthread_mutex_unlock(&s->mu);
  /* Cancel each detached job under the lock, one at a time. Its FIFO
   * link is the pending list here, not a device queue. */
  while (pending) {
    apollo_job_t *j = pending;
    pending = j->next;
    j->next = NULL;
    job_unref(j); /* scheduler ref; state was set terminal at detach */
  }
  pthread_mutex_lock(&s->mu);
  pthread_cond_broadcast(&s->cv);
  pthread_mutex_unlock(&s->mu);
}

void apollo_scheduler_free(apollo_scheduler_t *s) {
  if (!s) return;
  pthread_mutex_lock(&s->mu);
  s->shutdown = 1;
  pthread_mutex_unlock(&s->mu);
  apollo_scheduler_cancel_all(s);
  pthread_mutex_lock(&s->mu);
  pthread_cond_broadcast(&s->cv);
  pthread_mutex_unlock(&s->mu);
  for (int i = 0; i < s->worker_count; i++)
    pthread_join(s->workers[i], NULL);
  dev_state_t *d = s->devs;
  while (d) {
    dev_state_t *n = d->next;
    free(d->driver_name);
    free(d);
    d = n;
  }
  free(s->workers);
  pthread_mutex_destroy(&s->mu);
  pthread_cond_destroy(&s->cv);
  free(s);
}
