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
block of commands. The interpreter runs them in order, except inside
a `parallel:` block, where branches run concurrently (see
[Concurrency](docs/sun-language.md#concurrency)). With the debug
driver, each command is printed with an elapsed timestamp instead
of sent, so you can watch waits and parallel branches play out and
run the example with no bulb attached.

Apollo is a driver platform. A device class is a set of capabilities
a driver declares. A bulb might declare power, brightness, and
color temperature. A plug might declare only power. Both work the
same way in Apollo. The examples use lights, but lights are not the
limit of what a driver can declare. To add a device class, publish a
driver, clone it into a plugins directory, verify it, register a
device, and run a scene. You do not need to recompile Apollo.

## Quick start

You need CMake 3.20+, a C compiler toolchain, and OCaml with `dune`,
`menhir`, `sedlex`, `ctypes`, and `ctypes-foreign` (for example
`eval $(opam env --switch=apollo)`). Node.js 20+ and npm are only for
building the documentation site below.

From the repository root:

```bash
make build    # C libraries + plugins, the apollo CLI, and sun-lsp
make run      # run the example scene (prints timestamped commands, sends none)
```

None of this needs a physical bulb; it all uses the debug driver.
See the [Quickstart](docs/quickstart.md) for prerequisites detail,
running your own scene, and exit codes.

To install, build with `make build`, then run
`cmake --install build --prefix <prefix>`. The installed tree puts
the CLI at `<prefix>/bin/apollo` and `sun-lsp` at
`<prefix>/bin/sun-lsp`. The bundled drivers go under
`<prefix>/share/apollo/plugins/`, and the probe helper at
`<prefix>/libexec/apollo/apollo-plugin-probe`.

## The `apollo` CLI

One public binary, `apollo`:

```bash
apollo --help                            # print usage (exit 0)
apollo run <file.sun>                    # run a Sun scene
apollo plugins list [--json]             # list discovered drivers
apollo plugins verify [--json] [name]    # statically + dynamically verify plugins
apollo devices add NAME --driver D (--host H|--id I) [--port N] [--settle DURATION]
apollo devices list [--json]
apollo devices show NAME
apollo devices discover [--driver D] [--json]
```

Devices are configured once in `~/.config/apollo/devices.sun` and
named in scenes with `@device NAME`. A scene can also declare a
device inline with `@device NAME using "driver" ...`, when you only
need it once. Drivers are plugin folders. Each folder holds a
`driver.sun` manifest and a shared library exporting
`apollo_driver_entry`. Apollo discovers them from
`$APOLLO_PLUGIN_PATH`, the XDG data dir, `./plugins`, and the
bundled install directory. `apollo plugins verify` checks a plugin
statically and probes it in a subprocess before any scene runs.
`apollo run` re-validates every descriptor against its manifest at
load time.

## What is in the repo

| Component | Path | What it does |
|---|---|---|
| C core | `lib/core` | The plugin ABI (`apollo/driver.h`), registry/loader, device handles, and the job scheduler |
| Kasa driver | `lib/drivers/kasa` | Sends commands to TP-Link bulbs (legacy port 9999 only) |
| Debug driver | `lib/drivers/debug` | Prints timestamped commands instead of sending them |
| Simulated plug | `lib/drivers/simulated_plug` | Power-only test driver; appends timestamped commands to `$SIMPLUG_LOG` if set |
| OCaml binding | `lib/ocaml` | Lets OCaml apps call the C library without touching ctypes (see Implementation below) |
| Sun interpreter | `apps/interpreter` | The `apollo` CLI (`run`, `plugins`, `devices`); examples in `apps/interpreter/examples/` |
| Language server | `apps/lsp` | `sun-lsp`: diagnostics, hover, completion, definition, symbols |
| Editor support | `editors/{vscode,nvim}` | Highlighting and LSP clients for VS Code and Neovim |
| Documentation | `docs/` | Every documentation page, including the Sun spec |
| Probe helper | `tools/plugin_probe.c` | `apollo-plugin-probe`, used by `apollo plugins verify` |

## How it works

**drivers → C core → apps**

Apps go through the C core (`libapollo`), and drivers do the
hardware-specific work at the bottom. A driver is a plugin:
`apollo` discovers its `driver.sun` manifest, loads its shared
library, and routes capabilities to it. To support new hardware,
publish a plugin folder and build against `apollo/driver.h`. The
core and every app stay unchanged. See the
[driver contract](lib/drivers/README.md),
[Architecture](docs/architecture.md), and
[Add your own device](docs/add-your-own-device.md).

Every device command in a scene is a job in the C scheduler:
per-device FIFO with a settle gate after each completed capability,
round-robin across devices. Inside a scene, a `parallel:` block runs
its statements as concurrent branches and joins when all finish. The
full ordering, settle, and failure rules are in
[Concurrency](docs/sun-language.md#concurrency), and
[Scheduler & concurrency](docs/scheduler-and-concurrency.md) shows
them at work in real debug output.

The Sun interpreter and `sun-lsp` share one OCaml frontend (lexer,
parser, and the `Sun_check` checker) and one plugin/device context,
so an error in your editor is the error `apollo run` would report.

## Implementation notes

For readers working on the code rather than running scenes. The
canonical sources are the headers, the driver contract, and the Sun
spec; this section orients and links rather than copies them.

**C core (`lib/core`), headers in `lib/core/include/apollo/`.**
`driver.h` is the frozen plugin ABI: status codes, capability
descriptors (argument ranges, settle times), the plugin descriptor
each driver exports via `apollo_driver_entry`, and the connector
lifecycle. `registry.h` is the caller side: per-instance registry
and `dlopen` loading, driver lookup, and device
open/invoke/discover/close. `scheduler.h` is the job scheduler
below. `driver_util.h` is an optional header-only helper for driver
authors. Everything is `extern "C"`, so any language with C FFI can
call the caller side.

**Embedding the core.** Link `libapollo`, create a registry
(`apollo_registry_new`), load plugins
(`apollo_registry_load_plugin` / `apollo_registry_load_directory`),
open devices (`apollo_device_open`), then invoke capabilities
directly or submit scheduler jobs (`apollo_scheduler_submit`, with
`apollo_job_await` / `apollo_job_poll`). Validate argument ranges
from the driver descriptor before calling, translate
`apollo_status_t` into your language's errors, and close in reverse
order: scheduler, devices, registry. Verify first runs against the
debug driver, which prints every command with an elapsed timestamp.

**Scheduler mechanism.** A small worker pool (default 4 workers,
tunable via `apollo_scheduler_options_t.worker_count`) dispatches
jobs: per-device FIFO with no overlap, round-robin across ready
devices (least-recently served first), and a settle gate making a
device's next job dispatchable at `last completion + max(previous
capability settle, device settle)` on a monotonic clock. Each
driver's declared threading lane (`serial`, `per-device`,
`parallel`) bounds how its jobs may overlap. Only queued jobs
cancel; running jobs always finish. The clock is injectable for the
C unit tests (`now_ms` / `sleep_until_ms`); there is no virtual-time
mode for `apollo run`.

**OCaml binding (`lib/ocaml`, module `Apollo`).** The shipped caller
of the C core: it owns the `dlopen` of `libapollo.so` and the ctypes
bindings (signatures in
[`lib/ocaml/apollo.mli`](lib/ocaml/apollo.mli)), translates C status
codes into OCaml `(unit, string) result` values, and adds typed
wrappers (`on`, `off`, `brightness`, `hsv`, `color_temp`) over the
generic capability invoke. The interpreter and `sun-lsp` consume
this module and never touch ctypes directly. It is an internal
binding, not a public API surface. The user-facing surfaces are the
`apollo` CLI and `sun-lsp`; developers embedding the core use the
C headers above.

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
`docs/sun-language.md` in this repo — including
[Concurrency](docs/sun-language.md#concurrency) (parallel branches,
the scheduler, settle gates, and failure/interrupt behavior).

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
