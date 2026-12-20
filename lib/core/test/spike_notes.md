# Scheduler spike (plan 4, Task 1) — OCaml branch threads over async ctypes

**Verdict: inconclusive-locally for the OCaml leg (environment-blocked,
not a design no-go). C-pthread half: GO. Proceeding to Task 2 per the
coordinator amendment; the OCaml half is a committed CI test.**

## C pthread half (run locally, repeated 4×)

Async shim: `submit` spawns a detached pthread that sleeps 200 ms then
completes via condvar; `await` blocks on the condvar. 4 threads ×
submit+await:

```
4 threads x 200ms submit/await: 200.3 ms total
GO (parallel)
```

(4 consecutive runs, all 200.3 ms.) Concurrent blocking awaits overlap
exactly as expected on the C side; no serialization, no deadlock.

## OCaml half (committed, locally unrun)

This machine has no `dune`/`opam`/`ocaml`, so the OCaml-thread leg
could not execute here. It is committed as
`apps/interpreter/test/test_spike_threads.ml` (dune test
`test_spike_threads.exe`, libraries `threads unix apollo`), marked
locally-unrun in its header. CI executes it: 4 OCaml `Thread`s each
block 200 ms (`Unix.select`, which releases the runtime lock like a
blocking foreign call) then issue a blocking ctypes call
(`Apollo.on`); batch wall-clock < 600 ms = GO, ~800 ms = serialized.

Design assumption still to be confirmed by that CI run: blocking
ctypes foreign calls (`apollo_job_await`) release the OCaml runtime
lock, so branch threads awaiting C futures do not serialize on it.
Ctypes foreign calls do release the lock while in C code, which is
why the plan proceeds; if CI shows serialization, the documented
fallback (C-owned branch execution, spec §10.2) must be amended in
before Task 5 relies on it.

## Decision recorded

Scheduler placement: OCaml branch threads submitting jobs through the
async ctypes surface (expected path), pending the CI OCaml-leg result
above. No product code changed by the spike itself.
