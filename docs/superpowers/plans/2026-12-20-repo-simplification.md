# Repository Simplification Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Remove the Go HTTP server, dashboard, and TypeScript client so the repo is the C API + interpreter (plus retained LSP, docs site, editors).

**Architecture:** Delete the three HTTP-stack packages and scrub every reference (Makefile, CI, npm workspaces, docs). No code changes to `lib/core`, `lib/drivers`, `lib/ocaml`, `apps/interpreter`, `apps/lsp`, `editors/`, or the Docusaurus app beyond workspace wiring.

**Tech Stack:** CMake, dune/OCaml, npm (docs site only), GitHub Actions

**Spec:** `docs/superpowers/specs/2026-12-20-apollo-driver-platform-design.md` (§3, §11 Q12/Q13/Q15, §12 phase 1)

## Global Constraints

- Retained pieces: `apps/lsp`, `apps/docs` (Docusaurus), `editors/{vscode,nvim}`, all of `docs/` content.
- Driver names `"kasa"`/`"debug"` and existing C status numerics are frozen public contract.
- No physical bulb in any automated check (debug driver only).
- `make test` green at the end of this plan, with Go/TypeScript steps removed.

## Review Focus

- A leftover reference (Makefile/CI/docs) to a deleted package breaks CI — most likely failure; pinned by Task 4's grep.
- `package.json` workspaces still listing deleted packages breaks `npm ci` — pinned by Task 3.
- The docs site build must still pass with npm reduced to one workspace — pinned by Task 5.
- Q15 (HTTP contract) references in `docs/sun-language.md` must be marked superseded, not silently deleted — pinned by Task 5.
- `vercel.json` (dashboard/docs deployment) must not point at deleted apps — pinned by Task 3.

---

## File Structure

- Delete: `apps/server/`, `apps/dashboard/`, `lib/typescript/`
- Modify: `Makefile`, `package.json`, `.github/workflows/ci.yml`, `README.md`, `AGENTS.md`, `CHANGELOG.md`, `docs/sun-language.md` (Q12/Q13/Q15 superseded notes), `docs/architecture.md`, `docs/apis.md`, `docs/drivers-and-c-interface.md` (Go sections removed; full rewrite comes in the device-registry plan)
- Regenerate: `package-lock.json` (via `npm install`)

### Task 1: Baseline capture

**Files:**
- No changes (verification only)

**Interfaces:**
- Consumes: current `make test` (CMake + dune + Go + TypeScript)
- Produces: recorded baseline output to compare against in Task 4

- [ ] **Step 1: Run the current full test suite and record pass/fail per step**

Run: `make test 2>&1 | tee /tmp/opencode/baseline-test.log`
Expected: exit 0 (or record pre-existing failures verbatim).

- [ ] **Step 2: Record the inventory to delete**

Run: `du -sh apps/server apps/dashboard lib/typescript && git status --short`
Expected: directories exist; working tree clean except the design doc.

- [ ] **Step 3: Commit nothing**

(Checkpoint only.)

### Task 2: Delete the HTTP stack packages

**Files:**
- Delete: `apps/server/`, `apps/dashboard/`, `lib/typescript/`

**Interfaces:**
- Consumes: Task 1 inventory
- Produces: tree without the three packages

- [ ] **Step 1: Write the failing check**

```bash
# expect FAIL before deletion completes wiring (Task 3), PASS after:
test ! -e apps/server && test ! -e apps/dashboard && test ! -e lib/typescript
```

- [ ] **Step 2: Run it**

Run: `test ! -e apps/server && echo ABSENT || echo PRESENT`
Expected: `PRESENT` (fails the goal state).

- [ ] **Step 3: Delete the three directories**

Run: `git rm -r apps/server apps/dashboard lib/typescript`
Expected: staged deletions, nothing else.

- [ ] **Step 4: Run the check again**

Run: `test ! -e apps/server && test ! -e apps/dashboard && test ! -e lib/typescript`
Expected: exit 0.

- [ ] **Step 5: Commit**

```bash
git add -A && git commit -m "remove Go server, dashboard, and TypeScript client"
```

### Task 3: Scrub build/package wiring

**Files:**
- Modify: `Makefile`, `package.json`, `vercel.json` (delete), `.github/workflows/ci.yml`
- Regenerate: `package-lock.json`

**Interfaces:**
- Consumes: Task 2 deletions
- Produces: `make test` = CMake + dune only; npm workspaces = `["apps/docs"]` only; CI without Go/Node-dashboard steps

- [ ] **Step 1: Write the failing check**

```bash
grep -rn "apps/server\|apps/dashboard\|@apollo/typescript\|go run\|go test" \
  Makefile package.json .github/workflows/ci.yml
```
Expected: matches found (fail).

- [ ] **Step 2: Run it to confirm**

Run: the grep above.
Expected: hits in `Makefile` (`server:`, go/npm test steps), `package.json` (workspaces + scripts), `ci.yml` (setup-go, dashboard build, gofmt/vet).

- [ ] **Step 3: Edit the three files**

- `Makefile`: delete the `server:` target and its `.PHONY` entry; `test:` keeps only the CMake/`dune test` lines; keep `docs:`.
- `package.json`: `"workspaces": ["apps/docs"]`; delete the `test`/`build` scripts that targeted deleted workspaces.
- Delete `vercel.json`.
- `ci.yml`: remove `setup-go`, Node cache/install unless needed for docs build (keep Node 20 + `npm ci` *only* if the docs build step remains), the dashboard build step, and the gofmt/vet step; the docs-site build step stays.

- [ ] **Step 4: Regenerate the lockfile and verify**

Run: `npm install && grep -c '"apps/dashboard"\|"lib/typescript"' package-lock.json || true`
Expected: `npm install` succeeds; grep count 0.

- [ ] **Step 5: Commit**

```bash
git add Makefile package.json package-lock.json .github/workflows/ci.yml vercel.json
git commit -m "scrub build and CI wiring for removed HTTP stack"
```

### Task 4: Full native test pass

**Files:**
- No changes unless failures surface (fix only wiring fallout)

**Interfaces:**
- Consumes: Tasks 2–3
- Produces: green `make test` without Go/TypeScript

- [ ] **Step 1: Run the suite**

Run: `make test`
Expected: exit 0; no `go`/`npm test -w @apollo/typescript` steps execute.

- [ ] **Step 2: Grep for stragglers in retained code**

Run: `grep -rn "apps/server\|apps/dashboard\|@apollo/typescript\|8080" lib/core lib/drivers lib/ocaml apps/interpreter apps/lsp editors CMakeLists.txt`
Expected: no hits (docs hits are Task 5's job).

- [ ] **Step 3: Commit (only if fixes were needed)**

```bash
git commit -m "fix wiring fallout from HTTP stack removal"
```

### Task 5: Docs and decision-record cleanup

**Files:**
- Modify: `README.md`, `AGENTS.md`, `CHANGELOG.md`, `docs/sun-language.md`, `docs/architecture.md`, `docs/apis.md`, `docs/drivers-and-c-interface.md`

**Interfaces:**
- Consumes: Task 4 green tree
- Produces: docs describing C API + interpreter only; Q12/Q13/Q15 marked superseded (not deleted)

- [ ] **Step 1: Write the failing check**

```bash
grep -rn "apps/server\|Go server\|@apollo/typescript\|dashboard" README.md AGENTS.md docs/architecture.md docs/apis.md docs/drivers-and-c-interface.md
```
Expected: hits (fail).

- [ ] **Step 2: Run it**

Run: the grep above.
Expected: hits in architecture/API/driver pages and AGENTS layer table.

- [ ] **Step 3: Rewrite the affected sections**

- Remove Go/TypeScript/dashboard layers from architecture and driver pages; state the layered architecture is now drivers → C interface → OCaml API → interpreter/LSP.
- `AGENTS.md`: drop server/dashboard/TS rows and `make server`; record Q12/Q13/Q15 as superseded by the driver-platform design.
- `docs/sun-language.md`: annotate Q12/Q13/Q15 superseded with a pointer to the design doc.
- `CHANGELOG.md`: add an Unreleased entry recording the removal.

- [ ] **Step 4: Verify docs build and re-grep**

Run: `npm run build -w @apollo/docs`
Expected: exit 0. Re-run Step 1 grep: hits only in historical/superseded notes.

- [ ] **Step 5: Commit**

```bash
git commit -m "docs: remove HTTP stack, mark Q12/Q13/Q15 superseded"
```
