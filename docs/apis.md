---
id: apis
title: APIs
slug: /apis
---

# APIs

One client uses the C core: the OCaml API in `lib/ocaml`. It wraps
`libapollo.so` through ctypes/`dlopen` so OCaml apps — the Sun
interpreter above all — never touch FFI directly.

## OCaml API (`lib/ocaml`)

Module `Apollo`. It owns the `dlopen` of `libapollo.so` and the
ctypes bindings (signatures and struct layouts mirror
`lib/core/include/apollo/*.h` exactly), and translates C status
codes into OCaml `(unit, string) result` values.

Registry and plugins:

- `registry_new`, `registry_free` — the per-instance registry
- `load_plugin registry path`, `load_directory registry dir` — load
  plugin libraries (`dlopen`); loaded plugins stay loaded for the
  life of the process
- `driver_info registry name` — the loaded descriptor (name,
  endpoint kind, default port, threading, capabilities)

Devices:

- `open_device registry ~driver ~address ~port ~settle_ms` — bind a
  device (`address` is the driver's endpoint string: a host for
  `tcp-host` drivers, an id for `id` drivers)
- `close_device` — run the connector's `destroy` and free the device
- `invoke dev ~capability args` — run one capability by name
- `on`, `off`, `brightness`, `hsv`, `color_temp` — typed wrappers
  over `invoke`, for the standard light capabilities (their ranges
  are the driver's declared capability ranges: `brightness` 0–100,
  `hsv` hue 0–360 / saturation 0–100 / value 0–100, `color_temp`
  1800–10000 on the bundled light drivers)

Discovery and scheduling:

- `discover registry driver` — list candidates a driver's
  `discover` slot reports
- `scheduler_new registry ~worker_count`, `submit`, `await_job`,
  `poll_job`, `cancel_job`, `release_job`, `cancel_all`,
  `scheduler_free` — the C scheduler. `await_job` blocks (the
  foreign call releases the runtime lock) and releases the job
  exactly once; `poll_job` is the non-blocking form for callers
  that need to react to interrupts.

A failing call returns `Error <message>` naming the operation and
the C status; nothing pretends a failed command succeeded.
Arguments outside the C `int32` range are rejected before any call.

For how these layers fit together, read [Architecture](./architecture.md).
For the C interface the OCaml API sits on, and how to build your own
API on it, see
[Drivers and the C interface](./drivers-and-c-interface.md).
