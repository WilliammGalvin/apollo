/* Scheduler unit tests (plan 4, Task 2): fake clock only -- the fake
 * sleep_until advances fake time instantly and records its target, so
 * gate arithmetic is asserted exactly with zero real scheduler sleeps.
 * The fake fixture drivers record "<address>|<cmd>" per send and can
 * block a send on a test-controlled permit. */
#include "apollo/scheduler.h"
#include <assert.h>
#include <dlfcn.h>
#include <sched.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef int (*count_fn)(void);
typedef const char *(*entry_fn)(int);
typedef int (*wait_fn)(int, int);
typedef void (*release_fn)(int);
typedef void (*reset_fn)(void);

static void *fake_handle, *par_handle;
static count_fn fake_count, par_count;
static entry_fn fake_entry, par_entry;
static wait_fn fake_wait, par_wait;
static release_fn fake_release, par_release;
static reset_fn fake_reset, par_reset;

static uint64_t fake_now;
static uint64_t last_sleep_target;
static int sleep_calls;
static uint64_t clock_now(void *u) { (void)u; return fake_now; }
static void clock_sleep(uint64_t t, void *u) {
  (void)u;
  last_sleep_target = t;
  sleep_calls++;
  if (t > fake_now) fake_now = t;
}
static void clock_reset(uint64_t t) {
  fake_now = t;
  last_sleep_target = 0;
  sleep_calls = 0;
}

static apollo_registry_t *reg;
static apollo_scheduler_t *mk_sched(int workers) {
  apollo_scheduler_options_t o = {0};
  o.worker_count = workers;
  o.now_ms = clock_now;
  o.sleep_until_ms = clock_sleep;
  return apollo_scheduler_new(reg, &o);
}
static apollo_device_t *mk_dev(const char *driver, const char *addr, int settle) {
  apollo_status_t st;
  apollo_device_t *d = apollo_device_open(reg, driver, addr, 0, settle, &st);
  assert(d != NULL && st == APOLLO_OK);
  return d;
}
static apollo_job_t *sub(apollo_scheduler_t *s, apollo_device_t *d,
                         const char *cap, int arg) {
  apollo_value_t a = {arg};
  apollo_job_t *j = apollo_scheduler_submit(s, d, cap, &a, 1);
  assert(j != NULL);
  return j;
}
static void await_ok(apollo_job_t *j) {
  { apollo_status_t _r = apollo_job_await(j); if (_r != APOLLO_OK) fprintf(stderr, "await_ok got %d\n", _r); assert(_r == APOLLO_OK); }
  apollo_job_release(j);
}
/* Give workers a chance to (incorrectly) dispatch, without timed sleeps. */
static void yield_loop(void) {
  for (int i = 0; i < 20000; i++) sched_yield();
}
static void assert_entry(entry_fn e, int i, const char *want) {
  const char *got = e(i);
  if (strcmp(got, want) != 0)
    fprintf(stderr, "log[%d]: want '%s' got '%s'\n", i, want, got);
  assert(strcmp(got, want) == 0);
}

int main(void) {
  reg = apollo_registry_new();
  assert(reg != NULL);
  assert(apollo_registry_load_plugin(reg, "build/test-fixtures/libapollo_fakeplug.so") == APOLLO_OK);
  assert(apollo_registry_load_plugin(reg, "build/test-fixtures/libapollo_fakeplugpar.so") == APOLLO_OK);
  fake_handle = dlopen("build/test-fixtures/libapollo_fakeplug.so", RTLD_NOW);
  par_handle = dlopen("build/test-fixtures/libapollo_fakeplugpar.so", RTLD_NOW);
  assert(fake_handle && par_handle);
  fake_count = (count_fn)dlsym(fake_handle, "fake_log_count");
  fake_entry = (entry_fn)dlsym(fake_handle, "fake_log_entry");
  fake_wait = (wait_fn)dlsym(fake_handle, "fake_wait_log_count");
  fake_release = (release_fn)dlsym(fake_handle, "fake_block_release");
  fake_reset = (reset_fn)dlsym(fake_handle, "fake_reset");
  par_count = (count_fn)dlsym(par_handle, "par_log_count");
  par_entry = (entry_fn)dlsym(par_handle, "par_log_entry");
  par_wait = (wait_fn)dlsym(par_handle, "par_wait_log_count");
  par_release = (release_fn)dlsym(par_handle, "par_block_release");
  par_reset = (reset_fn)dlsym(par_handle, "par_reset");
  assert(fake_count && fake_entry && fake_wait && fake_release && fake_reset);
  assert(par_count && par_entry && par_wait && par_release && par_reset);

  /* 1. Basic submit/await; first job has no gate (clock untouched). */
  {
    fake_reset(); clock_reset(1000);
    apollo_scheduler_t *s = mk_sched(1);
    apollo_device_t *a = mk_dev("fakeplug", "devA", 0);
    await_ok(sub(s, a, "power", 1));
    assert(fake_now == 1000 && sleep_calls == 0);
    assert_entry(fake_entry, 0, "devA|on");
    apollo_scheduler_free(s);
    apollo_device_close(a);
  }

  /* 2. Settle gate AFTER completing capability: gate800 job completing
   * at t=1000 holds the next job to that device until t=1800. */
  {
    fake_reset(); clock_reset(1000);
    apollo_scheduler_t *s = mk_sched(1);
    apollo_device_t *a = mk_dev("fakeplug", "devA", 0);
    await_ok(sub(s, a, "gate800", 1));
    assert(fake_now == 1000);
    await_ok(sub(s, a, "power", 1));
    assert(sleep_calls >= 1 && last_sleep_target == 1800 && fake_now == 1800);
    assert_entry(fake_entry, 0, "devA|gate800 1");
    assert_entry(fake_entry, 1, "devA|on");
    apollo_scheduler_free(s);
    apollo_device_close(a);
  }

  /* 3. No head-of-line block + round-robin: while devA is settle-gated,
   * ready devB runs first. First job is a blocker so all submissions
   * are queued deterministically before any dispatch past it. */
  {
    fake_reset(); clock_reset(1000);
    apollo_scheduler_t *s = mk_sched(1);
    apollo_device_t *a = mk_dev("fakeplug", "devA", 0);
    apollo_device_t *b = mk_dev("fakeplug", "devB", 0);
    apollo_job_t *j0 = sub(s, a, "blocker", 1);
    assert(fake_wait(1, 5000));
    apollo_job_t *j1 = sub(s, a, "gate800", 1);
    apollo_job_t *j2 = sub(s, a, "power", 1);
    apollo_job_t *j3 = sub(s, b, "power", 1);
    fake_release(1);
    await_ok(j0); await_ok(j1); await_ok(j2); await_ok(j3);
    assert(fake_count() == 4);
    /* Round-robin serves never-served B before A's second job; the
     * gated A power job still runs last, after the 1800 gate. */
    assert_entry(fake_entry, 1, "devB|on");
    assert_entry(fake_entry, 2, "devA|gate800 1");
    assert_entry(fake_entry, 3, "devA|on");
    assert(last_sleep_target == 1800);
    apollo_scheduler_free(s);
    apollo_device_close(a);
    apollo_device_close(b);
  }

  /* 4. Gate = max(prev capability settle, device settle). */
  {
    fake_reset(); clock_reset(1000);
    apollo_scheduler_t *s = mk_sched(1);
    apollo_device_t *c = mk_dev("fakeplug", "devC", 500);
    await_ok(sub(s, c, "gate100", 1));      /* prev settle 100 */
    await_ok(sub(s, c, "power", 1));
    assert(last_sleep_target == 1500);      /* 1000 + max(100, 500) */
    await_ok(sub(s, c, "gate800", 1));      /* gated to 2000 by device settle after power, completes there */
    assert(fake_now == 2000);
    await_ok(sub(s, c, "power", 1));
    assert(last_sleep_target == 2800);      /* 2000 + max(800, 500) */
    apollo_scheduler_free(s);
    apollo_device_close(c);
  }

  /* 5. Same device never overlaps (2 workers). */
  {
    fake_reset(); clock_reset(1000);
    apollo_scheduler_t *s = mk_sched(2);
    apollo_device_t *a = mk_dev("fakeplug", "devA", 0);
    apollo_job_t *j0 = sub(s, a, "blocker", 1);
    assert(fake_wait(1, 5000));
    apollo_job_t *j1 = sub(s, a, "power", 1);
    yield_loop();
    assert(fake_count() == 1);              /* j1 not started */
    fake_release(1);
    await_ok(j0); await_ok(j1);
    assert_entry(fake_entry, 1, "devA|on");
    apollo_scheduler_free(s);
    apollo_device_close(a);
  }

  /* 6. Serial-threading driver: one global lane per driver name --
   * devB's job must not dispatch while devA's blocker runs. */
  {
    fake_reset(); clock_reset(1000);
    apollo_scheduler_t *s = mk_sched(2);
    apollo_device_t *a = mk_dev("fakeplug", "devA", 0);
    apollo_device_t *b = mk_dev("fakeplug", "devB", 0);
    apollo_job_t *j0 = sub(s, a, "blocker", 1);
    assert(fake_wait(1, 5000));
    apollo_job_t *j1 = sub(s, b, "power", 1);
    yield_loop();
    assert(fake_count() == 1);              /* serial lane held */
    fake_release(1);
    await_ok(j0); await_ok(j1);
    assert_entry(fake_entry, 1, "devB|on");
    apollo_scheduler_free(s);
    apollo_device_close(a);
    apollo_device_close(b);
  }

  /* 7. Parallel-threading driver: devB CAN dispatch while devA's
   * blocker runs (different devices, parallel lane). */
  {
    par_reset(); clock_reset(1000);
    apollo_scheduler_t *s = mk_sched(2);
    apollo_device_t *a = mk_dev("fakeplugpar", "parA", 0);
    apollo_device_t *b = mk_dev("fakeplugpar", "parB", 0);
    apollo_job_t *j0 = sub(s, a, "blocker", 1);
    assert(par_wait(1, 5000));
    apollo_job_t *j1 = sub(s, b, "power", 1);
    assert(par_wait(2, 5000));              /* B dispatched concurrently */
    assert_entry(par_entry, 1, "parB|on");
    par_release(1);
    await_ok(j0); await_ok(j1);
    apollo_scheduler_free(s);
    apollo_device_close(a);
    apollo_device_close(b);
  }

  /* 8. Round-robin fairness: alternating devices alternate dispatch. */
  {
    fake_reset(); clock_reset(1000);
    apollo_scheduler_t *s = mk_sched(1);
    apollo_device_t *a = mk_dev("fakeplug", "devA", 0);
    apollo_device_t *b = mk_dev("fakeplug", "devB", 0);
    apollo_job_t *js[6];
    js[0] = sub(s, a, "power", 1); js[1] = sub(s, b, "power", 1);
    js[2] = sub(s, a, "power", 0); js[3] = sub(s, b, "power", 0);
    js[4] = sub(s, a, "power", 1); js[5] = sub(s, b, "power", 1);
    for (int i = 0; i < 6; i++) await_ok(js[i]);
    assert_entry(fake_entry, 0, "devA|on");
    assert_entry(fake_entry, 1, "devB|on");
    assert_entry(fake_entry, 2, "devA|off");
    assert_entry(fake_entry, 3, "devB|off");
    assert_entry(fake_entry, 4, "devA|on");
    assert_entry(fake_entry, 5, "devB|on");
    apollo_scheduler_free(s);
    apollo_device_close(a);
    apollo_device_close(b);
  }

  /* 9. Cancellation: queued job cancels to ERR_CANCELLED; running job
   * cannot be cancelled and completes. */
  {
    fake_reset(); clock_reset(1000);
    apollo_scheduler_t *s = mk_sched(1);
    apollo_device_t *a = mk_dev("fakeplug", "devA", 0);
    apollo_job_t *j0 = sub(s, a, "blocker", 1);
    assert(fake_wait(1, 5000));
    apollo_job_t *j1 = sub(s, a, "power", 1);
    assert(apollo_job_cancel(j1) == 1);
    assert(apollo_job_await(j1) == APOLLO_ERR_CANCELLED);
    apollo_job_release(j1);
    assert(apollo_job_cancel(j0) == 0);     /* running: no cancel */
    fake_release(1);
    await_ok(j0);
    assert(fake_count() == 1);              /* cancelled job never sent */
    /* cancel_all: queued job behind a blocker resolves cancelled. */
    apollo_job_t *j2 = sub(s, a, "blocker", 1);
    assert(fake_wait(2, 5000));
    apollo_job_t *j3 = sub(s, a, "power", 1);
    apollo_scheduler_cancel_all(s);
    assert(apollo_job_await(j3) == APOLLO_ERR_CANCELLED);
    apollo_job_release(j3);
    fake_release(1);
    await_ok(j2);
    assert(fake_count() == 2);
    apollo_scheduler_free(s);
    apollo_device_close(a);
  }

  /* 10. Error pass-through: unsupported capability resolves its status. */
  {
    fake_reset(); clock_reset(1000);
    apollo_scheduler_t *s = mk_sched(1);
    apollo_device_t *a = mk_dev("fakeplug", "devA", 0);
    apollo_job_t *j = sub(s, a, "brightness", 1);
    assert(apollo_job_await(j) == APOLLO_ERR_UNSUPPORTED);
    apollo_job_release(j);
    apollo_scheduler_free(s);
    apollo_device_close(a);
  }

  apollo_registry_free(reg);
  printf("scheduler tests passed\n");
  return 0;
}
