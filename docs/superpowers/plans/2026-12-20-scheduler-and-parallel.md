# Scheduler and Parallel Blocks Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** All device commands flow through a C-core scheduler (per-device serialization, round-robin fairness, settle timing gates), and Sun gains fork-join `parallel:` blocks executed by branch threads submitting jobs.

**Architecture:** The scheduler lives in the C core with an injectable clock and a worker pool; threading lanes honour each driver's declared `@threading`. OCaml branch threads submit jobs through an async ctypes surface and await handles. A spike (Task 1) validates the OCaml-threads + blocking-foreign-call assumption before the grammar is committed; the documented fallback is C-owned branch execution.

**Tech Stack:** C11 + pthreads, OCaml `Thread`, ctypes, Menhir

**Spec:** `docs/superpowers/specs/2026-12-20-apollo-driver-platform-design.md` (§10, §12 phase 6, §13)

**Depends on:** `2026-12-20-device-registry-and-cli.md` (resolved `device_info` incl. settle; `Apollo` device API)

## Global Constraints

- Settle semantics are exact: a capability's `settle_ms` is the gap **after** its job completes; effective gate = `max(previous capability settle, device settle)` from `last_completion`.
- Only queued jobs are cancellable; running jobs always complete. First branch error aborts the whole program (never continues after the block).
- SIGINT: cancel queued, wake branch sleeps, await running jobs, exit 130.
- Fake clock exists **only** for C unit tests; no virtual-time mode for `apollo run` in v1.
- No physical bulb and no real sleeps >50ms in e2e tests (fixture timing driver + millisecond settles).
- Scheduler insertion order is the round-robin tiebreak — deterministic for a given submission sequence.

## Review Focus

- Same-device jobs must never overlap even across branches — pinned by Task 4's timestamp assertions.
- A settle-gated device must not starve ready devices behind it (head-of-line) — pinned by Task 3's ready-device test.
- `serial`-threading driver shared by two devices must serialize *globally* for that driver — pinned by Task 3.
- Interrupt during a queued settle wait must exit promptly, not after the gate — pinned by Task 5.
- Group inside `parallel:` submits all members before awaiting; group error names the failing member and cancels sibling queued jobs — pinned by Task 6.

---

## Canonical interfaces

```c
/* apollo/scheduler.h */
typedef struct apollo_job apollo_job_t;
typedef struct apollo_scheduler apollo_scheduler_t;
typedef struct {
  int worker_count;                    /* 0 = default min(4, devices) */
  uint64_t (*now_ms)(void *user);      /* NULL = monotonic real clock */
  void (*sleep_until_ms)(uint64_t t, void *user); /* NULL = real sleep */
  void *clock_user;
} apollo_scheduler_options_t;
apollo_scheduler_t *apollo_scheduler_new(apollo_registry_t *r,
                                         const apollo_scheduler_options_t *opts);
apollo_job_t *apollo_scheduler_submit(apollo_scheduler_t *s, apollo_device_t *d,
    const char *capability, const apollo_value_t *args, int argc);
apollo_status_t apollo_job_await(apollo_job_t *j);   /* blocks caller thread */
int apollo_job_cancel(apollo_job_t *j);              /* 1 if was queued */
void apollo_job_release(apollo_job_t *j);
void apollo_scheduler_cancel_all(apollo_scheduler_t *s);
void apollo_scheduler_free(apollo_scheduler_t *s);   /* joins workers */
```

```ocaml
(* Apollo (lib/ocaml) additions *)
type scheduler
type job
val scheduler_new : registry -> worker_count:int -> scheduler
val submit : scheduler -> device -> capability:string -> int list -> job
val await_job : job -> (unit, string) result
val cancel_job : job -> bool
val cancel_all : scheduler -> unit
val scheduler_free : scheduler -> unit
```

```ocaml
(* Sun AST addition *)
| Parallel of expr list * range   (* each top-level expr is a branch *)
```

## File Structure

- Modify: `lib/core/include/apollo/scheduler.h` (stub from SDK plan → full API); create `lib/core/src/scheduler.c`
- Modify: `lib/core/src/device.c` (expose descriptor/threading/settle accessors the scheduler needs — internal header `src/device_internal.h`)
- Modify: `lib/ocaml/apollo.{ml,mli}` (scheduler/job ctypes surface)
- Modify: `apps/interpreter/lib/parser/{lexer.mll,parser.mly,ast.ml}` (`parallel:` keyword + block)
- Modify: `apps/interpreter/lib/check/sun_check.ml` (parallel: same declarations visible; no other new rules)
- Modify: `apps/interpreter/lib/eval/eval.ml` (all commands via scheduler; branch threads; SIGINT plumbing), `apps/interpreter/lib/eval/dune` (+ `threads` when the spike confirms OCaml Thread usage)
- Create fixture: `lib/drivers/simulated_plug/` already exists from the registry plan — extend its `send_command` to append `timestamp_ms capability args` lines to `$SIMPLUG_LOG`
- Test: `lib/core/test/test_scheduler.c` (fake clock), additions to `test_sun_parser.ml`, `test_sun_check.ml`, `test_interpreter.ml`

### Task 1: Spike — OCaml branch threads over async ctypes submission

**Files:**
- Create (throwaway, deleted or kept as `lib/core/test/spike_notes.md`): spike program under `/tmp/opencode/spike/`
- Modify: `apps/interpreter/lib/eval/dune` only if spike becomes real code

**Interfaces:**
- Consumes: the synchronous `Apollo.invoke` path from the SDK plan.
- Produces: a written go/no-go in the plan's PR/commit body: do N OCaml threads block on separate C futures without serializing on the domain lock? Decision recorded; scheduler placement (§10.2 of spec) confirmed or fallback triggered.

- [ ] **Step 1: Write the failing probe**

C: a stub scheduler-less async shim — `submit` spawns a detached pthread sleeping 200ms then completing; `await` joins via condvar. OCaml: 4 threads × submit+await, wall-clock the batch.

- [ ] **Step 2: Run it**

Run: spike binary.
Expected (go): total ≈200–400ms (parallel). Expected (no-go): ≈800ms (serialized by GIL/domain) or deadlocks — record actuals.

- [ ] **Step 3: Record the decision**

Write findings into the spec §10.2 addendum (commit `docs: scheduler spike result`) stating chosen placement: OCaml branch threads (expected) or C-owned execution (fallback — if triggered, STOP and amend this plan before Task 2).

- [ ] **Step 4: Verify**

Run: `git log --oneline -1` shows the docs commit; no product code changed.

### Task 2: Scheduler core with fake clock (C unit tests)

**Files:**
- Modify: `lib/core/include/apollo/scheduler.h`; create `lib/core/src/scheduler.c`, `lib/core/test/test_scheduler.c`
- Modify: `lib/core/src/device.c` (+ internal accessors), `lib/core/CMakeLists.txt` (pthread link, test target)

**Interfaces:**
- Produces: canonical scheduler API. Internals: per-device FIFO queues; ready-set = devices with non-empty queue, head job's gate (`last_completion + settle`) ≤ now, and threading lane free; dispatch picks the ready device least-recently served (insertion order tiebreak); workers execute `apollo_device_invoke`-equivalent path (build+send) under per-device serialization; completion timestamps from the injected clock.

- [ ] **Step 1: Write the failing tests**

```c
/* fake clock: scripted now_ms; assert dispatch order + gates */
assert_next_dispatch_is(devB);          /* A settle-gated, B ready → no HOL block */
assert_gate_after(devA, prev_cap_settle); /* brightness 800ms then hsv waits 800 */
/* serial-threading driver shared by two devices: second job waits first */
```

- [ ] **Step 2: Run it**

Run: `cmake --build build && ctest --test-dir build -R apollo_scheduler`
Expected: FAIL — undefined `apollo_scheduler_new`.

- [ ] **Step 3: Implement `scheduler.c`**

Mutex+condvar around queue state; workers loop: pick ready device per rules, pop job, mark running, unlock, execute, relock, stamp completion, broadcast. `cancel` only succeeds in queued state. `free` cancels all queued, joins workers.

- [ ] **Step 4: Run it**

Run: Step 2 command.
Expected: PASS all fake-clock cases (zero real sleeps).

- [ ] **Step 5: Commit**

```bash
git commit -m "C scheduler core: per-device queues, round-robin, settle gates"
```

### Task 3: Scheduler OCaml binding

**Files:**
- Modify: `lib/ocaml/apollo.{ml,mli}`
- Test: `apps/interpreter/test/test_apollo.ml`

**Interfaces:**
- Produces: canonical OCaml scheduler/job API above. `await_job` maps statuses to `(unit,string) result` with capability+device context in the message (device name is carried by the `device` value — include it).

- [ ] **Step 1: Write the failing test**

```ocaml
let s = Apollo.scheduler_new reg ~worker_count:2 in
let j = Apollo.submit s dev ~capability:"power" [1] in
check "await_ok" (Apollo.await_job j = Ok ())
```

- [ ] **Step 2: Run it**

Run: `cd apps/interpreter && dune test test_apollo.exe`
Expected: FAIL — unbound symbol.

- [ ] **Step 3: Implement**

ctypes structs for options (worker_count only from OCaml; clock fields NULL in production), opaque job/scheduler pointers, `pthread` cleanup via `scheduler_free`.

- [ ] **Step 4: Run it**

Run: Step 2 command.
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git commit -m "OCaml scheduler binding"
```

### Task 4: `parallel:` grammar and checker

**Files:**
- Modify: `apps/interpreter/lib/parser/{lexer.mll,parser.mly,ast.ml}`, `apps/interpreter/lib/check/sun_check.ml`
- Test: `apps/interpreter/test/test_sun_parser.ml`, `test_sun_check.ml`

**Interfaces:**
- Produces: `Parallel (branches, range)` AST; grammar `parallel: NEWLINE INDENT stmt+ DEDENT` at statement level (same indentation machinery as `loop`). Checker: recurse into branches with unchanged environment; `loop inf` inside a branch is *not* rejected (documented semantics).

- [ ] **Step 1: Write the failing test**

```ocaml
check "parallel parses" (parse_ok "start:\n  parallel:\n    A on\n    B off\n")
check "parallel body must be non-empty" (parse_fails "start:\n  parallel:\n  A on\n")
```

- [ ] **Step 2: Run it**

Run: `cd apps/interpreter && dune test test_sun_parser.exe test_sun_check.exe`
Expected: FAIL — `parallel` is an unknown identifier today.

- [ ] **Step 3: Implement**

Lexer keyword `parallel` (case-insensitive); parser statement alternative mirroring `loop` block handling.

- [ ] **Step 4: Run it**

Run: Step 2 command.
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git commit -m "parallel block grammar and checker"
```

### Task 5: Eval — all commands through the scheduler; branch threads; interrupt

**Files:**
- Modify: `apps/interpreter/lib/eval/eval.ml`, `apps/interpreter/lib/eval/dune` (+ `threads` if spike says so)
- Modify: `apps/interpreter/bin/main.ml` (install SIGINT handler → `Eval.interrupt`)
- Create: `apps/interpreter/lib/eval/scheduler_env.mli/.ml` *only if* eval.ml outgrows comfortable size — builder's call, keep interfaces identical
- Test: `apps/interpreter/test/test_interpreter.ml` (fixture timing driver via `$SIMPLUG_LOG`)

**Interfaces:**
- Produces: `eval_program ~context program` unchanged signature from registry plan; internally: one scheduler per program run; sequential statements submit+await; `Parallel branches` spawns one `Thread` per branch (each branch = sequential eval of its statements, device commands submit+await), joins all, first exception cancels queued jobs (`cancel_all`) and re-raises naming the device; group target outside `parallel:` submits members sequentially (await each — Q8 preserved), inside a branch submits all then awaits all. `interrupt ()`: sets atomic flag, `cancel_all`, wakes branch sleeps (branch `Wait` uses `Unix.select` with 10ms slices checking the flag); main catches `Interrupted` → `scheduler_free` → exit 130 (handled in `main.ml`).

- [ ] **Step 1: Write the failing tests**

```ocaml
(* e2e with simulated plug, settle 30ms in manifest fixture copy *)
check "parallel branches overlap" (timestamps from $SIMPLUG_LOG show B starts before A ends);
check "same device never overlaps" (no interleaved intervals for one device);
check "interrupt exits 130 promptly" (spawn, SIGINT during loop inf, wait<=1s, status 130)
```

- [ ] **Step 2: Run it**

Run: `cd apps/interpreter && dune test test_interpreter.exe`
Expected: FAIL (parallel parses but eval ignores concurrency; no timestamps).

- [ ] **Step 3: Implement**

Per interfaces above. Branch threads share the device table read-only after init (init stays sequential pre-`start:`).

- [ ] **Step 4: Run it**

Run: Step 2 + full `dune test` + ctest.
Expected: PASS; `parallel` example scene (`examples/parallel.sun`, add it) runs on debug driver with interleaved `[DEBUG]` lines.

- [ ] **Step 5: Commit**

```bash
git commit -m "eval via scheduler; parallel branches; interrupt lifecycle"
```

### Task 6: Spec/docs for execution semantics

**Files:**
- Modify: `docs/sun-language.md` (remove parallel from non-goals; execution semantics: fork-join, group-in-parallel, settle gates, interrupt), `docs/drivers-and-c-interface.md` (scheduler/threading section), `editors/**` (`parallel` keyword)

**Interfaces:**
- Produces: spec text matching implemented behaviour exactly (any mismatch found here is fixed in code, not papered over in prose).

- [ ] **Step 1: Write the failing check**

```bash
grep -n "Parallel blocks" docs/sun-language.md
```
Expected: still listed as non-goal (fail) before the edit.

- [ ] **Step 2: Edit the three docs**

- [ ] **Step 3: Verify**

Run: `npm run build -w @apollo/docs && make test` equivalent (ctest + dune test).
Expected: PASS.

- [ ] **Step 4: Commit**

```bash
git commit -m "document parallel execution semantics"
```
