# AGENTS.md

Rules for agents and contributors working on Apollo. The Sun language spec
lives in `docs/sun-language.md`; the driver-platform design lives in
`docs/superpowers/specs/2026-12-20-apollo-driver-platform-design.md`.

## Layered architecture

Layers are strict: **drivers → C interface → OCaml APIs → apps**.
Apps must not duplicate FFI, loader, or discovery logic.

| Layer | Location | Responsibility |
|---|---|---|
| C core | `lib/core` | Plugin ABI (`apollo/driver.h`: descriptor, capabilities, connector lifecycle, status codes), per-instance registry/loader (`dlopen`), device handles (`apollo_device_open/invoke/discover/close`), and the job scheduler (`apollo/scheduler.h`). The ABI is frozen at v1; signatures and status numerics are preserved. |
| Drivers | `lib/drivers/{kasa,debug,simulated_plug}` | Plugin packages: a `driver.sun` manifest plus a shared library exporting `apollo_driver_entry`. Bundled drivers install under `share/apollo/plugins/<name>/`. New hardware (bundled or third-party) = a new plugin folder; core and callers unchanged. See `lib/drivers/README.md`. |
| OCaml API | `lib/ocaml` (module `Apollo`) | Wraps `libapollo.so` via ctypes/dlopen; status→error translation; scheduler bindings. Apps never touch ctypes. |
| Apps | `apps/interpreter` (the `apollo` CLI: `run`, `plugins`, `devices`), `apps/lsp` (`sun-lsp`) | Consume the APIs above; share one OCaml Sun frontend (lexer, parser, AST with ranges, semantic checker — `Sun_check`) and one plugin/device context (`Sun_plugins`, incl. runtime descriptor-vs-manifest filtering). |
| Editors | `editors/{vscode,nvim}` | Highlighting/LSP client support mirroring `docs/sun-language.md`. |
| Probe | `tools/plugin_probe.c` | `apollo-plugin-probe`: the subprocess `apollo plugins verify` uses to validate a plugin without trusting it in-process. |

## Directory map

- `lib/core` — C core: `include/apollo/{driver,driver_util,registry,scheduler,apollo}.h`,
  `src/{registry,loader,device,scheduler}.c`, C tests under `test/`
  (fake-clock scheduler tests and fake-driver fixtures).
- `lib/drivers/kasa` — TP-Link Kasa driver (legacy port 9999 behaviour only).
- `lib/drivers/debug` — debug driver that prints commands instead of sending them;
  discovery returns one simulated candidate.
- `lib/drivers/simulated_plug` — power-only C++ proof driver (no hardware;
  appends timestamped commands to `$SIMPLUG_LOG` when set).
- `lib/ocaml` — reusable OCaml API (`Apollo` module) over `libapollo.so`.
- `apps/interpreter` — the `apollo` CLI (`run <file.sun>`, `plugins list|verify`,
  `devices add|list|show|discover`); Sun frontend libraries under `lib/`
  (lexer, parser, check, eval, color, plugins, devices); finite debug
  examples under `examples/`.
- `apps/lsp` — `sun-lsp` language server (stdio JSON-RPC).
- `editors/{vscode,nvim}` — Sun highlighting and LSP clients.
- `apps/docs` — Docusaurus documentation site (`@apollo/docs`); the site
  config, theme, and homepage live here, while the pages themselves live in
  `docs/` (see the documentation-site decision below).
- `docs/` — every documentation page in one tree (user-docs overhaul,
  2026-12-22): `intro.md`, `quickstart.md`, `drivers-and-devices.md`,
  `editors.md`, `sun-examples.md`, `groups-waits-loops.md`,
  `parallel-scenes.md`, `architecture.md`,
  `scheduler-and-concurrency.md`, `add-your-own-device.md`, and
  `sun-language.md`
  (canonical Sun spec: token table, grammar, ranges, semantics), served by
  a single docs instance under `/docs/`. `docs/superpowers/` holds
  contributor plans and specs and is excluded from the site build by the
  docs plugin's `include` list.
- `docs/superpowers/plans/` — overhaul plan and its open decisions; specs
  under `docs/superpowers/specs/` record the driver-platform design.
- `tools/` — `plugin_probe.c` (`apollo-plugin-probe` helper).

The Sun `#`/`main:` → `@`/`start:` syntax change and the directory moves
have landed (overhaul plan Tasks 1–11); there is no restructuring in
progress.
Post-v1 items (named scenes, fades, `apollo run --check`, composite
durations, scheduling, REPL) are listed in the plan and need a spec
amendment first.

## Build / run commands

Prerequisites (keep in sync with `README.md`): CMake 3.20+, a C compiler
toolchain, OCaml with `dune`, `menhir`, `sedlex`, `ctypes` and
`ctypes-foreign` (put the opam switch on `PATH`, e.g.
`eval $(opam env --switch=apollo)`), Node.js 20+ and npm.

```bash
make build    # CMake C libraries + plugins, then dune build (apollo CLI + sun-lsp)
make test     # build + ctest + `dune test`
make run      # run the finite debug-driver Sun example (never loop inf:)
make docs     # build the Docusaurus site (not part of make test)
make clean    # remove build/ and dune artifacts
```

To install: `dune build` first, then `cmake --install build --prefix <prefix>`
(installs `bin/apollo`, `bin/sun-lsp`, `libexec/apollo/apollo-plugin-probe`,
headers, and the bundled plugins under `share/apollo/plugins/`).

The dune project root is the repo root (`dune-project`); `npm install` at the
repo root installs the `@apollo/docs` workspace (the only npm workspace).

## Recorded decisions

- **Q12 (npm):** root npm **workspaces** cover `@apollo/docs` only. Run
  `npm install` at the repo root; build the site with
  `npm run build -w @apollo/docs` (or `make docs`).
- **Driver platform (2026-12-20):** drivers are discovered plugins
  (`driver.sun` manifests + `apollo_driver_entry` descriptors, ABI v1 in
  `lib/core/include/apollo/driver.h`); devices live in
  `~/.config/apollo/devices.sun` and are managed with `apollo devices …`;
  every command runs as a scheduler job; `parallel:` blocks are part of
  Sun. The design record is
  `docs/superpowers/specs/2026-12-20-apollo-driver-platform-design.md`.
- **Documentation site (Docusaurus plan, Tasks 1–4; amended 2026-12-19):**
  the site lives at `apps/docs` as the root npm workspace `@apollo/docs`
  (placement D1, following the Q12 workspace pattern — not a top-level
  `website/`). There is one docs tree in repo-root `docs/` — the authored
  pages and the canonical `docs/sun-language.md` sit side by side and are
  served by a single docs instance under `/docs/` (`/docs/sun-language`
  for the spec), with `docs/superpowers/` excluded from the build. A static
  redirect at `/spec/sun-language` forwards to `/docs/sun-language`. The
  spec file stays at `docs/sun-language.md` and remains canonical — it is
  edited in place, never forked into `apps/docs`.
  React-peer outcome (Task 1): `@docusaurus/core`/`@docusaurus/preset-classic`
  3.10.2 resolved cleanly at the root install against React 19
  (`react`/`react-dom` `^19.2.3`, peers `^18||^19`), so the
  separate-lockfile fallback was not taken. The optional `make docs`
  target runs `npm run build -w @apollo/docs`; the docs build is
  deliberately not added to `make test`.
- **Release `1.0.0-beta.1`:** all packages versioned `1.0.0-beta.1` (VS Code
  extension `1.0.0`). CI exists at `.github/workflows/ci.yml` (C, OCaml,
  docs, VS Code extension compile, and an installed-layout smoke test).
  Release-artifact checklist lives in `CHANGELOG.md`.

## Testing rules

- **No physical bulb may be required by any automated check.** Tests use the
  debug driver, the simulated plug, fake-clock C tests, and near-zero waits
  (`wait 0s` / `500ms`).
- Never run `loop inf:` examples in automated tests.
- A Sun program with an unknown colour/device/driver, an invalid endpoint
  for its driver, or an out-of-range literal must fail in the shared checker
  before any device is contacted.
- `make build` must stay green at every stage boundary once the OCaml
  toolchain is present; do not mark a stage done on C-only evidence.

## Decisions Q1–Q15 (settled 2026-12-19)

All Q1–Q15 are decided by the owner (2026-12-19); the record lives in the
Sun spec's Decisions section (`docs/sun-language.md`). In brief: Q1
temperature 1800–10000; Q2 round-half-up RGB→HSV; Q3 case-insensitive
keywords, case-preserved identifiers; Q4 Python-style tabs (tabsize 8);
Q5 string escapes `\"` `\\` `\n` `\t` `\r`, single-line strings; Q6 no
`main:` alias; Q7 reject duration/integer overflow, no fixed cap; Q8
group aborts on first failing member; Q9 discovered plugin drivers
(capability-aware checker, runtime descriptor revalidation); Q10 registered
devices in `devices.sun` plus inline declarations; Q11 `apollo run
<file.sun>`, no `--check`; Q12 npm workspaces (`@apollo/docs` only);
Q13/Q15 Sun has no HTTP API (interfaces are the CLI, C/OCaml APIs, and
`sun-lsp`). Changing any of these is a spec amendment — ask first.

## Metadata debt

- License holder: MIT `LICENSE.md` names William Galvin (2026).
- `interpreter.opam` is generated from `dune-project`; edit `dune-project`
  and regenerate with `dune build` rather than hand-editing the `.opam`.
