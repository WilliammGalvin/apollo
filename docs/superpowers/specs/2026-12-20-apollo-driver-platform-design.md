# Apollo Driver Platform Design

**Date:** 2026-12-20
**Status:** Proposal — awaiting owner approval. No implementation follows from
this document until it is approved and the Sun spec amendments in §10 land.
**Scope:** Simplification of the repository, a formal external driver/plugin
system, a single `apollo` CLI, registered devices, and in-scene concurrency
with a timing-aware scheduler.

## 1. Intent and identity decision

Apollo becomes a **driver platform for Sun-controlled devices**. Lights are
the flagship and best-supported device class, but no longer the boundary of
the system: a device class is a set of capabilities a driver declares, and
anything declaring them (a bulb, a plug, eventually a blind) is first-class.

The success signal is *not* breadth of device types. It is: a third party
publishes a driver repository; a user clones it into a plugins directory,
builds it, runs `apollo plugins verify`, registers a device, and runs a
scene — without recompiling Apollo.

### Goals

- External drivers as git-cloneable plugin folders containing a `.sun`
  manifest and a native shared library the author builds themselves.
- One public CLI, `apollo`. `sun` survives only as the script file extension.
- A versioned, documented plugin ABI (SDK headers) that a driver author can
  plan against without reading Apollo's source.
- Pre-runtime verification: `apollo plugins verify` proves every discovered
  plugin is valid (statically and by live probe) before any scene runs.
- Device connections configured once in a registry, owned by driver
  manifests' defaults — scenes name logical devices, not IPs/ports/drivers.
- First concurrency scope: `parallel:` blocks inside one `.sun` script,
  arbitrated by a scheduler with per-device timing configuration.
- A smaller repository: C API + interpreter only, plus retained
  developer-facing pieces (LSP, docs site, editors).

### Non-goals (this design)

- Sensors and device-state reads; events/triggers; automations.
- Cross-process scheduling (dashboard vs CLI racing) — the HTTP stack is
  being removed, so first scope is intra-scene only.
- Generic multi-file Sun imports/module system (the device registry is the
  first external file; general imports are a later step).
- Plugin signing, sandboxing, or auto-building third-party plugins.
- Cloud credentials/secrets handling beyond an opaque endpoint string.
- Platforms beyond Linux `.so` plugins in v1 of the ABI.
- A generic stringly-typed `invoke` in Sun syntax (see §7.3).

## 2. Current state (audit summary)

- **C core** (`lib/core`): `apollo_light_t` (host[64] + port + connector),
  a mandatory 5-slot connector vtable, and a 32-entry static registry.
  `APOLLO_ERR_CONNECT`/`ERR_TIMEOUT` are never returned; no ownership or
  `free` exists anywhere; no range validation in core; both drivers ignore
  `snprintf` truncation and always return 0; Kasa transport has unchecked
  `inet_pton`, partial-send, and VLA issues. No C tests, no install rules,
  no umbrella header, no version macro.
- **Drivers** self-register via `__attribute__((constructor))`, which only
  fires because the aggregate `apollo` `.so` links them with
  `--no-as-needed`.
- **Sun checker** hard-codes `known_drivers = ["kasa"; "debug"]`
  (`sun_check.ml:14`); `check_program` takes no context and is shared by
  CLI and LSP. Device declarations are inline literals
  `@device A ["10.88.111.62", 9999, "kasa"]`.
- **Eval** is sequential, single-threaded, with a shared `Hashtbl` and
  synchronous ctypes calls through `lib/ocaml` (`Apollo` module).
- **HTTP stack** to be removed: `apps/server` (Go), `apps/dashboard`
  (React+Vite; the old Next.js app is already gone),
  `lib/typescript` (browser client for the Go server).

## 3. Repository target shape

```
apollo/
├── CMakeLists.txt, Makefile, dune-project
├── package.json              workspaces: ONLY apps/docs (@apollo/docs)
├── lib/
│   ├── core/                 the C API (extended)
│   │   ├── include/apollo/{apollo.h, driver.h, driver_util.h,
│   │   │                     registry.h, scheduler.h}
│   │   └── src/{light.c→device.c, registry.c, loader.c, scheduler.c}
│   ├── drivers/              first-party plugin packages
│   │   ├── kasa/  {driver.sun, src/, CMakeLists.txt}
│   │   └── debug/ {driver.sun, src/, CMakeLists.txt}
│   └── ocaml/                Apollo ctypes binding (interpreter-internal)
├── tools/plugin_probe.c      builds the internal apollo-plugin-probe helper
├── apps/
│   ├── interpreter/          binary renamed sun → apollo
│   │   ├── bin/main.ml         subcommands: run, plugins, devices
│   │   ├── lib/{lexer,parser,check,eval,color}/
│   │   ├── lib/{plugins,devices}/  manifest/registry grammar (new)
│   │   ├── examples/, test/
│   ├── lsp/                  sun-lsp (kept)
│   └── docs/                 Docusaurus site (kept)
├── editors/{vscode,nvim}/    (kept)
└── docs/                     pages + sun-language.md + superpowers/
```

**Removed:** `apps/server`, `apps/dashboard`, `lib/typescript`,
`vercel.json`; Go/Node-dashboard wiring in `Makefile` and
`.github/workflows/ci.yml` (Node remains only for the docs site).

`apps/interpreter/` keeps its directory name (the LSP depends on its
libraries); only the produced binary changes.

**Installed layout** (new CMake install rules are part of the work):

```
<prefix>/bin/apollo                     the only public CLI
<prefix>/libexec/apollo/apollo-plugin-probe   internal helper
<prefix>/lib/libapollo.so
<prefix>/include/apollo/driver.h        SDK headers
<prefix>/share/apollo/plugins/{kasa,debug}/   driver.sun + .so
```

The OCaml binding currently finds `libapollo.so` via `LD_LIBRARY_PATH`;
installed binaries get `$ORIGIN`-relative rpath, and `apollo` locates the
probe helper relative to its own executable (`/proc/self/exe` on Linux,
`APOLLO_PLUGIN_PROBE` env override for development).

## 4. Plugin packages

One folder per driver in a plugins directory. Bundled first-party drivers
ship as ordinary plugins in the install plugins directory.

```
plugins/<name>/
├── driver.sun            manifest (§5)
├── libapollo_<name>.so   built by the author (their Makefile/CMake)
├── src/…                 author's source (any layout)
└── README.md             optional
```

Discovery order, highest precedence first; duplicate driver names resolve
to the highest-precedence folder and `verify` reports the shadowed copy:

1. `$APOLLO_PLUGIN_PATH` (colon-separated list)
2. `$XDG_DATA_HOME/apollo/plugins` (fallback `~/.local/share/apollo/plugins`)
3. `./plugins/`
4. `<prefix>/share/apollo/plugins` (bundled)

Scanning is filename-sorted within a directory for determinism. A folder
without a parseable `driver.sun` is reported by `plugins list` as invalid,
never silently ignored.

**Failure isolation (builder-check call):** discovery returns a *partial*
context plus collected errors — it never fails wholesale. Invalid folders
are excluded and reported; the highest-precedence folder wins a duplicate
name even if invalid (no silent fallback to a shadowed copy). A scene or
LSP diagnostic pass proceeds with every valid driver; referencing an
invalid driver is a specific error naming that plugin's problem, while an
unrelated broken folder only produces a warning on stderr (CLI) and does
not fail the diagnostic pass (LSP).

## 5. Manifest grammar (`driver.sun`)

Declarative only — no `start:` block. This is a **new grammar mode** sharing
the Sun lexer, with its own AST and checker (the scene parser cannot be
reused unchanged):

```sun
@driver kasa
@plugin "libapollo_kasa.so"
@abi 1
@endpoint tcp-host
@default-port 9999
@threading per-device
@capability power
@capability brightness 0 100 settle 100ms
@capability hsv 0 360 0 100 0 100 settle 100ms
@capability color_temp 1800 10000 settle 100ms
```

Rules: `@driver` name must equal the folder name and match
`[a-z][a-z0-9_-]*`; `@plugin` names a file inside the folder (no path
traversal); capability IDs are from the standard registry (§6.3) for v1;
ranges must be within core-wide limits; durations reuse Sun duration
literals. Unknown directives are errors, not ignored.

## 6. Plugin ABI (`apollo/driver.h`)

### 6.1 Descriptor and entry point

Each plugin exports exactly one unmangled symbol:

```c
const apollo_plugin_descriptor_t *apollo_driver_entry(void);
```

```c
typedef struct apollo_capability {
  const char *id;                    /* standard capability ID */
  int arg_count;
  struct { int min, max; } args[3];  /* validated by core AND checker */
  int settle_ms;                     /* min gap AFTER a job of this
                                        capability completes, before the
                                        next job to that device starts */
  int (*build)(void *ctx, const apollo_value_t *args, int argc,
               char *buf, int max_len);   /* <0 on failure */
} apollo_capability_t;

/* Discovery sink: the driver reports one candidate per call; discover
 * returns >= 0 (candidates reported) or < 0 on failure. */
typedef void (*apollo_discovery_sink)(void *user, const char *name,
                                      const char *address, int port);

typedef struct apollo_plugin_descriptor {
  uint32_t abi_version;              /* APOLLO_PLUGIN_ABI_VERSION = 1 */
  uint32_t struct_size;              /* sizeof this struct */
  const char *name;
  const char *endpoint_kind;         /* "tcp-host", "id", "none", … */
  int default_port;                  /* 0 = driver has none */
  int threading;                     /* serial | per-device | parallel */
  const apollo_capability_t *capabilities;
  size_t capability_count;
  apollo_connector_t *(*create)(const char *address, int port);
  int (*discover)(apollo_discovery_sink sink, void *user);  /* may be NULL */
} apollo_plugin_descriptor_t;
```

`create` must not touch the network; it binds an endpoint to a fresh
connector. The header is `extern "C"` guarded — most drivers will be C++,
exporting the entry symbol unmangled from their own build.

### 6.2 Connector lifecycle (fixes today's leak)

```c
typedef struct apollo_connector {
  void *ctx;
  void (*destroy)(void *ctx);
  int (*send_command)(void *ctx, const char *cmd, char *response, int max_len);
} apollo_connector_t;
```

Every connector handed out by `create` is owned by the device handle and
released through `destroy` on close. Runtime-loaded plugins are **never
`dlclose`d** in-process (function pointers would dangle); only the probe
subprocess exits.

### 6.3 Standard capability registry (v1)

| ID | Args | Sun verb(s) |
|---|---|---|
| `power` | on/off (0/1) | `on`, `off` |
| `brightness` | 0–100 | `brightness` |
| `hsv` | hue 0–360, sat 0–100, val 0–100 | `hsv` |
| `color_temp` | 1800–10000 | `temp` |
| `position` | 0–100 | *(reserved; no Sun verb until a driver ships)* |

Custom capability IDs may exist in a descriptor (visible in
`plugins list`) but get no Sun syntax until standardized by spec
amendment — no stringly-typed invoke in the language.

### 6.4 SDK header tiers

- **`apollo/driver.h`** — the only ABI-frozen header: statuses,
  capabilities, descriptor, connector.
- **`apollo/driver_util.h`** — optional, header-only, explicitly not
  ABI-frozen: bounded buffer writer returning `<0` on truncation,
  TCP connect-with-timeout / send-all / recv-exact / length-prefix
  helpers, JSON string escaping, `getaddrinfo`-based host handling.
  These exist because the current Kasa driver gets exactly these wrong.

### 6.5 Error taxonomy

Additive; existing numerics frozen (`OK=0, ERR_CONNECT=-1, ERR_SEND=-2,
ERR_TIMEOUT=-3`). New: `ERR_UNSUPPORTED=-4` (capability not declared),
`ERR_INVALID_PLUGIN=-5`, `ERR_ABI=-6`, `ERR_INVALID_ARG=-7`,
`ERR_CANCELLED=-8`. Drivers' `send_command` returns these negatives
directly (timeout/connect now actually distinguishable). The core
validates every invocation against the capability schema before calling
`build`, returning `ERR_INVALID_ARG` without touching the driver.

## 7. Device registry and connection overhaul

### 7.1 Principle

Connection facts are configuration, not scene code. The port is a driver
fact (`@default-port`); the address is a per-installation fact (registry);
the scene names logical devices only.

### 7.2 Registry file

`~/.config/apollo/devices.sun` (`$XDG_CONFIG_HOME` respected), same
declarative grammar family as manifests:

```sun
@device kitchen_bulb using "kasa" address "10.88.111.62"
@device desk_lamp  using "hue"  id      "bridge-1/living-room"
@device lab_plug   using "kasa" address "10.88.111.70" port 9999
@timing kitchen_bulb settle 800ms
```

`address` is the opaque endpoint string the driver interprets; `id` is
sugar for drivers whose `@endpoint` is `id`. `port` is an optional
override of the manifest default. CLI management (`devices add/list/show`)
rewrites this file atomically (temp file + rename) and rejects duplicates.

### 7.3 Scene declarations

```sun
@device kitchen_bulb                                  % registered reference
@device spare using "debug"                           % inline, no endpoint needed
@device local using "kasa" address "192.168.1.20"     % inline one-off
```

Registered-reference form requires the checker context (§8) to contain the
name; unknown names produce diagnostics listing registered devices. The
old `@device A [host, port, "driver"]` array syntax is retired (breaking
change, acceptable pre-1.0; recorded as a spec amendment).

### 7.4 Resolution order

Scene declaration → registry entry → driver manifest defaults
(`@default-port`, endpoint kind) → driver `create`. Timing likewise:
capability `settle` (manifest/descriptor) is a floor; a `@timing` settle
on the device raises it. Scene-level `@timing` overrides are **not** in
v1 — timing belongs with the device definition.

### 7.5 Discovery (optional ABI v1 slot, owner decision)

The descriptor's nullable `discover` slot (§6.1) is part of ABI v1 from
the start, so adding discovery later never breaks the freeze. A driver
reports candidates through the sink callback; `apollo devices discover`
loads the plugin (in the probe/helper path, never silently), prints
candidates, and the user confirms with `devices add`. The debug driver
returns one simulated candidate so the command works end-to-end in v1;
kasa's slot is NULL in v1 (real Kasa discovery is a later driver-side
addition). Nothing auto-registers network claims.

## 8. Checker and LSP context

`Sun_check.check_program` gains a context parameter; the hard-coded
`known_drivers` list is deleted:

```ocaml
type driver_info = { name; endpoint_kind; default_port; capabilities }
type device_info = { name; driver; address; port; settle_ms }
type context = { drivers : driver_info list; devices : device_info list }
val check_program : context -> Ast.program -> diagnostic list
```

The CLI builds the context from discovery + registry on every run. The
LSP rescans on each diagnostic calculation (cheap local filesystem reads;
mtime caching is a builder's choice). New checks: driver exists,
capability exists for the verb used (e.g. `temp` on a power-only plug is a
compile error), arguments within the *driver's* declared ranges, timing
values valid, registered device references resolvable. All checks remain
pre-runtime: a program that fails checking never reaches a device.

## 9. CLI, probe helper, and packaging

Single public binary `apollo` (the `sun` executable is retired):

```
apollo run <scene.sun>
apollo plugins list [--json]
apollo plugins verify [--json] [name]
apollo devices add|list|show …
apollo devices discover
```

`verify` is two-layered:

1. **Static** (in `apollo`, no native code executed): manifest parses,
   name/folder/plugin-path rules, capability ranges, duplicate scan.
2. **Dynamic probe** via the internal `apollo-plugin-probe` helper
   subprocess (one plugin per invocation, versioned JSON-lines protocol
   on stdout, parent-enforced timeout): `dlopen`, descriptor/ABI checks,
   descriptor-vs-manifest agreement (name, capabilities incl. ranges and
   settle, threading, endpoint kind, default port), `create` a connector
   with a dummy endpoint, call every declared `build` once with a
   mid-range sample, verify buffer bounds respected. `send_command` is
   never called — no hardware contact.

**Runtime enforcement (builder-check call):** `verify` is a preflight
diagnostic, not a cached proof — `apollo run` never trusts a previous
verify result. At runtime the loader re-validates the descriptor against
the manifest in-process before creating any device, and refuses a
mismatched plugin with the §10.3-style named error. The descriptor is the
executable truth for the core; the manifest is the checker/LSP truth;
disagreement means the plugin is invalid, full stop. (In-process loading
inherently trusts installed plugin code — §9's trust statement applies.)

**Trust statement (required in docs and `--help`):** verification proves
*validity*, not *safety*. A cloned `.so` is arbitrary code running with
the user's privileges, probe included. The subprocess isolates crashes,
not malice.

## 10. Scheduler and concurrency

### 10.1 Model

Every device command is a **job** submitted to a scheduler in the C core:
`(device, capability, args) → future result`. The scheduler invariant set:

- **Per-device serialization:** two jobs for one device never overlap;
  FIFO within a device.
- **Round-robin across devices:** a ready device whose queue is non-empty
  is served in rotation; no device or branch starves another.
- **Timing gates (builder-check call):** a capability's `settle` is the
  gap *after that capability's job completes*. A device's next job is not
  dispatchable until
  `last_completion + max(previous capability settle, device settle)`,
  measured on a monotonic clock (no prior job → no gate). E.g. after a
  `brightness` job with settle 800ms, the next job waits 800ms even if it
  is an `hsv` job whose own settle is 100ms; that 100ms then applies
  after the `hsv` job. If nothing is ready, the scheduler sleeps until
  the earliest gate opens (`condvar` timed wait).
- **Worker pool:** dispatch runs on a small pool (default
  `min(4, device_count)`, builder-tunable); a single long request cannot
  head-of-line-block the whole system.
- **Threading lanes:** `@threading serial` drivers get one global lane
  per driver name; `per-device` serializes per connector instance;
  `parallel` asserts the driver is safe under concurrent calls.
- **Cancellation:** queued (not yet started) jobs can be cancelled;
  running jobs always complete (a network send cannot be aborted).
  Cancelled jobs resolve as `ERR_CANCELLED`.

### 10.2 Placement and the OCaml seam (spike-gated)

Jobs are submitted from OCaml branch threads through a small async ctypes
surface (`submit` returns a handle; `await` blocks on it). Whether OCaml
threads + blocking foreign calls behave acceptably here (domain/GIL
contention) is **spike-gated before the `parallel:` grammar is committed
to the spec**: prototype with a fake timing driver first. If the spike
fails, fallback is branch execution owned by the C scheduler with the
evaluator handing it statement trees — more invasive, decided by evidence.

**Spike addendum (2026-12-20, scheduler plan Task 1):** C pthread half
GO (4 threads x 200ms submit/await = 200.3ms, 4 runs). OCaml leg
inconclusive-locally (no OCaml toolchain on the spike machine);
committed as CI test `test_spike_threads.exe`, locally unrun. Placement
proceeds as OCaml branch threads pending that CI result; see
`lib/core/test/spike_notes.md`.

### 10.3 `parallel:` semantics (first scope)

```sun
start:
  parallel:
    A on
    loop 3:
      B brightness 50
      wait 1s
  all off
```

- Each top-level statement in the block is a branch; a branch executes its
  statements sequentially, submitting jobs and awaiting each (except
  groups, below). `wait` pauses only its branch.
- Fork-join: the block completes when every branch completes; sequential
  execution resumes afterwards. Nested `parallel:` is permitted.
- A group target in a branch submits all member jobs, then awaits them
  all (groups are parallel across devices inside `parallel:`, sequential
  in declaration order outside it — preserving Q8 behaviour there).
- First error in a branch cancels that branch's queued jobs and the
  block's other queued jobs; running jobs finish; the error names the
  device and **aborts the whole program** (existing failure semantics —
  execution does not continue after the block). `loop inf` inside a
  branch is permitted but the block then never joins except via
  error/interrupt — documented, not special-cased.
- **Interrupt lifecycle (builder-check call):** SIGINT sets a scheduler
  cancellation flag (signal-safe store) and wakes branch sleeps; queued
  jobs are cancelled, running jobs are awaited (bounded by drivers' own
  send timeouts), then the process exits with status 130. Exact OCaml
  signal plumbing is part of the §10.2 spike.
- Checker: all branches see the same declarations; two branches targeting
  the same device is legal (the scheduler serializes them).

### 10.4 Testability

The scheduler clock is injectable for **C unit tests only** (fake clock,
recorded timestamps, never sleeps) — builder-check call. There is no
virtual-time mode for `apollo run` in v1: end-to-end tests use a fake
*timing driver* fixture plugin recording real monotonic timestamps with
small (millisecond-scale) settles, and Sun `wait` remains a real
per-branch sleep. No physical bulb in any automated check.

## 11. Spec amendments required (before implementation)

In `docs/sun-language.md`, per project rules:

- **Q9:** static `kasa`/`debug` → discovered-and-verified driver set from
  plugin manifests.
- **Q10:** literal declarations only → registered devices in
  `devices.sun` are external configuration (first external file; general
  imports remain post-v1).
- **Q11:** `sun <file.sun>` → `apollo run <file.sun>`; `sun` binary retired.
- **Non-goals:** `parallel:` blocks and the scheduler graduate from
  non-goals into the execution semantics section.
- **Q12/Q13/Q15:** npm workspaces / dashboard URL / HTTP contract marked
  superseded (dashboard, Go server, TypeScript client removed; npm
  remains solely for `@apollo/docs`).
- Device declaration grammar (§7.3), validation ranges now also
  driver-declared per capability, and the manifest/registry grammars
  documented as separate declarative formats sharing the lexer.

`docs/drivers-and-c-interface.md`, `architecture.md`, `apis.md`, editor
grammars, and the LSP README are rewritten to match (the Go/HTTP layers
disappear from all of them).

## 12. Phasing (each phase independently green, no hardware required)

0. **Spike:** fake plugin + loader + probe subprocess + OCaml async job
   submission, to validate §6/§10.2 assumptions early.
1. **Repository simplification:** remove Go server/dashboard/TypeScript;
   scrub Makefile/CI/package wiring. (Independent, shippable alone.)
2. **SDK + manifest grammar + checker context:** `driver.h`/`driver_util.h`,
   descriptor-based ABI for bundled drivers in-tree, manifest parser,
   dynamic checker. Kasa/debug still loaded internally.
3. **Loader + probe:** `dlopen` path, `apollo-plugin-probe`, `plugins
   list/verify`, fake external fixture driver end-to-end.
4. **Device registry + CLI:** `devices.sun`, `devices add/list/show`,
   registered-reference declarations, `apollo` binary replaces `sun`.
5. **Bundled migration:** kasa/debug become installable plugin packages.
   Non-light proof is a **simulated power-only fixture driver** (owner
   decision: no real vendor protocol in this design) — it declares only
   `power`, proves the checker rejects light verbs on it, and exercises
   registered-device flow with no hardware.
6. **Scheduler + `parallel:`:** core scheduler, fake-clock tests,
   grammar/eval semantics per §10.
7. **Docs/LSP/editors/install polish:** rewritten pages, highlighting for
   new directives, CMake install rules, changelog.

## 13. Acceptance highlights

- A fixture driver written outside the repo (in a temp plugins dir)
  passes `verify`, appears in `list`, and drives a scene — broken
  variants (bad ABI, manifest/descriptor mismatch, missing slot,
  truncation) each fail verify with a specific reason.
- A scene naming only registered devices runs with no host/port/driver
  text in it; inline `@device` form still works for debug/tests.
- `parallel:` with settle-gated devices produces per-device command
  timestamps honouring `max(capability, device)` settle, with no
  same-device overlap, under the fake clock.
- `make test` equivalent covers C, OCaml, and fixture plugins; no Go,
  no Node (except docs build), no physical bulb.

## 14. Risks and open builder choices

- **ABI freeze risk:** the capability-table descriptor is the one-way
  door. Mitigated by `struct_size` + version checks and the §12.0 spike.
- **OCaml threading risk:** §10.2 spike decides placement with evidence.
- **Scheduler liveness:** settle gates + round-robin must provably avoid
  starvation/deadlock; fake-clock tests are the enforcement mechanism.
- **Builder's choices (do not block planning):** exact manifest token
  spellings beyond §5/§7 examples, probe JSON-lines field names, worker
  pool size default, LSP context caching strategy, `devices discover`
  output format.
