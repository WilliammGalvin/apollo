<div align="center">

# Apollo

Control devices with Sun scripts and pluggable drivers.

Apollo has one small C core. Sun scripts and your editor go through
that core, and a driver decides whether a command reaches a bulb or
is only printed.

[apollo.williamgalvin.me](https://apollo.williamgalvin.me) &nbsp; [Documentation](docs/intro.md) &nbsp; [Sun language reference](docs/sun-language.md) &nbsp; [Changelog](CHANGELOG.md) &nbsp; [License](LICENSE.md)

</div>

---

A Sun scene looks like this (shortened from
[`finite.sun`](apps/interpreter/examples/finite.sun)):

```sun
@device A using "debug"
@color warm = rgb 255 180 80
@group all = [A, B]
start:
  all on
  A hsv warm
  wait 500ms
  loop 3:
    A brightness 80
    wait 0s
  all off
```

Declare your devices, colors, and groups, then write one `start:`
block of commands. The interpreter runs them in order. With the
debug driver, each command is printed instead of sent, so you can
run the example with no bulb attached.

Apollo is a driver platform: a device class is a set of capabilities
a driver declares, and anything that declares them — a bulb, a plug,
eventually a blind — is first-class. Lights are the flagship class
and the worked example, not the boundary of the system. The success
test for the platform: a third party publishes a driver, you clone
it into a plugins directory, verify it, register a device, and run
a scene — without recompiling Apollo.

## Quick start

You need CMake 3.20+, a C compiler toolchain, OCaml with `dune`,
`menhir`, and `sedlex` (for example `eval $(opam env --switch=apollo)`),
and Node.js 20+ with npm.

From the repository root:

```bash
npm install   # install the npm workspace once (the docs site)
make build    # C libraries + plugins, the apollo CLI, and sun-lsp
make test     # build, then run the C and OCaml test suites
make run      # run the example scene (prints commands, sends none)
```

No test and no step above needs a physical bulb: they all use the
debug driver.

Run a scene of your own with the built binary. `make build` does not
put it on your `PATH`, and it needs `build/` on `LD_LIBRARY_PATH` to
find `libapollo.so`:

```bash
LD_LIBRARY_PATH=build _build/default/apps/interpreter/bin/main.exe run <file.sun>
```

Checker and parse errors exit `1` before any device is contacted.
A missing script argument exits `2` and prints usage. Interrupting a
run with SIGINT cancels queued commands and exits `130`.

An installed tree (`cmake --install build --prefix <prefix>` after
`dune build`) puts the same CLI at `<prefix>/bin/apollo` with the
bundled drivers under `<prefix>/share/apollo/plugins/`, the probe
helper at `<prefix>/libexec/apollo/apollo-plugin-probe`, and
`sun-lsp` at `<prefix>/bin/sun-lsp`.

## The `apollo` CLI

One public binary, `apollo`:

```bash
apollo run <file.sun>                    # run a Sun scene
apollo plugins list [--json]             # list discovered drivers
apollo plugins verify [--json] [name]    # statically + dynamically verify plugins
apollo devices add NAME --driver D (--host H|--id I) [--port N] [--settle DURATION]
apollo devices list [--json]
apollo devices show NAME
apollo devices discover [--driver D] [--json]
```

Devices are configured once in `~/.config/apollo/devices.sun` and
named in scenes with `@device NAME`; scenes can also declare inline
one-offs with `@device NAME using "driver" ...`. Drivers are plugin
folders — a `driver.sun` manifest plus a shared library exporting
`apollo_driver_entry` — discovered from `$APOLLO_PLUGIN_PATH`, the
XDG data dir, `./plugins`, and the bundled install directory.
`apollo plugins verify` checks a plugin statically and probes it in
a subprocess before any scene runs; `apollo run` re-validates every
descriptor against its manifest at load time.

## What is in the repo

| Component | Path | What it does |
|---|---|---|
| C core | `lib/core` | The plugin ABI (`apollo/driver.h`), registry/loader, device handles, and the job scheduler |
| Kasa driver | `lib/drivers/kasa` | Sends commands to TP-Link bulbs (legacy port 9999 only) |
| Debug driver | `lib/drivers/debug` | Prints commands instead of sending them |
| Simulated plug | `lib/drivers/simulated_plug` | Power-only proof driver; appends timestamped commands to `$SIMPLUG_LOG` if set |
| OCaml API | `lib/ocaml` | Call the C library from OCaml without touching ctypes |
| Sun interpreter | `apps/interpreter` | The `apollo` CLI (`run`, `plugins`, `devices`); examples in `apps/interpreter/examples/` |
| Language server | `apps/lsp` | `sun-lsp`: diagnostics, hover, completion, definition, symbols |
| Editor support | `editors/{vscode,nvim}` | Highlighting and LSP clients for VS Code and Neovim |
| Documentation | `docs/` | Every documentation page, including the Sun spec |
| Probe helper | `tools/plugin_probe.c` | `apollo-plugin-probe`, used by `apollo plugins verify` |

## How it works

**drivers → C interface → OCaml API → apps**

Apps talk to the APIs, the APIs talk to the C core, and drivers do
the hardware-specific work at the bottom. A driver is a plugin:
`apollo` discovers its `driver.sun` manifest, loads its shared
library, and routes capabilities to it. To support new hardware,
publish a plugin folder and build against `apollo/driver.h` — the
core and every app stay unchanged. See the
[driver contract](lib/drivers/README.md),
[Architecture](docs/architecture.md), and
[Drivers and the C interface](docs/drivers-and-c-interface.md).

Every device command in a scene is a job in the C scheduler:
per-device FIFO with a settle gate after each completed capability,
round-robin across devices. Inside a scene, a `parallel:` block runs
its statements as concurrent branches and joins when all finish.

One OCaml API sits over the library: OCaml programs call it directly
through `lib/ocaml` and never touch ctypes.

The Sun interpreter and `sun-lsp` share one OCaml frontend (lexer,
parser, and the `Sun_check` checker) and one plugin/device context,
so an error in your editor is the error `apollo run` would report.

## Editors

`sun-lsp` speaks JSON-RPC over stdio and is built by `make build`.
It reports diagnostics from the same `Sun_check` the interpreter
uses, plus hover, completion, definition, and document symbols.

- **VS Code:** the extension in `editors/vscode` starts the binary
  named by `sun.lsp.path` (default `"sun-lsp"` on your `PATH`). See
  the [VS Code extension README](editors/vscode/README.md).
- **Neovim:** add `editors/nvim` to your `runtimepath` for
  highlighting of `*.sun` files, and load `editors/nvim/lsp.lua` for
  the LSP client. Details are in the
  [Neovim README](editors/nvim/README.md).

## Documentation

The documentation site (`@apollo/docs`) lives in `apps/docs`; its
pages live in `docs/` and are served by a single docs instance under
`/docs/`.

```bash
npm run start -w @apollo/docs   # run the site locally
npm run build -w @apollo/docs   # build it
```

Start with the [documentation home page](docs/intro.md), the
[Quickstart](docs/quickstart.md), or
[Write Sun scenes](docs/sun-examples.md). The exact grammar, ranges,
and execution rules for Sun are in the
[Sun language reference](docs/sun-language.md), which stays at
`docs/sun-language.md` in this repo.

## Commands

| Command | What it does |
|---|---|
| `make build` | Build the C libraries and plugins, the `apollo` CLI, and `sun-lsp` |
| `make test` | Build, then run the C and OCaml test suites |
| `make run` | Run the finite debug-driver example scene |
| `make docs` | Build the documentation site |
| `make clean` | Remove the native build output and interpreter artifacts |
| `npm run start -w @apollo/docs` | Run the documentation site locally |

Run `npm install` at the repo root first. It installs the
`@apollo/docs` workspace.

## Release

All packages are versioned `1.0.0-beta.1`, except the VS Code
extension, which uses `1.0.0`. The release checklist is in
[CHANGELOG.md](CHANGELOG.md). CI runs the C, OCaml, Node (docs and
VS Code extension), and install-layout smoke suites on pushes and
pull requests to `main` and `develop`.

Apollo is MIT licensed. See [LICENSE.md](LICENSE.md).
