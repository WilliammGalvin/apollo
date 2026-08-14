# Apollo

Apollo is a smart-light control project built around a C lighting core, pluggable connectors, a Go HTTP API, an OCaml interpreter for a simple lighting script language, and a Next.js dashboard.

## What’s in the repo

- `lib/core`: shared C library for light control and connector registration.
- `lib/connectors/kasa`: TP-Link Kasa connector implementation.
- `lib/connectors/debug`: local debug connector that prints commands instead of sending them.
- `server`: Go HTTP server that exposes a simple REST API for lights.
- `interpreter`: OCaml interpreter for the `Sun` script language.
- `web`: Next.js frontend for toggling a light through the API.

## Architecture

The C layer defines an `apollo_light_t` plus a connector interface. Connectors register themselves under a name such as `kasa` or `debug`, and the core library uses them to build and send light commands.

The Go server embeds the native libraries through cgo and exposes endpoints like `/api/on`, `/api/off`, `/api/brightness`, `/api/hsv`, and `/api/temp`.

The interpreter reads a `Sun` script and executes light commands against the native library. The sample script lives at `interpreter/scripts/main.sun`.

The web app is a minimal dashboard that talks to `http://localhost:8080/api`.

## Prerequisites

- CMake 3.20+
- A C compiler toolchain
- Go 1.22+
- OCaml with `dune` and `menhir`
- Node.js 20+ and npm

## Build

Build the native libraries and the OCaml interpreter from the repository root:

```bash
make build
```

This runs CMake for the C libraries and `dune build` inside `interpreter/`.

## Run

Run the OCaml interpreter demo from the repository root:

```bash
make run
```

This executes the interpreter against `interpreter/scripts/main.sun` and expects the shared libraries to be present in `build/`.

Run the Go API server:

```bash
make server
```

The server listens on `:8080` and currently initializes a light named `lighta`.

## Frontend

Start the dashboard in `web/`:

```bash
cd web
npm install
npm run dev
```

By default, the page expects the API server at `http://localhost:8080`.

## API

The Go server exposes these endpoints:

- `GET /api/on?name=<device>`
- `GET /api/off?name=<device>`
- `GET /api/brightness?name=<device>&v=<0-100>`
- `GET /api/hsv?name=<device>&h=<hue>&s=<sat>&v=<val>`
- `GET /api/temp?name=<device>&t=<kelvin-ish value>`

If `name` is omitted, the server defaults to `lighta`.

## Notes

- The debug connector is useful for local development because it logs commands instead of talking to hardware.
- `make clean` removes the native build output and cleans the interpreter build artifacts.