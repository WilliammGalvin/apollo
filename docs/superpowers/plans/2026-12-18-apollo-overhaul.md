# Apollo Overhaul Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Restructure Apollo from its current layout (`lib/connectors`, `server`, `interpreter`, Next.js `web`) into the target layered architecture — drivers → C interface → OCaml/TypeScript APIs → apps — with a practical Sun scene-runner language, shared parsing/checking, editor highlighting, a lightweight `sun-lsp`, and proper release artifacts.

**Architecture:** The C core in `lib/core` remains the contract between hardware drivers and all callers. Drivers move to `lib/drivers/{kasa,debug}` and self-register by name. The OCaml API (`lib/ocaml`) wraps the C library directly for OCaml consumers; the Go server (`apps/server`) fronts the same C API over HTTP for the TypeScript API (`lib/typescript`), which the React+Vite dashboard (`apps/dashboard`) consumes. The Sun interpreter (`apps/interpreter`) and the language server (`apps/lsp`) share one OCaml frontend (lexer, parser, AST with ranges, semantic checker); editor support lives in `editors/{vscode,nvim}` and mirrors `docs/sun-language.md`.

**Tech Stack:** C (CMake 3.20+), Go 1.22+ with cgo, OCaml with dune 3.21 / menhir 2.1 / sedlex / ctypes, TypeScript, React + Vite, Node.js 20+.

**Spec:** This plan implements the Apollo overhaul brief compiled from the project-owner design discussion (layered architecture, Sun scene-runner scope, LSP/highlighter plan, and recommendations). No committed spec file exists in the repo yet; Task 1 creates `docs/sun-language.md` and root `AGENTS.md` as the durable spec artifacts. Current-state facts below are grounded in `README.md` and the code cited per task.

## Global Constraints

- CMake 3.20+; Go 1.22+; Node.js 20+ and npm; OCaml with `dune` and `menhir` (per `README.md:24-30`).
- Dune project currently pins `(lang dune 3.21)` and `(using menhir 2.1)` (`interpreter/dune-project:1-3`).
- Go module is currently `github.com/william/apollo-server` with `go 1.22` (`server/go.mod:1-3`); the git remote is `github.com/williammgalvin/apollo`. Reconcile in Task 1; do not silently rename imports without updating the module path everywhere.
- Server listens on `:8080`; omitted `name` defaults to `lighta` (`server/main.go`, `README.md:58,82`).
- HTTP endpoints and query contract are preserved unless a task states a change: `GET /api/on`, `/api/off`, `/api/brightness?v=`, `/api/hsv?h=&s=&v=`, `/api/temp?t=` (`README.md:76-80`).
- Sun target syntax uses `@` directives (`@device`, `@color`, `@group`), `start:` as canonical entry, `%` line comments, explicit duration units (`ms`, `s`, `m`), sequential execution, finite/infinite loops. `#` and `main:` are current syntax only.
- Layers are strict: drivers → C interface → OCaml/TypeScript API → apps. Apps must not duplicate FFI, endpoint, or driver logic.
- No physical bulb may be required by any automated check. Tests use the debug driver and near-zero waits.
- This is one master plan covering several subsystems (native restructure, Sun frontend, APIs, dashboard, LSP/editors, release). Execute stages in order; each stage ends in a working, testable tree. `make build` must stay green at every stage boundary once the OCaml toolchain is present (see Risks).

## Source Reconciliation (current vs. target)

| Source | Status | Authority |
|---|---|---|
| `README.md` | Committed, describes current code accurately at a high level | Current-state truth for layout, prerequisites, endpoints |
| Code under `lib/`, `server/`, `interpreter/`, `web/` | Committed | Ground truth where README is vague (e.g. statuses ignored in Go, hardcoded `scripts/main.sun`, dummy lexer positions) |
| Overhaul brief (owner design discussion) | **Not committed anywhere in the repo** | Target-state truth: layers, `@` syntax, scene-runner Sun, React+Vite dashboard, LSP/highlighters, driver formalization |
| `interpreter/dune-project`, `interpreter.opam` | Committed but placeholder metadata (`username/reponame`, “Author Name”, “A short synopsis”) | Must be fixed in Task 1; do not treat as real metadata |
| `interpreter/scripts/main.sun` | Committed sample using `#device`, `#color`, `start:`, `loop inf:` | Aspirational: `start:`/`loop`/`#color` are **not** in the current grammar (`parser.mly` has `main:`, no colour/loop productions) |
| `web/` (Next.js 16.1.6 scaffold) | Committed WIP | Superseded by target React+Vite dashboard; removal is planned, not a bug fix |
| Root `AGENTS.md`, `LICENSE*`, `docs/`, CI | **Absent** (verified by glob: only `README.md` matches) | Created in Task 1 / release task |

Conflicts resolved by this plan: connectors → drivers (rename, same interface); dashboard Next.js → React+Vite; Sun `#`/`main:` → `@`/`start:` (breaking, migration in Task 4); hardcoded interpreter path → CLI argument; TS-over-HTTP (browser cannot call `libapollo.so`) with Go retained as `apps/server`.

## Contracts

### C API (`lib/core/include/apollo/light.h`, `registry.h`) — preserved, formalized

- Types: `apollo_status_t` (`APOLLO_OK=0`, `APOLLO_ERR_CONNECT=-1`, `APOLLO_ERR_SEND=-2`, `APOLLO_ERR_TIMEOUT=-3`), `apollo_connector_t` (vtable: `send_command`, `build_on`, `build_brightness`, `build_hsv`, `build_color_temp`), `apollo_light_t { char host[64]; int port; apollo_connector_t *connector; }`.
- Operations: `apollo_light_init`, `apollo_light_on`, `apollo_light_off`, `apollo_light_brightness`, `apollo_light_hsv`, `apollo_light_color_temp`.
- Registry: `apollo_register_connector(name, factory)`, `apollo_create_connector(name) -> apollo_connector_t* | NULL`; capacity currently 32 (`registry.c:6`).
- Driver contract: constructor returning a fully populated vtable + self-registration under a stable name (`kasa_connector_new`, `debug_connector_new`). New hardware = new driver in `lib/drivers/<name>/`; core and callers unchanged.
- Semantics to fix in Task 6: `light.c` currently ignores `build_*` return values and collapses all send failures to `APOLLO_ERR_SEND`. Target: propagate build failures; keep status enum unchanged for compatibility.

### OCaml API (`lib/ocaml`, module `Apollo`) — new formal surface over current `ffi.ml`

```ocaml
type t (*_initialized light*)
val create_connector : string -> (connector, string) result
val init : host:string -> port:int -> connector -> (t, string) result
val on : t -> (unit, string) result
val off : t -> (unit, string) result
val brightness : t -> int -> (unit, string) result
val hsv : t -> int -> int -> int -> (unit, string) result
val color_temp : t -> int -> (unit, string) result
```

`lib/ocaml` owns `dlopen("libapollo.so")`, ctypes structs (`apollo_light`, `apollo_connector`), and status→error translation. Apps never touch ctypes.

### HTTP API (`apps/server`) — preserved paths, tightened validation

| Endpoint | Params | Success | Errors (target) |
|---|---|---|---|
| `GET /api/on` | `name?` default `lighta` | `200 {"status":"on"}` | `404 {"error":"unknown device"}` |
| `GET /api/off` | `name?` | `200 {"status":"off"}` | `404` as above |
| `GET /api/brightness` | `name?`, `v` 0–100 | `200 {"status":"brightness <v>"}` | `400` missing/non-integer/out-of-range `v` (new) |
| `GET /api/hsv` | `name?`, `h` 0–360, `s`/`v` 0–100 | `200 {"status":"hsv <h> <s> <v>"}` | `400` invalid params (new) |
| `GET /api/temp` | `name?`, `t` integer | `200 {"status":"temp <t>"}` | `400` invalid `t` (new); range per Open Decision Q1 |

Native (`apollo_status_t != 0`) failures: `502 {"error":"device command failed"}` (new; today Go ignores statuses). Method handling today accepts any method; plan keeps handlers as-is unless Task 7 decides to restrict to GET.

### TypeScript API (`lib/typescript`)

```ts
export interface ApolloClientOptions { baseUrl?: string } // default "http://localhost:8080/api"
export interface Hsv { h: number; s: number; v: number }
export class ApolloError extends Error { status?: number }
export function createApolloClient(opts?: ApolloClientOptions): {
  on(device?: string): Promise<void>;
  off(device?: string): Promise<void>;
  setBrightness(device: string | undefined, v: number): Promise<void>;
  setHsv(device: string | undefined, hsv: Hsv): Promise<void>;
  setColorTemp(device: string | undefined, t: number): Promise<void>;
}
```

Non-2xx responses reject with `ApolloError` carrying the HTTP status and server `error` text.

### Sun language (canonical spec produced in Task 1, implemented in Tasks 3–4)

```sun
% comment
@device A [ "10.88.111.62", 9999, "kasa" ]
@color warm = rgb 255 180 80
@group all = [A, B]
start:
  all on
  A hsv warm
  A hsv 120 100 100
  B temp 2700
  wait 500ms
  loop 3:            % (indented block follows)
    A brightness 50
  loop inf:
    all off
```

Grammar facts: declarations (`@device/@color/@group`) precede exactly one `start:` block; targets are device or flat-group names; durations require units; loops take a non-negative integer or `inf` and nest by indentation; execution is strictly sequential. RGB is canonical for `@color`; named colours convert to HSV at command time.

Validation ranges (checker, Task 3): brightness 0–100; RGB 0–255; hue 0–360; saturation/value 0–100; port 1–65535; loop count ≥ 0. Temperature range is Open Decision Q1.

### Shared diagnostics (`Sun_check`)

```ocaml
type range = { file: string; start_line:int; start_col:int; end_line:int; end_col:int } (* 1-based lines, 0-based cols for LSP *)
type diagnostic = { range; message: string; severity: [`Error] }
val check_program : Ast.program -> diagnostic list
```

One checker serves interpreter (fatal, non-zero exit) and LSP (`publishDiagnostics`, `source="sun"`).

### LSP (`apps/lsp`, binary `sun-lsp`)

Stdio JSON-RPC. MVP: `initialize`, `shutdown`/`exit`, `textDocument/didOpen|didChange|didClose` (full sync), `publishDiagnostics`. Then: `hover`, `completion`, `definition`, `documentSymbol`. Decision gate in Task 10: hand-rolled minimal JSON-RPC vs. OCaml `lsp`/`jsonrpc` libraries from ocaml-lsp (Exa shows the `lsp` package exists and is IO-agnostic, but its `Io.Make` functor is reportedly complex to bootstrap; hand-rolled is the plan default for this small surface).

## Review Focus

- A Sun program with an unknown colour/device or out-of-range literal must fail in the checker before any device is contacted — pinned in Task 3.
- A group command where one member’s driver fails must not silently report overall success — pinned in Task 5 tests (debug driver cannot fail; test via injected failing OCaml API stub or documented abort semantics).
- HTTP callers passing missing/garbage numeric params must receive `400`, never a command with value 0 — pinned in Task 7.
- `loop inf:` examples must never run in automated tests; finite loops with `wait 0s`/`500ms` only — pinned in Tasks 4–5.
- Moving Go to `apps/server` breaks relative cgo `-I/-L` paths and `LD_LIBRARY_PATH` in the `Makefile`; the build must be re-verified at that exact stage — Task 7.

## Risks & Mitigations

- **No OCaml toolchain in the current environment** (verified: `dune: command not found`; C and Go baselines pass). Mitigation: Task 1 records exact prerequisites; no stage is marked done on C/Go-only evidence.
- **cgo relative paths** (`server/main.go:5-6` uses `../lib/...`, `../build/...`): moving to `apps/server` changes depth. Mitigation: Task 7 updates paths and re-runs `make server` + curl checks with debug driver.
- **Driver registration depends on linking**: constructors run via `__attribute__((constructor))` only if the aggregate `libapollo.so` links all drivers (current `CMakeLists.txt:9-10` does). Mitigation: keep the aggregate target; test unknown-connector and debug-driver paths after any CMake change.
- **Kasa hardware variance**: only legacy port-9999 behavior is evidenced in-repo. Mitigation: no new device claims; hardware checks remain manual/out of automated verification.
- **Breaking syntax change** `#`→`@`, `main:`→`start:`: mitigation is one coordinated migration task updating lexer, parser, examples, highlighters, and spec together; `main:` alias retained only if Open Decision Q6 selects it.
- **Placeholder metadata** (`dune-project`, `interpreter.opam`, `go.mod` module mismatch): mitigation Task 1 fixes all before release tagging.
- **Dashboard framework swap** loses current Tailwind/Next config: acceptable, target is minimal Vite; do not port Next-specific code.

## Open Decisions (recorded, not silently decided)

- **Q1 Colour-temperature range:** no agreed numeric range; README says “kelvin-ish”. Task 3 checker must not invent one until owner picks (options: positive int only, or a bounded Kelvin range).
- **Q2 RGB→HSV rounding/hue normalization:** rounding mode for int sat/val; hue 360 → 0 mapping. Task 4 must pin with unit tests once chosen.
- **Q3 Identifier/keyword case:** lexer currently lowercases all words (`lexer.ml:119`), so identifiers are effectively case-insensitive and names lose case. Choose: preserve identifier case + case-insensitive keywords (recommended) or document case-insensitivity.
- **Q4 Tabs:** indentation measures spaces only. Choose reject-with-diagnostic (recommended) vs. support.
- **Q5 String escapes:** current `read_string` handles no escapes. Choose v1 subset (e.g. `\"`, `\\`, `\n`) or none.
- **Q6 `main:` compatibility:** temporary alias vs. clean break with `@` migration.
- **Q7 Duration limits/overflow:** internal unit is ms (int); maximum literal and overflow diagnostics undecided.
- **Q8 Group partial failure:** recommended abort-on-first-failure naming the device; confirm.
- **Q9 Unknown-driver validation:** checker cannot know registered drivers unless the process links the aggregate library; decide static known list (`kasa`, `debug`) vs. runtime-only check. LSP has no native lib, so static list is the pragmatic default.
- **Q10 Configuration evolution:** devices stay literal `[host, port, driver]` in Sun and hardcoded in Go for this overhaul; external config is a later design.
- **Q11 CLI naming/check mode:** binary name (`sun` vs `apollo-sun`), `--check` in v1 or post-v1.
- **Q12 Package names/build integration:** OCaml library names, npm workspaces vs. `file:` dependency for `lib/typescript`, Go module path correction.
- **Q13 Dashboard API URL:** fixed `http://localhost:8080/api` vs. `VITE_APOLLO_API_URL` (Vite only exposes `VITE_`-prefixed vars to client code, per Context7 Vite docs).
- **Q14 LICENSE holder:** MIT text needs the copyright holder’s legal name/year (repo hints: `lib/core/src/apollo.c` “Developed by William Galvin”, remote `williammgalvin/apollo`); confirm before committing Task 1.
- **Q15 HTTP validation status codes:** plan proposes `400`/`502`; confirm these are acceptable contract changes.

---

### Task 1: Spec, `AGENTS.md`, license, and metadata foundation

**Files:**
- Create: `docs/sun-language.md`
- Create: `AGENTS.md`
- Create: `LICENSE.md`
- Create: `CHANGELOG.md`
- Modify: `README.md`
- Modify: `interpreter/dune-project` (regenerates `interpreter.opam` via `dune build` in dev)

**Interfaces:**
- Consumes: overhaul brief (this plan’s Contracts section); remote `github.com/williammgalvin/apollo`.
- Produces: canonical Sun token table + grammar used by Tasks 2–5 and 10–11; `AGENTS.md` contributor/agent rules used by every later task; project metadata (synopsis, authors, maintainers, MIT license, source URL) consumed by opam packaging.

- [ ] **Step 1: Write the placeholder check that fails today**

```bash
grep -rn "username/reponame\|Author Name\|A short synopsis" interpreter/dune-project interpreter/interpreter.opam
test -f AGENTS.md && test -f LICENSE.md && test -f docs/sun-language.md
```

Expected: FAIL (placeholders present, files absent).

- [ ] **Step 2: Run it to verify failure**

Run the command above. Expected: grep matches; `test` fails.

- [ ] **Step 3: Author the four documents**

- `docs/sun-language.md`: token table (directives, keywords, durations, strings, comments), grammar, validation ranges, execution semantics, and explicit non-goals (scheduling, REPL, variables, conditionals, parallel blocks).
- `AGENTS.md`: layered architecture, directory map, dependency rules, build/run commands (`make build`, `make run`, `make server`), no-hardware testing rule (debug driver + near-zero waits), and the Open Decisions list as “ask before changing” items.
- `LICENSE.md`: canonical MIT text with holder/year confirmed per Q14.
- `CHANGELOG.md`: `Unreleased` section noting the overhaul plan and `@` syntax migration.
- Fix `dune-project` placeholders: real source URL from git remote, synopsis/description from README, license `MIT`, authors/maintainers. Regenerate `.opam` with dune (requires toolchain; if unavailable, hand-edit `.opam` to match and note regeneration debt).
- Update `README.md` architecture/build/API sections to describe the target layout with a clear “migration in progress” note; keep prerequisites verbatim.

- [ ] **Step 4: Re-run Step 1**

Expected: PASS (no placeholders; files exist).

- [ ] **Step 5: Commit**

```bash
git add AGENTS.md LICENSE.md CHANGELOG.md docs/sun-language.md README.md interpreter/dune-project interpreter/interpreter.opam
git commit -m "docs: add Sun spec, AGENTS.md, MIT license, and real package metadata"
```

### Task 2: Syntax highlighting for Nvim and VS Code

**Files:**
- Create: `editors/vscode/package.json`
- Create: `editors/vscode/syntaxes/sun.tmLanguage.json`
- Create: `editors/vscode/language-configuration.json`
- Create: `editors/nvim/ftdetect/sun.vim`
- Create: `editors/nvim/syntax/sun.vim`
- Test: `editors/test-corpus/example.sun`

**Interfaces:**
- Consumes: token table from Task 1.
- Produces: `sun` language id, scope `source.sun` (VS Code); `sun` filetype (Nvim). LSP client hookup is Task 11, not here.

- [ ] **Step 1: Write the failing corpus check**

Create `editors/test-corpus/example.sun` containing one of each construct (`@device`, `@color`, `@group`, `start:`, `loop 3:`, `loop inf:`, duration units, string, `%` comment), then:

```bash
test -f editors/vscode/syntaxes/sun.tmLanguage.json && test -f editors/nvim/syntax/sun.vim || echo MISSING
```

Expected: FAIL/MISSING today.

- [ ] **Step 2: Run it to verify failure**

Expected: MISSING.

- [ ] **Step 3: Implement grammars**

- VS Code: `package.json` with `contributes.languages` (`id: sun`, extensions `[".sun"]`) and `contributes.grammars` (`language: sun`, `scopeName: source.sun`, path `./syntaxes/sun.tmLanguage.json`) — the documented contribution shape (Context7 VS Code API docs). Grammar regexes mirror Task 1 token table exactly: directives, keywords, durations (`\d+(ms|s|m)`), strings, `%` comments, numbers.
- Nvim: `ftdetect` assigns filetype `sun` to `*.sun`; `syntax/sun.vim` defines matching highlight groups and links them to standard groups.
- Add snippets only if trivial in the same commit (optional).

- [ ] **Step 4: Verify**

```bash
nvim --headless -u NONE -c "set runtimepath+=editors/nvim" -c "filetype on" -c "syntax on" -c "edit editors/test-corpus/example.sun" -c "set filetype" -c "qa"  # expect: sun
python3 -m json.tool editors/vscode/syntaxes/sun.tmLanguage.json >/dev/null && python3 -m json.tool editors/vscode/package.json >/dev/null && echo GRAMMAR_JSON_OK
```

Manual VS Code check: open corpus file, confirm directives/keywords/durations/comments highlight. Record result in commit message body if manual.

- [ ] **Step 5: Commit**

```bash
git add editors/
git commit -m "feat(editors): add Sun highlighting for VS Code and Nvim"
```

### Task 3: Source ranges, AST v2, and shared semantic checker

**Files:**
- Modify: `interpreter/lib/lexer/lexer.ml` (real positions; preserve identifier case per Q3 decision; `@` token per Q6 migration with Task 4)
- Modify: `interpreter/lib/parser/ast.ml`, `interpreter/lib/parser/parser.mly`
- Create: `interpreter/lib/check/check.ml`, `interpreter/lib/check/sun_check.mli`, `interpreter/lib/check/dune`
- Test: `interpreter/test/test_sun_check.ml`, `interpreter/test/dune`

**Interfaces:**
- Consumes: Task 1 ranges/validation rules.
- Produces: `Sun_check.check_program : Ast.program -> Sun_check.diagnostic list`; AST nodes carry `range` on declarations (device/colour/group name + whole decl) and on every use (target ident, colour ident, literals). Later tasks (4, 5, 10) depend on these exact types.

- [ ] **Step 1: Write failing checker tests**

```ocaml
let%test "unknown colour is an error" =
  Sun_check.check_program prog_with_unknown_colour <> []
let%test "out of range brightness" =
  Sun_check.check_program prog_with_brightness_101 <> []
let%test "duplicate device" =
  Sun_check.check_program prog_with_dup_device <> []
```

(Use the repo’s test style — currently an empty test file with a plain `(test …)` stanza; add assertions in that executable.)

- [ ] **Step 2: Run to verify failure**

Run: `cd interpreter && dune test`
Expected: FAIL (module `Sun_check` missing / toolchain missing — record which).

- [ ] **Step 3: Implement ranges + checker**

- Lexer: emit `(token, start_pos, end_pos)` with real `Lexing.position` (line/byte offset → line/col conversion helper exported for LSP Task 10).
- AST: add `range` fields; keep `[@@deriving show]`.
- Checker: duplicate detection across the unified target namespace (devices+groups) and colour namespace; unknown references; range validation per Contracts. Driver-name validation per Q9 decision (default: known set `{kasa; debug}` behind a single `known_drivers` list).

- [ ] **Step 4: Run tests**

Run: `cd interpreter && dune build && dune test`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add interpreter/lib/lexer interpreter/lib/parser interpreter/lib/check interpreter/test
git commit -m "feat(interpreter): add source ranges and shared semantic checker"
```

### Task 4: Sun grammar v1 and scene-runner evaluator

**Files:**
- Modify: `interpreter/lib/lexer/lexer.ml` (`@` directives, `start`/`loop`/`inf`/`rgb` keywords, duration units)
- Modify: `interpreter/lib/parser/parser.mly`, `interpreter/lib/parser/ast.ml`
- Create: `interpreter/lib/color/color.ml` (RGB→HSV), `interpreter/lib/color/dune`
- Modify: `interpreter/lib/eval/eval.ml`
- Modify: `interpreter/bin/main.ml` (CLI path argument)
- Create: `interpreter/examples/finite.sun`, `interpreter/examples/wake-up.sun`, `interpreter/examples/groups.sun`
- Test: `interpreter/test/test_sun_parser.ml`, `interpreter/test/test_sun_color.ml`

**Interfaces:**
- Consumes: AST/checker from Task 3; colour conversion contract from Q2.
- Produces: `Sun_color.rgb_to_hsv : int*int*int -> int*int*int`; CLI `sun <file.sun>` (binary name per Q11); AST constructors `Loop of int option * block` (`None` = infinite) and `ColorCommand` accepting named colours. Task 5 rewires eval to the OCaml API without changing AST.

- [ ] **Step 1: Write failing tests**

```ocaml
let%test "rgb red to hsv" = Sun_color.rgb_to_hsv (255,0,0) = (0,100,100)
let%test "named colour parses" = parse "@color red = rgb 255 0 0\nstart:\n A hsv red" |> ok
let%test "loop inf parses" = parse "start:\n loop inf:\n  A on" |> ok
let%test "bare wait rejected" = parse "start:\n wait 5" |> is_error
```

- [ ] **Step 2: Run to verify failure**

Run: `cd interpreter && dune test`
Expected: FAIL (grammar lacks productions).

- [ ] **Step 3: Implement grammar + evaluator**

- Lexer: `@` → `AT` token (replace `HASH`); keywords `start`, `loop`, `inf`, `rgb`, `color`, `group`; duration tokens `INT ("ms"|"s"|"m")` normalized to milliseconds int.
- Parser: declarations list (`@device`, `@color`, `@group` in any order, before entry), `START COLON block` (plus `MAIN` alias only if Q6 = alias), statements: target on/off/brightness/hsv(named|numeric)/temp, `wait`, `log`, `loop`.
- `Sun_color.rgb_to_hsv` per Q2 pinned rounding.
- Eval: environment holds devices, colours (name→rgb), groups (name→device list); groups expand at command time; loops recurse; infinite loop until interrupted; all semantic failures already excluded by checker, native failures still checked (non-zero status → error exit naming device).
- `bin/main.ml`: read path from `Sys.argv.(1)`; missing arg → usage to stderr, exit 2. Errors from checker printed as `file:line:col: message`, exit 1.

- [ ] **Step 4: Run tests + debug smoke**

```bash
cd interpreter && dune build && dune test
LD_LIBRARY_PATH=../build dune exec bin/main.exe -- examples/finite.sun
```

Expected: tests PASS; smoke prints `[DEBUG] …` lines and exits 0 quickly (finite example uses debug driver + `wait 0s`/`500ms`).

- [ ] **Step 5: Commit**

```bash
git add interpreter/
git commit -m "feat(interpreter): Sun v1 grammar (@ directives, colours, groups, loops) and CLI"
```

### Task 5: OCaml API library extraction (`lib/ocaml`)

**Files:**
- Move: `interpreter/dune-project` → `dune-project` (repo root becomes the dune project root; this is what makes `lib/ocaml` buildable — do not create `lib/ocaml` before this move)
- Create: `lib/ocaml/apollo.mli`, `lib/ocaml/apollo.ml`, `lib/ocaml/dune`
- Delete: `interpreter/lib/ffi/ffi.ml`, `interpreter/lib/ffi/dune`
- Modify: `interpreter/lib/eval/eval.ml`, `interpreter/lib/eval/dune` (depend on `apollo` library; `ctypes`/`ctypes-foreign` move to `lib/ocaml/dune`, `unix` stays with eval)

**Interfaces:**
- Consumes: current `ffi.ml` bindings verbatim (same C symbols).
- Produces: public `Apollo` module with the exact signatures in Contracts. Task 4’s evaluator is rewired to it; no AST or CLI changes.

- [ ] **Step 1: Write failing test**

```ocaml
let%test "unknown connector is an error" =
  Apollo.create_connector "nope" |> Result.is_error
let%test "debug light init + on succeeds" =
  match Apollo.create_connector "debug" with
  | Ok c -> (match Apollo.init ~host:"x" ~port:9999 c with
             | Ok l -> Result.is_ok (Apollo.on l) | Error _ -> false)
  | Error _ -> false
```

- [ ] **Step 2: Run to verify failure**

Run: `cd interpreter && dune test`
Expected: FAIL (`Apollo` library missing).

- [ ] **Step 3: Implement**

Move `interpreter/dune-project` to the repo root first (same `(name interpreter)` package for now; rename in Task 12 metadata pass). Move ctypes/dlopen code into `lib/ocaml/apollo.ml`; wrap each foreign call returning `int` status into `(unit, string) result` with the C symbol/status in the message; `create_connector` maps NULL → `Error`. Rewire `eval.ml` to `Apollo.*`, deleting `ffi` lib and updating `sun_eval` dune deps.

- [ ] **Step 4: Run tests + finite smoke (debug)**

Run: `dune build && dune test` from the repo root, plus `make run`. Expected: PASS, `[DEBUG]` output unchanged.

- [ ] **Step 5: Commit**

```bash
git add lib/ocaml interpreter/
git commit -m "feat(ocaml): extract reusable Apollo OCaml API library"
```

### Task 6: C core formalization and drivers rename

**Files:**
- Move: `lib/connectors/kasa/` → `lib/drivers/kasa/`; `lib/connectors/debug/` → `lib/drivers/debug/`
- Modify: `CMakeLists.txt`, `lib/core/CMakeLists.txt`, `lib/drivers/kasa/CMakeLists.txt`, `lib/drivers/debug/CMakeLists.txt`
- Modify: `lib/core/src/light.c` (propagate `build_*` failures)
- Create: `lib/drivers/README.md` (driver contract checklist)
- Modify: all `#include` paths and cgo flags referencing `lib/connectors` (`server/main.go` updated fully in Task 7; interim path update here if needed to keep build green)

**Interfaces:**
- Consumes: Contracts C API (unchanged signatures).
- Produces: targets `apollo_core`, `apollo_kasa`, `apollo_debug`, aggregate `apollo` (same names, new dirs). Every later build depends on these target names staying stable.

- [ ] **Step 1: Write failing check**

```bash
grep -rn "lib/connectors" CMakeLists.txt lib/ Makefile server/main.go && echo STALE_PATHS
```

Expected: matches today.

- [ ] **Step 2: Run to verify**

Expected: STALE_PATHS printed.

- [ ] **Step 3: Implement**

`git mv` connectors to drivers; update CMake subdirs/includes; in `light.c`, check each `build_*` return `< 0` → return `APOLLO_ERR_SEND` (document in driver README); `lib/drivers/README.md` lists the 5-function contract, registration requirement, and “no core changes for new hardware” rule.

- [ ] **Step 4: Run verification**

```bash
rm -rf build && cmake -B build && cmake --build build && ls build/libapollo.so build/lib/drivers/*/*.so
```

Expected: PASS, aggregate + both driver libs present. (Go/interpreter smoke deferred to Task 7/after rewire.)

- [ ] **Step 5: Commit**

```bash
git add CMakeLists.txt lib/
git commit -m "refactor(c): formalize driver system under lib/drivers and propagate build errors"
```

### Task 7: Go server → `apps/server` with validation contract

**Files:**
- Move: `server/main.go` → `apps/server/main.go`; `server/go.mod` → `apps/server/go.mod`
- Create: `apps/server/handlers_test.go` (pure param-parsing tests)
- Modify: `Makefile` (`server` target paths/`LD_LIBRARY_PATH`), cgo flags in `main.go`
- Modify: `README.md` API section when endpoint behavior changes land

**Interfaces:**
- Consumes: C API + drivers from Task 6; HTTP contract table above.
- Produces: endpoints exactly as Contracts; helpers `parseBrightness(r) (int, *httpError)` style pure functions testable without cgo bulbs. Task 8’s TS client is written against this table.

- [ ] **Step 1: Write failing tests**

```go
func TestBrightnessValidation(t *testing.T) {
    if _, err := parseBrightness(req("v=101")); err == nil { t.Fatal("expected error") }
    if _, err := parseBrightness(req("")); err == nil { t.Fatal("expected error") } // today: silently 0
}
```

- [ ] **Step 2: Run to verify failure**

Run: `cd apps/server && go test ./...` (after move) — or against `server/` pre-move to capture the failing baseline; record which.
Expected: FAIL (helpers don’t exist).

- [ ] **Step 3: Implement**

- Update cgo `-I`/`-L` for new depth (`../../lib/...`, `../../build/...`).
- Extract param parsing/validation into pure helpers; handlers return `400 {"error":"…"}` on invalid input, `404` unknown device (unchanged), `502` on non-zero `apollo_status_t`.
- Keep default device `lighta` and hardcoded Kasa init for now; Q10 config evolution stays open. If a debug override is added for tests, gate it behind an explicit env var and document it — do not change defaults.

- [ ] **Step 4: Run verification**

```bash
cd apps/server && gofmt -l . && go vet ./... && go test ./...
make server & curl -s "http://localhost:8080/api/on" ; curl -s "http://localhost:8080/api/brightness?v=101"  # expect 200 status / 400 error (with real bulb or documented debug override)
```

Expected: tests PASS; curl shows new validation behavior. Kill server after.

- [ ] **Step 5: Commit**

```bash
git add apps/server Makefile README.md
git commit -m "refactor(server): move Go API to apps/server and enforce HTTP validation contract"
```

### Task 8: Directory migration of interpreter and OCaml libs; `make` integration

**Files:**
- Move: `interpreter/` → `apps/interpreter/` (OCaml API already in `lib/ocaml` and dune project already at repo root from Task 5; Sun frontend libs move with the app (`lib/{lexer,parser,eval,color,check}` inside the app initially))
- Modify: root `Makefile` (`build`, `run`, new `test` target), `CMakeLists.txt` if paths referenced interpreter (they don’t today), `README.md`
- Create: `apps/interpreter/examples/` (moved from Task 4 examples)

**Interfaces:**
- Consumes: Tasks 3–7 outputs.
- Produces: root commands: `make build` (CMake + dune in `apps/interpreter`), `make run` (finite debug example by default — never the infinite Kasa sample), `make test` (see Verification).

- [ ] **Step 1: Write failing check**

```bash
test -d apps/interpreter && make -n build | grep -q "apps/interpreter" && echo OK || echo STALE
```

Expected: STALE today.

- [ ] **Step 2: Run to verify**

Expected: STALE.

- [ ] **Step 3: Implement the move**

`git mv interpreter apps/interpreter`; dune project root is already the repo root (Task 5), so only `LD_LIBRARY_PATH` relative depths in `Makefile` need fixing; `make run` points at `apps/interpreter/examples/finite.sun`; add `make test` aggregating C build + `dune test` + `go test` (+ npm tests after Task 9).

- [ ] **Step 4: Run verification**

```bash
make build && make test && make run
```

Expected: PASS; `make run` prints `[DEBUG]` lines and exits quickly.

- [ ] **Step 5: Commit**

```bash
git add Makefile apps/interpreter README.md
git commit -m "refactor(apps): move interpreter to apps/interpreter and unify make targets"
```

### Task 9: TypeScript API library and React+Vite dashboard

**Files:**
- Create: `lib/typescript/package.json`, `lib/typescript/tsconfig.json`, `lib/typescript/src/index.ts`, `lib/typescript/src/client.ts`, `lib/typescript/src/types.ts`
- Create: `apps/dashboard/package.json`, `apps/dashboard/vite.config.ts`, `apps/dashboard/tsconfig.json`, `apps/dashboard/index.html`, `apps/dashboard/src/main.tsx`, `apps/dashboard/src/App.tsx`, `apps/dashboard/src/vite-env.d.ts`
- Delete: `web/` (entire Next.js app) — only after dashboard builds
- Create: root `package.json` (npm workspaces: `apps/dashboard`, `lib/typescript`) — or `file:` dependency if Q12 chooses it; record choice in `AGENTS.md`
- Test: `lib/typescript/src/client.test.ts` (mock `fetch`)

**Interfaces:**
- Consumes: HTTP contract from Task 7; `createApolloClient` shape from Contracts.
- Produces: published-in-repo package `@apollo/typescript` (name per Q12) consumed by dashboard via workspace/`file:`.

- [ ] **Step 1: Write failing client test**

```ts
test("setBrightness builds the documented URL", async () => {
  const calls: string[] = [];
  const fetchMock = async (url: string) => { calls.push(url); return { ok: true, json: async () => ({}) } as Response };
  const client = createApolloClient({ baseUrl: "http://x/api", fetch: fetchMock as any });
  await client.setBrightness(undefined, 101); // decide: client-side range check throws synchronously
  expect(calls[0]).toContain("/api/brightness");
});
```

Decide in this task whether range validation lives in the TS client (recommended: yes, before fetch) and pin it in tests.

- [ ] **Step 2: Run to verify failure**

Run: `npm test -w @apollo/typescript` (or `cd lib/typescript && npm test`)
Expected: FAIL (package missing).

- [ ] **Step 3: Implement library, then dashboard**

- Library: `fetch`-based client per Contracts; `ApolloError` on non-2xx with server `error` text; injectable `fetch` for tests (default `globalThis.fetch`).
- Dashboard: scaffold minimal Vite React+TS by hand per Context7 Vite shape (`@vitejs/plugin-react`, scripts `dev`/`build`/`preview`); single page with on/off toggle, brightness control, colour (HSV) control, temperature control, all via the library; API base from `import.meta.env.VITE_APOLLO_API_URL` with `http://localhost:8080/api` fallback (Q13). Type the env var in `vite-env.d.ts`.
- Delete `web/` and its lockfile remnants; update root `.gitignore` for `node_modules/`, `dist/`.

- [ ] **Step 4: Run verification**

```bash
npm install && npm test -w @apollo/typescript  # adjust -w to chosen layout
npm run build -w @apollo/dashboard            # or cd apps/dashboard && npm run build
```

Expected: PASS. Manual: run `make server` (debug override if Task 7 added one) + `npm run dev` in dashboard; toggle/brightness visibly hit the server log.

- [ ] **Step 5: Commit**

```bash
git add package.json package-lock.json lib/typescript apps/dashboard .gitignore
git rm -r web  # if not already removed
git commit -m "feat(web): replace Next.js dashboard with React+Vite app on the TypeScript API"
```

### Task 10: `sun-lsp` MVP (diagnostics)

**Files:**
- Create: `apps/lsp/bin/main.ml` (stdio JSON-RPC loop), `apps/lsp/lib/protocol.ml`, `apps/lsp/lib/server.ml`, `apps/lsp/bin/dune`, `apps/lsp/lib/dune` (same repo-root dune project from Task 5; depends on the Sun frontend libraries by name)
- Test: `apps/lsp/test/test_lsp.ml` (protocol transcript test)

**Interfaces:**
- Consumes: `Sun_lexer.tokenize` (ranged), parser, `Sun_check.check_program` from Task 3.
- Produces: binary `sun-lsp`; diagnostics conversion `Sun_check.diagnostic -> LSP Diagnostic` (0-based lines/cols, `source="sun"`). Task 11 builds on its document-store type.

- [ ] **Step 1: Write failing transcript test**

Feed framed messages (`initialize`, `textDocument/didOpen` with an unknown-colour program, `shutdown`) on stdin; assert a `publishDiagnostics` notification containing “unknown colour” (wording per checker) is emitted on stdout.

- [ ] **Step 2: Run to verify failure**

Run: `cd apps/lsp && dune test`
Expected: FAIL (binary/server missing).

- [ ] **Step 3: Implement MVP**

Decision gate first: hand-rolled Content-Length JSON-RPC with a JSON library (add `yojson` to opam deps) vs. ocaml-lsp `lsp`/`jsonrpc` packages. Default plan: hand-rolled over `yojson` for the 6-method MVP; revisit if framing/typing pain appears. Document store keyed by URI; full-text `didChange` replaces content and republishes diagnostics; parse errors become a diagnostic at the parser’s range (fallback: line 1 col 0 if range unavailable, tracked as debt).

- [ ] **Step 4: Run verification**

```bash
cd apps/lsp && dune build && dune test
printf 'Content-Length: 52\r\n\r\n{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}' | ./_build/default/bin/main.exe  # manual smoke; expect a result message
```

Expected: PASS + response frame.

- [ ] **Step 5: Commit**

```bash
git add apps/lsp
git commit -m "feat(lsp): add sun-lsp with diagnostics MVP"
```

### Task 11: LSP features (hover/completion/definition/symbols) and editor clients

**Files:**
- Modify: `apps/lsp/lib/server.ml`
- Create: `editors/vscode/src/extension.ts`, `editors/vscode/tsconfig.json` (client; grammar from Task 2 stays)
- Create: `editors/nvim/lsp.lua` (built-in client snippet: `vim.lsp.start({ name="sun-lsp", cmd={"sun-lsp"} })` on `sun` filetype)
- Test: extend `apps/lsp/test/test_lsp.ml`

**Interfaces:**
- Consumes: ranged AST + checker from Task 3; document store from Task 10.
- Produces: hover text formats (device: `name — host:port via driver`; colour: `name — rgb(r,g,b) ≈ hsv(h,s,v)`), completion items (directives, keywords, declared names by context), definition targets (declaration ranges from AST).

- [ ] **Step 1: Write failing tests**

```ocaml
let%test "hover on colour use shows rgb" = hover_at prog colour_use_pos |> contains "rgb(255,0,0)"
let%test "definition jumps to @color" = definition_at prog colour_use_pos = decl_range
let%test "completion after '@'" = completions_at prog at_pos |> contains "@device"
```

- [ ] **Step 2: Run to verify failure**

Run: `cd apps/lsp && dune test`
Expected: FAIL (methods unimplemented → JSON-RPC method-not-found/null results).

- [ ] **Step 3: Implement**

Server: cursor-position → AST node lookup using ranges; hover/completion/definition/documentSymbol handlers. VS Code: thin client extension using `vscode-languageclient` spawning `sun-lsp` (setting `sun.lsp.path`, default `"sun-lsp"`); activation on `onLanguage:sun`. Nvim: `lsp.lua` snippet + README note in `editors/nvim/README.md`.

- [ ] **Step 4: Run verification**

```bash
cd apps/lsp && dune test
# manual: open editors/test-corpus/example.sun in Nvim with snippet loaded; expect diagnostics + hover; same in VS Code if extension installed via F5
```

Expected: PASS; manual editor checks recorded in commit body.

- [ ] **Step 5: Commit**

```bash
git add apps/lsp editors/
git commit -m "feat(lsp): hover, completion, definition, symbols and editor clients"
```

### Task 12: Release readiness — docs, metadata, CI-ready targets, versioning

**Files:**
- Modify: `README.md` (final architecture, prerequisites incl. OCaml toolchain, per-app run instructions, API table with new error codes)
- Modify: `AGENTS.md` (final directory map, `make test`, testing rules, resolved Q-decisions)
- Modify: `CHANGELOG.md` (`Unreleased` → version section at tag time)
- Create: `.github/workflows/ci.yml` **only if** owner wants CI (not currently present; mark optional — do not invent infrastructure silently)
- Modify: root `dune-project` metadata final pass (already Task 1), `apps/server/go.mod` module path if Q12 resolves a rename, `lib/typescript/package.json` (`name`, `version`, `license: MIT`, `description`)
- Create (if Q11 selects check mode for v1): nothing — `--check`, named scenes, and fades are post-v1 (below)

**Interfaces:**
- Consumes: all prior tasks.
- Produces: release checklist in `CHANGELOG.md`/PR description: tag, GitHub source archive + built artifacts (`libapollo*.so`, `sun` binary, `sun-lsp` binary, dashboard `dist/`), VS Code `.vsix` only if packaging is chosen.

- [ ] **Step 1: Write failing release check**

```bash
grep -rn "username/reponame\|Author Name\|TODO\|FIXME" --include="*.md" --include="*.opam" --include="dune-project" --include="package.json" --include="go.mod" . | grep -v docs/superpowers || echo CLEAN
ls AGENTS.md LICENSE.md CHANGELOG.md docs/sun-language.md
```

Expected: today FAIL (placeholders/absent files); after Tasks 1–11 should pass.

- [ ] **Step 2: Run to verify (baseline capture)**

Run it now and paste output into the PR/task notes as the “before”.

- [ ] **Step 3: Implement**

Final README/AGENTS/CHANGELOG pass; bump versions consistently (`web` was `0.1.0`; library packages start at `0.1.0`); decide CI per above; run the full Verification section; prepare (but do not tag until owner approval) the release-artifact list.

- [ ] **Step 4: Run verification**

Run the full staged list in the Verification section below. Expected: all green with OCaml toolchain present; any toolchain-missing item explicitly reported, per Risks.

- [ ] **Step 5: Commit**

```bash
git add README.md AGENTS.md CHANGELOG.md .github lib/typescript/package.json apps/server/go.mod
git commit -m "chore(release): finalize docs, metadata, and release checklist for Apollo overhaul"
```

### Post-v1 (separate future plan, not in this overhaul)

Named `@scene` blocks + `run`, evaluator-stepped fades (`<target> fade hsv <colour> over <dur>`), `sun --check`, composite durations (`1m30s`), parallel blocks, scheduling/REPL. Each needs its own spec amendment to `docs/sun-language.md` before implementation.

---

## Verification Plan (staged; existing commands first, additions marked)

**Baseline captured while writing this plan:** C build PASS; Go build/vet PASS; `make build` FAILS at `dune: command not found` (environment lacks OCaml/opam — install toolchain per README prerequisites, then re-run; do not treat C-only pass as full baseline).

| Stage | Existing command | Expected | Added by this plan |
|---|---|---|---|
| Native | `cmake -B build && cmake --build build` (via `make build`) | `libapollo.so` + core/kasa/debug libs | — |
| OCaml | `cd apps/interpreter && dune build && dune test` | PASS incl. new parser/checker/color tests | checker/parser/color tests (Tasks 3–4) |
| Sun smoke (no hardware) | `make run` → finite debug example | `[DEBUG] …` lines, exit 0, near-zero waits | finite/group examples (Tasks 4, 8) |
| Go | `cd apps/server && gofmt -l . && go vet ./... && go test ./...` | PASS | param-validation tests (Task 7) |
| HTTP smoke | `make server` + `curl` on/off/brightness/hsv/temp | 200s; 400 on bad params; 404 unknown device | debug-driver override if Task 7 adds it |
| TypeScript | `npm test` + typecheck in `lib/typescript` | PASS with mock fetch | client tests (Task 9) |
| Dashboard | `npm run build` in `apps/dashboard`; manual dev-server check | builds; controls hit server | — |
| Editors | Nvim headless filetype check; JSON-validate VS Code grammar | `sun` filetype; valid JSON | corpus exercise (Task 2) |
| LSP | `cd apps/lsp && dune test` transcript tests | diagnostics/hover/completion/definition assertions | protocol tests (Tasks 10–11) |
| Release | placeholder grep + doc/link sanity (Task 12 Step 1) | CLEAN | release checklist |

Manual-only checks (recorded in commit/PR bodies): VS Code highlighting + LSP hover, Nvim LSP snippet, any physical-bulb confirmation.

## Adjacent issues noted, intentionally out of scope

- Go HTTP handlers accept any method and ignore native statuses today (addressed only as the Task 7 contract).
- Kasa transport/crypto internals and newer-device (port 20002/auth) support.
- REST-vs-GET semantics redesign of the HTTP API.
- Sun scheduling/daemon/REPL (rejected directions, preserved in brief history).
- Publishing packages to npm/Opam/VS Code Marketplace (release plan includes artifacts checklists only).
