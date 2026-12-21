# Full Audit, Fixes, and Documentation Rewrite Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Audit every layer of Apollo on `develop`, fix every confirmed defect, and rewrite public and contributor documentation as a timeless, accurate description of the shipped driver-platform system.

**Architecture:** Baseline first, then parallel per-layer audit agents returning ranked, evidence-backed findings; each candidate finding is reproduced before any fix; fixes land per layer with regression tests; documentation is rewritten last, against verified behaviour, then the whole tree is re-verified (`make test` + docs build).

**Tech Stack:** C11/CMake/ctest, OCaml/dune/menhir/ctypes, C++ (simulated_plug fixture), Docusaurus/npm, GitHub Actions.

**Spec:** `docs/superpowers/specs/2026-12-21-full-audit-and-docs-design.md`

## Global Constraints

- Plugin ABI v1 frozen: `lib/core/include/apollo/driver.h` status numerics (`OK=0, ERR_CONNECT=-1, ERR_SEND=-2, ERR_TIMEOUT=-3, ERR_UNSUPPORTED=-4, ERR_INVALID_PLUGIN=-5, ERR_ABI=-6, ERR_INVALID_ARG=-7, ERR_CANCELLED=-8`) and struct layouts do not change.
- Layers strict: drivers → C interface → OCaml APIs → apps; apps never duplicate FFI/loader logic.
- No physical bulb in any automated check; debug/simulated drivers and near-zero waits only; never run `loop inf:` examples in tests.
- A Sun program with an unknown colour/device/driver or out-of-range literal must fail in the shared checker before any device is contacted.
- `docs/sun-language.md` is canonical; code is brought to it, not the reverse (factual spec corrections only, with the correction noted in the commit, not in public prose).
- Documentation presents the current system directly: no "formerly / removed / now / changed / migration" delta framing in `README.md`, `docs/*.md` site pages, `AGENTS.md`, or `docs/drivers-and-c-interface.md`. Dated historical records (shipped-release changelog entries, dated specs/plans under `docs/superpowers/`) keep their substance; only misleading status headers are corrected.
- `make test` = CMake build + `ctest` + `dune test`; docs build (`npm run build -w @apollo/docs`) is separate and must also pass.

## Review Focus

- Malformed/hostile plugin folder (missing manifest, name≠folder, path-traversal `@plugin`, ABI mismatch, truncated `build` output): `apollo plugins verify` and `apollo run` must reject with a named error and never load it into a scene.
- Scene referencing a registered device whose driver is missing/invalid, or an inline device colliding with a registered name: checker must fail before any device contact, naming the problem.
- `parallel:` branch error or SIGINT mid-flight: queued jobs cancelled, running jobs awaited, exit 130 on interrupt, no hang and no execution after the block on error.
- Settle-gated scheduler: same-device jobs never overlap; next job waits `last completion + max(prev capability settle, device settle)`; a gated device never blocks ready devices.
- Garbage CLI inputs (unknown subcommand/flag, bad port/settle, duplicate `devices add`, missing script): non-zero exit, usage/error on stderr, no partial registry write (atomicity preserved).

---

### Task 1: Baseline build and test

**Files:**
- No code changes; records results in the audit report (Task 3 output).

**Interfaces:**
- Consumes: clean `develop` at `09dcc9a` or later.
- Produces: baseline pass/fail list used by every later task to distinguish pre-existing failures from regressions.

- [ ] **Step 1: Run the baseline**

Run: `eval $(opam env --switch=apollo) && make clean && make test`
Expected: record exact pass/fail per suite (ctest scheduler tests, each dune test executable). Any failure is a Task 3 finding, not a Task 1 fix.

- [ ] **Step 2: Run the docs build baseline**

Run: `npm install && npm run build -w @apollo/docs`
Expected: record pass/fail and warnings.

- [ ] **Step 3: Check tree cleanliness**

Run: `git status --porcelain`
Expected: only this plan/design (if uncommitted) — note any pre-existing dirty state before proceeding.

### Task 2: Parallel per-layer audit

**Files:**
- Read-only. Outputs are finding lists consumed by Task 3; no files created.

**Interfaces:**
- Consumes: Task 1 baseline.
- Produces: per-layer ranked findings, each with `file:line`, the concrete defect, reproduction steps, and severity (crash/memory-safety > wrong behaviour vs spec > robustness > style/debt).

- [ ] **Step 1: Dispatch one audit agent per layer, in parallel**

Layers: (a) C core — `lib/core/src/{registry,loader,device,scheduler}.c`, `tools/plugin_probe.c`; (b) drivers — `lib/drivers/{kasa,debug,simulated_plug}` incl. `driver_util.h` usage, truncation, partial send/recv; (c) OCaml binding + CLI — `lib/ocaml`, `apps/interpreter/bin/main.ml`; (d) Sun frontend — lexer/parser/AST/checker/eval incl. `parallel:` and interrupt lifecycle; (e) LSP + editors — `apps/lsp`, `editors/{vscode,nvim}`; (f) build/CI/install — `CMakeLists.txt`, per-dir CMake, `Makefile`, `.github/workflows/ci.yml`, `package.json`.

Each agent prompt requires: read the layer's code and its tests, compare behaviour against `docs/sun-language.md` and `docs/drivers-and-c-interface.md`, return only evidence-backed findings (no speculation), each with a minimal reproduction.

- [ ] **Step 2: Collect and de-duplicate**

Merge findings; drop duplicates citing the same `file:line`; keep the strongest reproduction for each.

### Task 3: Triage and reproduction

**Files:**
- Modify: audit report section of this plan's execution notes (or a scratch file under `/tmp/opencode/`).

**Interfaces:**
- Consumes: Task 2 findings.
- Produces: confirmed-defect list (reproduced) vs rejected list (not reproduced, with reason). Only confirmed defects enter Tasks 4–8.

- [ ] **Step 1: Reproduce each candidate finding**

For each: run the minimal reproduction (test binary, CLI invocation with debug/simulated driver, or a focused unit test). A finding is confirmed only with observed wrong output/crash/spec contradiction.

- [ ] **Step 2: Rank confirmed defects**

Order: memory-safety/crash → spec-contradicting behaviour → checker-before-contact violations → CLI/registry robustness → build/install → documentation drift (documentation drift is handled wholesale in Task 9, but code-contradicting doc claims discovered here are recorded as evidence for it).

### Task 4: Fix C core defects

**Files:**
- Modify: `lib/core/src/{registry,loader,device,scheduler}.c`, `lib/core/include/apollo/*.h` (ABI-frozen: no numeric/layout change), `tools/plugin_probe.c` — only as confirmed in Task 3.
- Test: `lib/core/test/test_scheduler.c`, `lib/core/test/test_main.c`, fixtures under `lib/core/test/fixtures/`.

**Interfaces:**
- Consumes: confirmed defects in `lib/core`/`tools`.
- Produces: fixed functions with unchanged public signatures unless Task 3 proves a signature is the defect (then caller tasks update in the same commit).

- [ ] **Step 1: Write the failing test for each confirmed defect**

One test per defect in the existing C harness style (`test_main.c` registration / `test_scheduler.c` fake clock). Review Focus coverage: scheduler same-device non-overlap and settle gate `max(prev capability settle, device settle)` pinned here if not already covered.

- [ ] **Step 2: Run tests to verify they fail**

Run: `cmake -B build -DAPOLLO_BUILD_TESTS=ON && cmake --build build && ctest --test-dir build --output-on-failure`
Expected: FAIL at the new tests, pass elsewhere.

- [ ] **Step 3: Implement the minimal fix per defect**

No unrelated refactoring; preserve error-code taxonomy and ownership rules (connector `destroy`, never `dlclose`).

- [ ] **Step 4: Run tests to verify they pass**

Run: same ctest command. Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add lib/core tools
git commit -m "fix(core): <defect> (audit 2026-12-21)"
```

### Task 5: Fix driver defects

**Files:**
- Modify: `lib/drivers/kasa/src/kasa.c`, `lib/drivers/debug/src/debug.c`, `lib/drivers/simulated_plug/src/simulated_plug.cpp`, `lib/core/include/apollo/driver_util.h` — only as confirmed.
- Test: existing OCaml/C suites exercising the drivers via scenes; add a test where the harness allows (debug/simulated only, never Kasa hardware).

**Interfaces:**
- Consumes: confirmed driver defects; Task 4's fixed core signatures.
- Produces: drivers whose `build` respects buffer bounds, whose transport uses `driver_util.h` checked helpers, and whose manifests (`driver.sun`) match their descriptors exactly.

- [ ] **Step 1: Write failing tests / reproductions per defect.** Debug-driver scenes via `dune test` cases in `apps/interpreter/test/`; simulated_plug via `$SIMPLUG_LOG` timestamp assertions.
- [ ] **Step 2: Verify failure, implement minimal fix, verify pass** (same command pattern as Task 4, plus `eval $(opam env --switch=apollo) && dune test` from repo root if interpreter tests are touched).
- [ ] **Step 3: Confirm manifest↔descriptor agreement** by running `apollo plugins verify` against a build tree for `kasa`, `debug`, `simulated_plug`; record output. Expected: all valid.
- [ ] **Step 4: Commit** per defect group: `git commit -m "fix(drivers): <defect> (audit 2026-12-21)"`.

### Task 6: Fix OCaml binding defects

**Files:**
- Modify: `lib/ocaml/apollo.ml`, `lib/ocaml/apollo.mli` — only as confirmed.
- Test: `apps/interpreter/test/test_apollo.ml`.

**Interfaces:**
- Consumes: confirmed binding defects; Task 4/5 signatures (`Apollo.invoke`, scheduler submit/await surface).
- Produces: binding where every status maps to the documented `Apollo` error, args are written back correctly (cf. the historical `setf` discard class of bug), and no ctypes type is exposed to apps.

- [ ] **Step 1: Write failing test per defect** in `test_apollo.ml` style.
- [ ] **Step 2: Verify fail → minimal fix → verify pass:** `eval $(opam env --switch=apollo) && cd apps/interpreter && dune test test/test_apollo.exe` (adjust to the actual dune test target name in `test/dune`).
- [ ] **Step 3: Commit:** `git commit -m "fix(ocaml): <defect> (audit 2026-12-21)"`.

### Task 7: Fix Sun frontend, checker, eval, and CLI defects

**Files:**
- Modify: `apps/interpreter/lib/{lexer,parser,check,eval,plugins,devices,color}/`, `apps/interpreter/bin/main.ml` — only as confirmed.
- Test: `apps/interpreter/test/test_{sun_parser,sun_check,sun_devices,sun_plugins,interpreter,apollo_cli,spike_threads}.ml`.

**Interfaces:**
- Consumes: confirmed frontend defects; Task 6 binding surface.
- Produces: checker that fails before any device contact for unknown driver/device/colour and out-of-range literals; `parallel:`/interrupt semantics per spec §Execution semantics; CLI subcommands (`run`, `plugins list|verify`, `devices add|list|show|discover`) with non-zero exits and atomic registry writes on garbage input (Review Focus items 2, 3, 5 pinned here).

- [ ] **Step 1: Write failing test per defect** (checker cases assert diagnostics + no device contact via debug driver; CLI cases assert exit code/stderr; parallel cases assert join/abort and SIGINT exit 130 where harnessable).
- [ ] **Step 2: Verify fail → minimal fix → verify pass:** `eval $(opam env --switch=apollo) && dune test` at repo root.
- [ ] **Step 3: Commit** per defect group: `git commit -m "fix(sun): <defect> (audit 2026-12-21)"`.

### Task 8: Fix LSP, editors, build, CI, and install defects

**Files:**
- Modify: `apps/lsp/lib/server.ml`, `editors/{vscode,nvim}/…`, `CMakeLists.txt`, `lib/**/CMakeLists.txt`, `Makefile`, `.github/workflows/ci.yml`, `package.json` — only as confirmed.
- Test: `apps/lsp/test/test_lsp.ml`; `make test`; `npm run build -w @apollo/docs`; a scratch-prefix `cmake --install` smoke check (binary runs `apollo run` on `examples/finite.sun` with debug driver, no hardware).

**Interfaces:**
- Consumes: confirmed LSP/editor/build defects; Tasks 4–7 public surfaces.
- Produces: LSP diagnostics from the same `Sun_check` context the CLI uses; editor grammars covering current directives (`using/address/id/port/settle`, `parallel:`); install layout (`bin/apollo`, `libexec/apollo/apollo-plugin-probe`, `share/apollo/plugins/*`, headers) that actually runs from a clean prefix.

- [ ] **Step 1: Write failing test/reproduction per defect** (LSP protocol test, grammar corpus entry in `editors/test-corpus/`, or install smoke script).
- [ ] **Step 2: Verify fail → minimal fix → verify pass.**
- [ ] **Step 3: Commit** per defect group with subsystem prefix.

### Task 9: Rewrite public and contributor documentation

**Files:**
- Modify: `README.md`, `docs/{intro,quickstart,sun-examples,architecture,apis,editors,drivers-and-c-interface}.md`, `docs/sun-language.md` (presentation/corrections only), `apps/docs/docusaurus.config.ts` + `sidebars.js` (only if page structure changes), `AGENTS.md`, `CHANGELOG.md` (Unreleased section), `lib/drivers/README.md`, `lib/drivers/simulated_plug/README.md`, `editors/vscode/README.md`, `editors/nvim/README.md`, `apps/interpreter/lib/plugins` / LSP README if present, design-spec status header in `docs/superpowers/specs/2026-12-20-apollo-driver-platform-design.md`.
- Test: `npm run build -w @apollo/docs`; link/anchor sanity by building; grep gate below.

**Interfaces:**
- Consumes: verified behaviour after Tasks 4–8 (command lines, exit codes, file locations, defaults — all taken from the fixed code, not from old docs).
- Produces: documentation that describes the current system directly.

- [ ] **Step 1: Rewrite `README.md`** against verified behaviour: quick start (`make build/test/run`, `apollo run <file.sun>`), component table matching the actual tree, architecture layers, no delta framing.
- [ ] **Step 2: Rewrite site pages** (`intro`, `quickstart`, `sun-examples`, `architecture`, `apis`, `editors`) and `docs/drivers-and-c-interface.md` as the canonical driver-author contract (ABI, manifest grammar, capability registry, threading, settle, discovery, trust statement: verification proves validity, not safety).
- [ ] **Step 3: Correct `docs/sun-language.md`** presentation so grammar, validation, execution semantics (incl. `parallel:`, registry resolution order), and decisions match the fixed checker/eval exactly; no change-narrative prose.
- [ ] **Step 4: Rewrite contributor docs**: `AGENTS.md` (directory map, build/test commands, testing rules, decisions summary — every claim re-verified against the tree), driver READMEs, editor READMEs; fix the design spec's status header to reflect shipped reality; rewrite `CHANGELOG.md` Unreleased as a plain current-state summary without removal/migration framing for unshipped work, leaving shipped-release entries intact.
- [ ] **Step 5: Grep gate for delta framing**

Run: `grep -rnE "formerly|previously|no longer|removal|removed|migration|used to|now (replaces|ships)" README.md docs/*.md AGENTS.md lib/drivers/README.md`
Expected: no hits in prose (historical dated records under `docs/superpowers/` and shipped CHANGELOG entries exempt); fix any hit by rewriting the sentence as a direct statement.

- [ ] **Step 6: Verify docs build**

Run: `npm run build -w @apollo/docs`
Expected: PASS, no broken-link errors.

- [ ] **Step 7: Commit**

```bash
git add README.md docs AGENTS.md CHANGELOG.md lib/drivers editors apps/docs
git commit -m "docs: rewrite public and contributor documentation (audit 2026-12-21)"
```

### Task 10: Final verification

**Files:** none (verification only).

**Interfaces:**
- Consumes: Tasks 4–9.
- Produces: evidence-backed completion claim.

- [ ] **Step 1: Full test run**

Run: `eval $(opam env --switch=apollo) && make clean && make test`
Expected: PASS (ctest + all dune tests), compared against Task 1 baseline.

- [ ] **Step 2: Docs build + install smoke**

Run: `npm run build -w @apollo/docs` and the Task 8 install-prefix smoke check. Expected: PASS.

- [ ] **Step 3: Diff review**

Run: `git diff --stat origin/develop...HEAD` (or equivalent base) and skim every hunk for: ABI changes (must be none), delta-framing language in docs (must be none), physical-bulb or `loop inf:` in tests (must be none).

- [ ] **Step 4: Report**

Summarise: baseline → confirmed defects fixed (per task), rejected findings, docs rewritten, exact test/build outputs. No success claim without the Step 1–2 output in hand.
