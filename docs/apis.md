---
id: apis
title: APIs
slug: /apis
---

# APIs

One client uses the C core: the OCaml API in `lib/ocaml`. It wraps
`libapollo.so` through ctypes/`dlopen` so OCaml apps — the Sun
interpreter above all — never touch FFI directly.

The Go HTTP server, the `@apollo/typescript` browser client, and the
dashboard that used them were removed in the driver-platform repo
simplification; see the design record in
`docs/superpowers/specs/2026-12-20-apollo-driver-platform-design.md`.
Decisions Q12, Q13, and Q15 are superseded accordingly — see the
[Sun language reference](./sun-language.md#decisions-q1q15).

## OCaml API (`lib/ocaml`)

Module `Apollo`. It owns the `dlopen` of `libapollo.so` and the ctypes
bindings, and translates C status codes into OCaml `(unit, string)
result` values. Its calls mirror the C functions:

- `create_connector` — look up a registered driver by name (`"kasa"`,
  `"debug"`)
- `init` — bind a connector to a host and port
- `on`, `off`, `brightness`, `hsv`, `color_temp` — the light commands,
  with their usual ranges (`brightness` 0–100, `hsv` hue 0–360 /
  saturation 0–100 / value 0–100, `color_temp` 1800–10000)

A failing command returns `Error <message>` naming the device and the
failure; nothing pretends a failed command succeeded.

For how these layers fit together, read [Architecture](./architecture.md).
For the C interface the OCaml API sits on, and how to build your own
API on it, see
[Drivers and the C interface](./drivers-and-c-interface.md).
