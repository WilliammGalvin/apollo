---
id: drivers-and-c-interface
title: Drivers and the C interface
slug: /drivers-and-c-interface
---

# Drivers and the C interface

Apollo is a driver platform, and the platform contract is the layer
between devices and everything else. Below it, drivers speak to
specific devices in their own protocols. Above it, APIs speak to
programs. The C core in the middle never changes when you add either
one: a device class is a set of capabilities a driver declares, and
lights — the flagship, best-supported class — are one instance of
that pattern, not the boundary.

That split is what lets you publish a driver anyone can load, and
build your own API on Apollo. This page explains the driver system
and the C interface, then shows the API Apollo ships on top of
them: the OCaml API the Sun interpreter uses.

**drivers → C interface → OCaml API → apps**

Adding a new kind of device means writing a driver. Adding a new way
to control devices (a CLI, a Python library, a house dashboard)
means writing an API. Neither change touches the core or the
existing apps.
The full layering is on the [Architecture](./architecture.md) page.

In plain terms: each connection type (Wi-Fi today, Bluetooth someday)
gets a driver that translates standard light commands into that bulb's
own protocol. Above the drivers, one C interface stays fixed, and FFI
lets virtually any language call it. I arrived at this shape while
working out a standard library for my Cherry language. Apollo is that
lesson applied to device control, and a highlight of what C
underneath languages makes possible.

## The C interface

The contract lives in `lib/core/include/apollo/`:

- `driver.h` is the ABI-frozen plugin header: statuses, capability
  descriptors, the plugin descriptor, and the connector lifecycle.
- `registry.h` declares the per-instance registry (`dlopen` loader,
  driver lookup, device open/invoke/close/discover).
- `scheduler.h` declares the job scheduler every command goes
  through.
- `driver_util.h` is an optional header-only helper (bounded buffer
  writers, checked TCP transport) for driver authors; it is not
  ABI-frozen.

A plugin exports exactly one descriptor:

```c title="lib/core/include/apollo/driver.h"
typedef struct apollo_plugin_descriptor {
  uint32_t abi_version;              /* APOLLO_PLUGIN_ABI_VERSION = 1 */
  uint32_t struct_size;
  const char *name;                  /* e.g. "kasa" */
  const char *endpoint_kind;         /* "tcp-host", "id", "none", ... */
  int default_port;                  /* 0 = driver has none */
  int threading;                     /* serial | per-device | parallel */
  const apollo_capability_t *capabilities;
  size_t capability_count;
  apollo_connector_t *(*create)(const char *address, int port);
  int (*discover)(apollo_discovery_sink sink, void *user);  /* may be NULL */
} apollo_plugin_descriptor_t;

const apollo_plugin_descriptor_t *apollo_driver_entry(void);
```

The core validates every invocation against the capability schema
(argument count and ranges) before calling the driver's `build`
function, returning `APOLLO_ERR_INVALID_ARG` without touching the
driver; an undeclared capability returns `APOLLO_ERR_UNSUPPORTED`.

Every command returns an `apollo_status_t`: `APOLLO_OK` on success,
or a negative status (`APOLLO_ERR_CONNECT`, `APOLLO_ERR_SEND`,
`APOLLO_ERR_TIMEOUT`, and the additive plugin codes in `driver.h`).
A driver's `send_command` returns these negatives directly.

Capability ranges live in the descriptor (and identically in the
manifest): the core enforces argument count and ranges at invoke
time, and the Sun checker enforces the same manifest ranges before
a scene ever runs. If you build your own API, read the ranges from
`apollo_registry_find_driver` and validate the same way. The
bundled drivers' ranges are listed in the
[Sun language reference](./sun-language.md#validation-ranges) and on
the [APIs](./apis.md) page.

Failure is part of the contract. If a driver cannot build a command,
the core returns `APOLLO_ERR_SEND` without sending anything. If sending
fails, you get the same status. Nothing sends a placeholder command
and pretends it worked.

## Drivers

A driver implements one entry per declared capability: a `build`
function that serializes arguments into a bounded buffer, plus the
connector's `send_command` that transmits it. `create` must not touch
the network; it only binds an endpoint.

A plugin is a folder containing a `driver.sun` manifest (name,
endpoint kind, default port, threading, capabilities with ranges and
settle times) and the shared library the manifest names. The
manifest and the descriptor must agree field for field:
`apollo plugins verify` probes this in a subprocess, and
`apollo run` re-validates it in-process before creating any device.
Verification proves validity, not safety: a plugin `.so` is arbitrary
native code running with your privileges.

Names are public contract: Sun `@device` declarations refer to
drivers by name, so never rename an existing one.

Apollo ships three bundled plugin packages (installed under
`share/apollo/plugins/`):

| Driver | Registered name | Endpoint | What it does |
|---|---|---|---|
| Kasa | `"kasa"` | `tcp-host` (default port 9999) | Sends commands to TP-Link bulbs (legacy port 9999 only) |
| Debug | `"debug"` | `none` | Prints commands instead of sending them; discovery returns one simulated candidate |
| Simulated plug | `"simulated_plug"` | `none` | Power-only proof driver: appends timestamped commands to `$SIMPLUG_LOG` if set, never touches hardware |

To write your own, create a plugin folder with a `driver.sun` and a
library built against `apollo/driver.h` (and optionally the
header-only `apollo/driver_util.h` transport helpers) exporting
`apollo_driver_entry`. Clone it into a plugins directory
(`$APOLLO_PLUGIN_PATH`, `$XDG_DATA_HOME/apollo/plugins`, `./plugins`,
or the bundled directory), run `apollo plugins verify`, register
devices with `apollo devices add`, and run a scene.

## Scheduler and threading lanes

Every device command in a scene is a job submitted to the C-core
scheduler (`apollo/scheduler.h`): `apollo_scheduler_submit` returns a
job handle, `apollo_job_await` blocks the caller until it resolves
with an `apollo_status_t`. The scheduler invariant set:

- **Per-device serialization.** Two jobs for one device never
  overlap; within a device they run FIFO.
- **Round-robin fairness.** A ready device whose queue is non-empty
  is served in rotation (least-recently served first, insertion
  order breaking ties), so no device or branch starves another and a
  settle-gated device never blocks ready ones.
- **Settle gates.** A capability's `settle_ms` is the gap measured
  *after* that capability's job completes successfully. The device's next job is
  dispatchable at `last_completion + max(previous capability settle,
  device settle)` on a monotonic clock (no gate before the first
  job). E.g. after a `brightness` job with settle 800ms, the next job
  waits 800ms even if it is an `hsv` job whose own settle is 100ms;
  that 100ms then applies after the `hsv` job.
- **Threading lanes.** A driver's declared `@threading` decides how
  its jobs may overlap: `serial` = one global lane per driver name
  (two devices on the same serial driver never run at once),
  `per-device` = serialization per connector instance, `parallel` =
  no lane beyond the per-device invariant above.
- **Cancellation.** Only queued jobs cancel (`apollo_job_cancel`
  returns 1; `apollo_scheduler_cancel_all` cancels everything
  queued); cancelled jobs resolve as `APOLLO_ERR_CANCELLED`. Running
  jobs always complete. `apollo_scheduler_free` cancels queued jobs
  and joins the workers.

Dispatch runs on a small worker pool (default 4 workers, tunable via
`apollo_scheduler_options_t.worker_count`). The scheduler clock is
injectable (`now_ms`/`sleep_until_ms`) for C unit tests only — there
is no virtual-time mode for `apollo run`; end-to-end timing tests use
the simulated plug fixture with millisecond settles.

## Build your own API on top

Any language that can call C can sit where the OCaml API sits. The
shape is the same everywhere:

1. **Link `libapollo`** (build the repo with CMake; the installed
   headers are `apollo/*.h`).
2. **Create a registry and load plugins.** `apollo_registry_new()`,
   then `apollo_registry_load_plugin()` per `.so` (or
   `apollo_registry_load_directory()` for a plugins directory).
   `apollo_registry_find_driver()` returns NULL for a name with no
   loaded plugin, so check for that first.
3. **Open a device.** `apollo_device_open()` with the driver name,
   endpoint string, port (0 = the driver's default), and device
   settle; it returns a status through the out-parameter.
4. **Invoke capabilities.** `apollo_device_invoke()` with a
   capability id and `apollo_value_t` args, or submit jobs to the
   scheduler (`apollo_scheduler_submit` / `apollo_job_await` /
   `apollo_job_poll`). Translate each `apollo_status_t` into your
   API's errors: an exception or a result value.
5. **Validate in your layer.** Read ranges from the descriptor and
   check arguments before calling, the way the Sun checker does
   against the manifest.
6. **Close in reverse order.** Stop the scheduler, then
   `apollo_device_close()` each device (the core calls the
   connector's `destroy` and frees it), then free the registry.

Verify with the debug driver first. It prints every command, so you
can confirm your API builds the right calls with no bulb attached.
Point the same code at `"kasa"` when you are ready for real hardware.

## The API Apollo ships

**OCaml API (`lib/ocaml`), for the interpreter.** This is the surface
Sun scripts run on. The library owns the `dlopen` of `libapollo.so`
and the ctypes bindings, and it translates C status codes into OCaml
`(unit, string) result` values. Apps built on it never touch ctypes or
FFI directly. Its calls mirror the C functions: `registry_new`,
`load_plugin`/`load_directory`, `driver_info`, `open_device`,
`close_device`, `invoke` (plus typed
`on`/`off`/`brightness`/`hsv`/`color_temp` wrappers), `discover`, and
the scheduler (`scheduler_new`, `submit`, `await_job`, `poll_job`,
`cancel_job`, `release_job`, `cancel_all`, `scheduler_free`).

The OCaml API is not special. It is one caller of the interface,
which is the point: yours would be another.
