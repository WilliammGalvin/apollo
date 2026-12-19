---
id: drivers-and-c-interface
title: Drivers and the C interface
slug: /drivers-and-c-interface
---

# Drivers and the C interface

Apollo is overengineered in exactly one place, on purpose: the layer
between hardware and everything else. Below it, drivers speak to
specific bulbs. Above it, APIs speak to programs. The C core in the
middle never changes when you add either one.

That split is what lets you build your own API on Apollo. This page
explains the driver system and the C interface, then shows the two APIs
Apollo already ships on top of them: the OCaml API the Sun interpreter
uses, and the Go API the TypeScript client and dashboard use.

**drivers → C interface → OCaml and TypeScript APIs → apps**

Adding a new kind of bulb means writing a driver. Adding a new way to
drive bulbs (a CLI, a Python library, another HTTP service) means
writing an API. Neither change touches the core or the existing apps.
The full layering is on the [Architecture](./architecture.md) page.

In plain terms: each connection type (Wi-Fi today, Bluetooth someday)
gets a driver that translates standard light commands into that bulb's
own protocol. Above the drivers, one C interface stays fixed, and FFI
lets virtually any language call it. I arrived at this shape while
working out a standard library for my Cherry language. Apollo is that
lesson applied to lights, and a highlight of what C underneath
languages makes possible.

## The C interface

The contract lives in two headers in `lib/core/include/apollo/`:

- `light.h` declares `apollo_light_t`, the connector vtable, the
  status enum, and the light commands.
- `registry.h` declares how drivers register themselves and how
  callers look one up by name.

A light is a host, a port, and a connector:

```c title="lib/core/include/apollo/light.h"
typedef struct apollo_light {
  char host[64];
  int port;
  apollo_connector_t *connector;
} apollo_light_t;
```

You get a connector from the registry by driver name, bind it to a
host and port, then call commands on the light:

```c title="main.c"
apollo_connector_t *conn = apollo_create_connector("debug");
apollo_light_t light;
apollo_light_init(&light, "127.0.0.1", 9999, conn);

apollo_light_on(&light);
apollo_light_brightness(&light, 80);
```

Every command returns an `apollo_status_t`: `APOLLO_OK` on success, or
`APOLLO_ERR_CONNECT`, `APOLLO_ERR_SEND`, or `APOLLO_ERR_TIMEOUT` when
something fails. Your API translates that status into whatever errors
fit its own surface.

| Call | What it does |
|---|---|
| `apollo_create_connector(name)` | Look up a registered driver by name, such as `"kasa"` or `"debug"` |
| `apollo_light_init(light, host, port, connector)` | Bind a connector to a host and port |
| `apollo_light_on` / `apollo_light_off` | Turn the light on or off |
| `apollo_light_brightness(light, 0-100)` | Set brightness |
| `apollo_light_hsv(light, hue, sat, val)` | Set color by hue, saturation, and value |
| `apollo_light_color_temp(light, temp)` | Set color temperature |

Ranges are checked by the layer above the core, not in these headers:
the Sun checker for scripts, the Go server and TypeScript client for
HTTP. If you build your own API, enforce the same ranges before you
call. They are listed in the
[Sun language reference](./sun-language.md#validation-ranges) and on
the [APIs](./apis.md) page.

Failure is part of the contract. If a driver cannot build a command,
the core returns `APOLLO_ERR_SEND` without sending anything. If sending
fails, you get the same status. Nothing sends a placeholder command
and pretends it worked.

## Drivers

A driver implements the `apollo_connector_t` vtable. It has five
functions: four that serialize a command into a buffer, and one that
sends it.

| Function | Job |
|---|---|
| `build_on(buf, max_len, on)` | Serialize an on or off command |
| `build_brightness(buf, max_len, brightness)` | Serialize a brightness command |
| `build_hsv(buf, max_len, hue, sat, val)` | Serialize an HSV command |
| `build_color_temp(buf, max_len, temp)` | Serialize a color temperature command |
| `send_command(host, port, cmd, response, max_len)` | Send the built command and write any reply into `response` |

Returning a negative value means failure. The core turns that into
`APOLLO_ERR_SEND` for your caller.

A driver registers itself under a stable name when it loads:

```c title="drivers/<name>/src/<name>.c"
__attribute__((constructor)) static void register_driver(void) {
  apollo_register_connector("mydevice", mydevice_connector_new);
}
```

The aggregate `apollo` library links every driver in, which is what
pulls that registration into your process. Names are public contract:
Sun `@device` declarations and server configuration refer to drivers
by name, so never rename an existing one.

Apollo ships two drivers:

| Driver | Registered name | Constructor | What it does |
|---|---|---|---|
| Kasa | `"kasa"` | `kasa_connector_new` | Sends commands to TP-Link bulbs (legacy port 9999 only) |
| Debug | `"debug"` | `debug_connector_new` | Prints commands instead of sending them |

To add a third, create `lib/drivers/<name>/` with a header declaring
`<name>_connector_new`, a source file implementing the five functions
and the registration, and a `CMakeLists.txt` that builds it against
`apollo_core`. Then add it to the root build and link it into the
aggregate library. The step-by-step version, with the full contract,
is in the
[driver guide](https://github.com/WilliammGalvin/apollo/blob/main/lib/drivers/README.md).

## Build your own API on top

Any language that can call C can sit where the OCaml and Go APIs sit.
The shape is the same everywhere:

1. **Link the aggregate library.** Link `libapollo` (the `apollo`
   target) plus the drivers you want registered, such as Kasa or
   Debug. Building from the repo root with CMake produces both.
2. **Create a connector by name.** Call
   `apollo_create_connector("debug")` while you develop. It returns
   `NULL` when no driver has that name, so check for that first.
3. **Initialize a light.** Call `apollo_light_init` with the host,
   port, and connector.
4. **Call the five commands.** Translate each `apollo_status_t` into
   your API's errors: an exception, a result value, an HTTP status.
5. **Validate in your layer.** Check ranges before calling the core,
   the way the Sun checker, the Go server, and the TypeScript client
   do.

Verify with the debug driver first. It prints every command, so you
can confirm your API builds the right calls with no bulb attached.
Point the same code at `"kasa"` when you are ready for real hardware.

## The two APIs Apollo ships

**OCaml API (`lib/ocaml`), for the interpreter.** This is the surface
Sun scripts run on. The library owns the `dlopen` of `libapollo.so`
and the ctypes bindings, and it translates C status codes into OCaml
`(unit, string) result` values. Apps built on it never touch ctypes or
FFI directly. Its calls mirror the C functions:
`create_connector`, `init`, `on`, `off`, `brightness`, `hsv`, and
`color_temp`.

**Go server (`apps/server`), for the dashboard.** The server calls the
same C functions through cgo and puts them behind HTTP on `:8080`.
That is the API the TypeScript client wraps, because browsers cannot
load a shared library. This layer owns HTTP validation and status
mapping: `400` for a bad value, `404` for an unknown device, `502`
when the device command fails. The endpoint list is on the
[APIs](./apis.md) page.

Neither API is special. They are two callers of the same interface,
which is the point: yours would be a third.
