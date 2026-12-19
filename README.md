<div align="center">

# Apollo

Control smart lights with Sun scripts, an HTTP API, and a dashboard.

Apollo has one small C core. Sun scripts, the HTTP API, the dashboard,
and your editor all go through that core, and a driver decides whether
a command reaches a bulb or is only printed.

[apollo.williamgalvin.me](https://apollo.williamgalvin.me) &nbsp; [Documentation](docs/intro.md) &nbsp; [Sun language reference](docs/sun-language.md) &nbsp; [Changelog](CHANGELOG.md) &nbsp; [License](LICENSE.md)

</div>

---

A Sun scene looks like this (shortened from
[`finite.sun`](apps/interpreter/examples/finite.sun)):

```sun
@device A [ "127.0.0.1", 9999, "debug" ]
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

Declare your devices, colors, and groups, then write one `start:` block
of commands. The interpreter runs them in order. With the debug driver,
each command is printed instead of sent, so you can run the example
with no bulb attached.

## Quick start

You need CMake 3.20+, a C compiler toolchain, Go 1.22+, OCaml with
`dune` and `menhir` (for example `eval $(opam env --switch=apollo)`),
and Node.js 20+ with npm.

From the repository root:

```bash
npm install   # install the npm workspaces once
make build    # C libraries, the Sun interpreter, and sun-lsp
make test     # build, then run every test suite
make run      # run the example scene (prints commands, sends none)
```

No test and no step above needs a physical bulb: they all use the
debug driver.

Run a scene of your own with the built binary. `make build` does not
put it on your `PATH`, and it needs `build/` on `LD_LIBRARY_PATH` to
find `libapollo.so`:

```bash
LD_LIBRARY_PATH=build _build/default/apps/interpreter/bin/main.exe <file.sun>
```

Checker and parse errors exit `1` before any device is contacted. A
missing script argument exits `2` and prints usage.

## Run the server and dashboard

```bash
make server                                # Go HTTP API on :8080, light "lighta"
npm run dev -w @apollo/dashboard           # dashboard in a second terminal
```

Plain `make server` uses the Kasa driver, for use with a real bulb.
Prefix the command with `APOLLO_SERVER_DRIVER=debug` to print commands
instead. The dashboard expects the API at
`http://localhost:8080/api` unless you set `VITE_APOLLO_API_URL`.

## What is in the repo

| Component | Path | What it does |
|---|---|---|
| C core | `lib/core` | The shared light contract (`apollo_light_t`) and driver registry |
| Kasa driver | `lib/drivers/kasa` | Sends commands to TP-Link bulbs (legacy port 9999 only) |
| Debug driver | `lib/drivers/debug` | Prints commands instead of sending them |
| OCaml API | `lib/ocaml` | Call the C library from OCaml without touching ctypes |
| Go server | `apps/server` | The C API over HTTP (`/api/on`, `/api/off`, and more) |
| TypeScript client | `lib/typescript` | Browser-safe HTTP client (`createApolloClient`, `ApolloError`) |
| Dashboard | `apps/dashboard` | React and Vite app built on the TypeScript client |
| Sun interpreter | `apps/interpreter` | Runs Sun scenes; examples in `apps/interpreter/examples/` |
| Language server | `apps/lsp` | `sun-lsp`: diagnostics, hover, completion, definition, symbols |
| Editor support | `editors/{vscode,nvim}` | Highlighting and LSP clients for VS Code and Neovim |
| Documentation | `docs/` | Every documentation page, including the Sun spec |

## How it works

**drivers → C interface → OCaml and TypeScript APIs → apps**

Apps talk to the APIs, the APIs talk to the C core, and drivers do the
hardware-specific work at the bottom. Drivers register themselves under
a name such as `kasa` or `debug`, and the core routes each command to
the registered driver. To support new hardware, add a driver under
`lib/drivers/<name>/`: the core and every app stay unchanged. See the
[driver contract](lib/drivers/README.md),
[Architecture](docs/architecture.md), and
[Drivers and the C interface](docs/drivers-and-c-interface.md) for how
to build your own API on the same core.

In plain terms: each connection type (Wi-Fi today, Bluetooth someday)
gets its own driver, translating standard light commands into that
bulb's protocol. One C interface stays fixed above the drivers, and
FFI lets virtually any language call it. I arrived at this design
while working out a standard library for my Cherry language.

Two APIs sit over the same library. OCaml programs call it directly
through `lib/ocaml`. Browsers cannot load `libapollo.so`, so web apps
go through the Go server and the TypeScript client instead.

The Sun interpreter and `sun-lsp` share one OCaml frontend (lexer,
parser, and the `Sun_check` checker), so an error in your editor is the
error the interpreter would report.

## HTTP API

The Go server listens on `:8080`. Leave `name` out and it uses the
default light, `lighta`.

| Endpoint | Success (`200`) |
|---|---|
| `GET /api/on?name=<device>` | `{"status":"on"}` |
| `GET /api/off?name=<device>` | `{"status":"off"}` |
| `GET /api/brightness?name=<device>&v=<0-100>` | `{"status":"brightness <v>"}` |
| `GET /api/hsv?name=<device>&h=<0-360>&s=<0-100>&v=<0-100>` | `{"status":"hsv <h> <s> <v>"}` |
| `GET /api/temp?name=<device>&t=<1800-10000>` | `{"status":"temp <t>"}` |

Errors come back as `{"error":"…"}`:

- `400` when a numeric value is missing, not an integer, or out of
  range. The server never substitutes `0` for a value you did not send.
- `404` (`unknown device`) when the name does not match a known light.
- `502` (`device command failed`) when the device command itself fails.

`t` for `/api/temp` must be an integer from 1800 to 10000. Command
details and the TypeScript client are on the [APIs page](docs/apis.md).

## Editors

`sun-lsp` speaks JSON-RPC over stdio and is built by `make build`. It
reports diagnostics from the same `Sun_check` the interpreter uses,
plus hover, completion, definition, and document symbols.

- **VS Code:** the extension in `editors/vscode` starts the binary named
  by `sun.lsp.path` (default `"sun-lsp"` on your `PATH`). See the
  [VS Code extension README](editors/vscode/README.md).
- **Neovim:** add `editors/nvim` to your `runtimepath` for highlighting
  of `*.sun` files, and load `editors/nvim/lsp.lua` for the LSP client.
  Details are in the [Neovim README](editors/nvim/README.md).

## Documentation

The documentation site (`@apollo/docs`) lives in `apps/docs`; its pages
live in `docs/` and are served by a single docs instance under `/docs/`.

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
| `make build` | Build the C libraries, interpreter, and `sun-lsp` |
| `make test` | Build, then run the OCaml, Go, and TypeScript tests |
| `make run` | Run the finite debug-driver example scene |
| `make server` | Start the Go HTTP server on `:8080` |
| `make clean` | Remove the native build output and interpreter artifacts |
| `npm run dev -w @apollo/dashboard` | Start the dashboard |
| `npm run start -w @apollo/docs` | Run the documentation site locally |

Run `npm install` at the repo root first. It installs the
`@apollo/typescript`, `@apollo/dashboard`, and `@apollo/docs`
workspaces together.

## Release

All packages are versioned `1.0.0-beta.1`, except the VS Code
extension, which uses `1.0.0`. The first release is a GitHub
prerelease with built artifacts attached (native libraries, `sun`,
`sun-lsp`, and dashboard and docs builds). CI runs the C, Go, OCaml,
and Node suites on pushes and pull requests. The release checklist is
in [CHANGELOG.md](CHANGELOG.md).

Apollo is MIT licensed. See [LICENSE.md](LICENSE.md).
