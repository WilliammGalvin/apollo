# Device Registry and CLI Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Devices are registered once in `devices.sun` and referenced by name in scenes; the `apollo` CLI gains `devices` management and discovery; bundled drivers ship as installable plugin packages with a simulated power-only proof driver.

**Architecture:** A declarative registry grammar (lexer-reused, line-oriented like manifests) parses `~/.config/apollo/devices.sun` into `Sun_check.device_info` entries. Scene `@device` gains registered-reference and inline forms; resolution (scene → registry → manifest defaults) happens in a shared OCaml context builder used by CLI and LSP. Eval consumes resolved `device_info`, never raw parse trees.

**Tech Stack:** OCaml (Menhir/Sedlex), C core from the SDK plan, CMake install rules

**Spec:** `docs/superpowers/specs/2026-12-20-apollo-driver-platform-design.md` (§3 installed layout, §7, §8, §11 Q9/Q10/Q11, §12 phases 4/5/7)

**Depends on:** `2026-12-20-driver-sdk-and-loader.md` (canonical C/OCaml interfaces defined there)

## Global Constraints

- Registered-reference scenes contain no host/port/driver text; inline form remains for tests/one-offs.
- Resolution order is exactly: scene declaration → registry entry → driver manifest defaults → driver `create`.
- `@timing` settle lives on the device definition (registry or inline); no scene-level timing overrides in v1.
- `devices add` writes atomically (temp file + rename) and rejects duplicate names.
- Nothing auto-registers discovered devices; user confirms with `devices add`.
- Spec amendments Q9/Q10/Q11 land in this plan's Task 7 before the grammar they describe is treated as final (Tasks 2–3 implement against this design doc, which the owner has approved).

## Review Focus

- An inline `@device` name colliding with a registry name must be a checker error, not silent shadowing — pinned by Task 3.
- A registered reference to a device whose driver is invalid/missing must error *before* any device is contacted, naming the plugin problem — pinned by Task 4.
- `devices add` against a malformed existing `devices.sun` must not corrupt it — pinned by Task 5's atomic-write test.
- Port override precedence (scene inline > registry > manifest default) — pinned by Task 6.
- `devices discover` with a NULL-`discover` driver must report "not supported", not crash — pinned by Task 5.

---

## Canonical interfaces (consumed/produced here)

```ocaml
(* Sun_devices — apps/interpreter/lib/devices/ *)
type entry = { name : string; driver : string; address : string option;
               device_id : string option; port : int option; settle_ms : int }
type registry = { entries : entry list; errors : (string * string) list }
val load : string -> registry                       (* missing file = empty *)
val save_atomic : string -> entry list -> (unit, string) result
val default_path : unit -> string
(* $XDG_CONFIG_HOME/apollo/devices.sun or ~/.config/apollo/devices.sun *)
val to_device_infos : registry -> Sun_check.device_info list

(* AST (Sun_parser.Ast) device declarations *)
type device_ref =
  | Registered of string
  | Inline of { driver : string; address : string option; port : int option }
type device = { name : string; name_range : range; ref_ : device_ref;
                driver_range : range option; settle_ms : int option; range : range }
(* settle_ms: inline form only; registered form takes settle from registry *)
```

```ocaml
(* Sun_plugins additions *)
val plugin_dirs : unit -> string list
(* [APOLLO_PLUGIN_PATH split ':'; XDG_DATA_HOME/apollo/plugins;
    ./plugins; <prefix>/share/apollo/plugins] — empties dropped,
    relative entries kept, order = precedence *)
val build_context : drivers:Sun_plugins.plugin list ->
                    devices:Sun_check.device_info list -> Sun_check.context
```

## File Structure

- Create: `apps/interpreter/lib/devices/{sun_devices.mli,sun_devices.ml,registry_parser.ml,dune}` (library `sun_devices`, deps `sun_parser sun_lexer sun_devices` types only + `unix`)
- Modify: `apps/interpreter/lib/parser/{lexer.mll,parser.mly,ast.ml}` (new device forms, `using/address/id/port/settle` keywords)
- Modify: `apps/interpreter/lib/check/sun_check.ml` (resolution + collision checks), `apps/interpreter/lib/eval/eval.ml` (consume `Sun_check.device_info`), `apps/interpreter/bin/main.ml` (devices/discover subcommands + context assembly), `apps/lsp/lib/server.ml` + `apps/lsp/lib/dune` (add `sun_plugins`, `sun_devices`)
- Modify: `lib/drivers/kasa/driver.sun`, `lib/drivers/debug/driver.sun` (endpoint/defaults final), root `CMakeLists.txt` + `lib/drivers/*/CMakeLists.txt` (install staging)
- Create: `lib/drivers/simulated_plug/{driver.sun,src/simulated_plug.cpp,CMakeLists.txt,README.md}`
- Test: `apps/interpreter/test/test_sun_devices.ml`, additions to `test_sun_parser.ml`, `test_sun_check.ml`, `test_apollo_cli.ml`, `apps/lsp/test/test_lsp.ml`
- Modify: `docs/sun-language.md`, `docs/drivers-and-c-interface.md`, `docs/architecture.md`, `editors/vscode/**`, `editors/nvim/**` (new directives)

### Task 1: Registry parser and atomic store

**Files:**
- Create: `apps/interpreter/lib/devices/{registry_parser.ml,sun_devices.ml,sun_devices.mli,dune}`
- Test: `apps/interpreter/test/test_sun_devices.ml` (+ dune stanza, libraries `sun_devices`)

**Interfaces:**
- Produces: `Sun_devices` canonical API above. Grammar (line-oriented over lexer tokens):
  `@device NAME using STRING [address STRING | id STRING] [port INT] [settle DURATION]`, `@timing NAME settle DURATION` (applies to a previously declared entry; unknown name = parse-collected error).

- [ ] **Step 1: Write the failing test**

```ocaml
let src = {|@device kitchen_bulb using "kasa" address "10.88.111.62"
@timing kitchen_bulb settle 800ms
|} in
check "registry parses with timing" (match Registry_parser.parse_string src with
  | Ok entries -> (List.hd entries).settle_ms = 800 | Error _ -> false)
```

- [ ] **Step 2: Run it**

Run: `cd apps/interpreter && dune test test_sun_devices.exe`
Expected: FAIL — module does not exist.

- [ ] **Step 3: Implement parser + store**

`save_atomic`: write to `path ^ ".tmp"`, `Unix.rename` over target, create parent directory if needed; refuse (Error) when existing file has parse errors — never overwrite a malformed file silently.

- [ ] **Step 4: Run it**

Run: Step 2 command.
Expected: PASS, including a corruption-guard test (malformed file + `save_atomic` → Error, file bytes unchanged).

- [ ] **Step 5: Commit**

```bash
git add apps/interpreter/lib/devices apps/interpreter/test/test_sun_devices.ml
git commit -m "device registry parser and atomic store"
```

### Task 2: Scene `@device` grammar forms

**Files:**
- Modify: `apps/interpreter/lib/parser/{lexer.mll,parser.mly,ast.ml}`
- Test: `apps/interpreter/test/test_sun_parser.ml`

**Interfaces:**
- Produces: AST `device_ref` above. Grammar:
  - `@device NAME` → `Registered NAME`
  - `@device NAME using STRING [address STRING | id STRING] [port INT] [settle DURATION]` → `Inline …`
  The array form `[host, port, "driver"]` is **deleted** (all existing examples/tests updated to the inline form in this task).

- [ ] **Step 1: Write the failing test**

```ocaml
check "registered device parses" (parse_ok "@device kitchen\nstart:\n  kitchen on\n");
check "inline device parses" (parse_ok "@device A using \"debug\"\nstart:\n  A on\n");
check "array form rejected" (parse_fails "@device A [\"127.0.0.1\", 9999, \"debug\"]\nstart:\n  A on\n")
```

- [ ] **Step 2: Run it**

Run: `cd apps/interpreter && dune test test_sun_parser.exe`
Expected: FAIL (array form still parses; new forms don't).

- [ ] **Step 3: Implement**

Add lexer keywords `using/address/id/port/settle` (case-insensitive like other keywords; identifiers stay case-sensitive per Q3). Update `parser.mly` device rule and `ast.ml` record; migrate every `.sun` fixture/example in-repo to inline form.

- [ ] **Step 4: Run it**

Run: `dune test` (interpreter).
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git commit -m "scene device declarations: registered and inline forms"
```

### Task 3: Checker resolution and collision rules

**Files:**
- Modify: `apps/interpreter/lib/check/sun_check.ml`
- Test: `apps/interpreter/test/test_sun_check.ml`

**Interfaces:**
- Consumes: `context.devices` (registry-derived `device_info` list) + program declarations.
- Produces: effective-device resolution — `Registered n`: must exist in context (**not** redeclared locally; a local `@device n` for a registered `n` is the reference itself, duplicates across declarations still error); `Inline`: driver must exist in context, port range-checked if present, address presence checked against endpoint kind (`none` ⇒ must be absent; `tcp-host` ⇒ `address` required unless `id` form — error names the requirement). Inline name colliding with a *different* context device name ⇒ duplicate-name error. Diagnostics carry the declaration's range.

- [ ] **Step 1: Write the failing test**

```ocaml
check "unknown registered device lists known ones"
  (has_error ~ctx (prog "@device nope\nstart:\n  nope on\n") ~substr:"nope");
check "inline/registry name collision is an error" (...)
check "debug inline without address ok" (no_errors ~ctx "...")
```

- [ ] **Step 2: Run it**

Run: `cd apps/interpreter && dune test test_sun_check.exe`
Expected: FAIL.

- [ ] **Step 3: Implement**

Build effective map: context devices keyed by name; walk program devices applying the rules above; statement target checks unchanged (they already use the target namespace).

- [ ] **Step 4: Run it**

Run: Step 2 command + LSP tests.
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git commit -m "checker resolves registered and inline devices"
```

### Task 4: Shared context assembly for CLI and LSP

**Files:**
- Modify: `apps/interpreter/lib/plugins/sun_plugins.ml` (`plugin_dirs`, `build_context`)
- Modify: `apps/interpreter/bin/main.ml`, `apps/lsp/lib/server.ml`, `apps/lsp/lib/dune`
- Test: `apps/lsp/test/test_lsp.ml`, `apps/interpreter/test/test_apollo_cli.ml`

**Interfaces:**
- Produces: one code path — `Sun_plugins.load_context () : Sun_check.context * (string * string) list` (context + collected discovery/registry errors). CLI prints errors to stderr and proceeds unless the scene references an affected driver/device (checker error then blocks run). LSP rescans per diagnostic computation and publishes only checker diagnostics.

- [ ] **Step 1: Write the failing test**

```ocaml
(* LSP test: temp plugins dir with fakeplug + one broken folder;
   program using fakeplug still checks clean; program using broken driver
   errors naming it *)
```

- [ ] **Step 2: Run it**

Run: `cd apps/lsp && dune test`
Expected: FAIL (server passes empty context today).

- [ ] **Step 3: Implement**

`plugin_dirs` per canonical comment; prefix-relative bundled dir resolved from `APOLLO_PREFIX` env override or exe-relative `../share/apollo/plugins` (fallback: empty). **Runtime re-validation (spec §9):** after loading each plugin through the C registry, compare `Apollo.driver_info` against the parsed manifest (name, endpoint kind, default port, threading, capability ranges+settle); any mismatch drops that driver from the context into the collected-errors list — `run` never trusts a prior `verify`. Wire both call sites.

- [ ] **Step 4: Run it**

Run: `dune test` both apps + `apollo run` on `examples/finite.sun`.
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git commit -m "shared discovery context for CLI and LSP"
```

### Task 5: `devices` CLI commands and discovery

**Files:**
- Modify: `apps/interpreter/bin/main.ml`
- Test: `apps/interpreter/test/test_apollo_cli.ml` (subprocess tests with temp `XDG_CONFIG_HOME`/`APOLLO_PLUGIN_PATH`)

**Interfaces:**
- Produces: `apollo devices add NAME --driver D (--host H|--id I) [--port N] [--settle DURATION]`, `devices list [--json]`, `devices show NAME`, `devices discover [--driver D]`. `add` validates driver exists among discovered plugins and endpoint kind matches (`--host` only for `tcp-host`, `--id` only for `id`), then atomic-saves. `discover` loads each plugin with non-NULL `discover` via the C registry and prints candidates as `name address port` (or JSON); NULL slot ⇒ line `driver: discovery not supported`.

- [ ] **Step 1: Write the failing test**

```ocaml
check "devices add then list round-trips" (...subprocess with temp env...);
check "add with unknown driver fails" (...);
check "discover on debug returns simulated-device" (...)
```

- [ ] **Step 2: Run it**

Run: `cd apps/interpreter && dune test test_apollo_cli.exe`
Expected: FAIL — no `devices` subcommand.

- [ ] **Step 3: Implement**

Duration flag parsing reuses lexer normalization to ms. JSON output: hand-rolled fixed-schema writer (same convention as probe).

- [ ] **Step 4: Run it**

Run: Step 2 command.
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git commit -m "apollo devices add/list/show/discover"
```

### Task 6: Eval consumes resolved devices

**Files:**
- Modify: `apps/interpreter/lib/eval/eval.ml`, `apps/interpreter/lib/eval/dune`
- Modify: `lib/ocaml/apollo.mli` (expose `open_device` settle arg — already in canonical API)
- Test: `apps/interpreter/test/test_interpreter.ml`, `test_apollo.ml`

**Interfaces:**
- Produces: `Sun_eval.eval_program : Sun_check.context -> Ast.program -> unit`. Init per program device: registered → context `device_info`; inline → synthesize info applying manifest default port (from context driver) and inline settle (default 0). Port precedence: inline/registry explicit > manifest default > error if still none for `tcp-host`. Commands dispatch via `Apollo.invoke` with standard capability IDs (typed wrappers retained).

- [ ] **Step 1: Write the failing test**

```ocaml
check "registered debug device turns on" (run_scene_with_context ~devices:[debug_info] prog)
check "port defaults from manifest (9999 for kasa)" (...)
```

- [ ] **Step 2: Run it**

Run: `cd apps/interpreter && dune test test_interpreter.exe test_apollo.exe`
Expected: FAIL (eval still reads raw AST host/port fields).

- [ ] **Step 3: Implement**

Delete host/port/connector fields from eval's device init path — it only sees `device_info`. Keep group expansion semantics (declaration order) unchanged.

- [ ] **Step 4: Run it**

Run: Step 2 + `dune exec bin/main.exe -- run examples/finite.sun` with `LD_LIBRARY_PATH=../../build`.
Expected: PASS; debug output shows `127.0.0.1:9999`-equivalent for inline debug (endpoint none ⇒ address empty).

- [ ] **Step 5: Commit**

```bash
git commit -m "eval runs on resolved device_info"
```

### Task 7: Bundled install staging, simulated plug, spec amendments, docs/editors

**Files:**
- Modify: root `CMakeLists.txt`, `lib/drivers/{kasa,debug}/CMakeLists.txt`, `lib/core/CMakeLists.txt` (install rules: headers, `libapollo.so`, probe helper to `libexec/apollo/`, bundled plugin dirs to `share/apollo/plugins/`)
- Create: `lib/drivers/simulated_plug/{driver.sun,src/simulated_plug.cpp,CMakeLists.txt,README.md}` (power-only descriptor, endpoint `none`, `send_command` appends to `$SIMPLUG_LOG` if set else discards; README states it is simulated, no vendor protocol)
- Modify: `docs/sun-language.md` (Q9/Q10/Q11 amendments + new grammar sections), `docs/drivers-and-c-interface.md`, `docs/architecture.md`, `editors/**`
- Test: `apps/interpreter/test/test_apollo_cli.ml` (install-prefix smoke in temp dir)

**Interfaces:**
- Produces: `cmake --install build --prefix <tmp>` yields the §3 installed layout; `apollo` from that prefix lists bundled `kasa`/`debug` with no env vars set.

- [ ] **Step 1: Write the failing test**

```bash
cmake --install build --prefix /tmp/opencode/apollo-prefix
/tmp/opencode/apollo-prefix/bin/apollo plugins list | grep -E '^kasa|^debug'
```

- [ ] **Step 2: Run it**

Run: the commands above.
Expected: FAIL — no install rules / binary not in prefix.

- [ ] **Step 3: Implement**

Install rules per spec §3; simulated_plug CMake mirrors debug's. Spec amendments: rewrite Q9 (discovered-and-verified), Q10 (registry is external config; general imports still post-v1), Q11 (`apollo run`), device grammar + manifest/registry grammar sections, validation ranges note (driver-declared). Editors: add `@timing`, `using/address/id/port/settle` highlighting.

- [ ] **Step 4: Run it**

Run: Step 1 commands + `npm run build -w @apollo/docs` + `make test`.
Expected: PASS (docs build green; note Q12/Q13/Q15 already superseded in the simplification plan).

- [ ] **Step 5: Commit**

```bash
git commit -m "install layout, simulated plug proof, spec amendments Q9/Q10/Q11"
```
