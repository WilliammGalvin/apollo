# Apollo drivers

A driver is a plugin folder: a `driver.sun` manifest and a shared
library the author builds against `apollo/driver.h`. The core, the
OCaml API, and every app stay unchanged when you add one — `apollo`
discovers folders, loads their libraries with `dlopen`, and routes
capability invocations to them.

Bundled drivers:

| Directory | Registered name | Endpoint | Threading | Target |
|---|---|---|---|---|
| `lib/drivers/kasa/` | `"kasa"` | `tcp-host`, port 9999 | `per-device` | `apollo_kasa` |
| `lib/drivers/debug/` | `"debug"` | `none` | `parallel` | `apollo_debug` |
| `lib/drivers/simulated_plug/` | `"simulated_plug"` | `none` | `serial` | `apollo_simulated_plug` |

Installed, each lives at `share/apollo/plugins/<name>/` with its
`driver.sun` and `libapollo_<name>.so`.

## The contract

Include `apollo/driver.h` (the ABI-frozen header) and export exactly
one symbol:

```c
const apollo_plugin_descriptor_t *apollo_driver_entry(void);
```

The descriptor declares the driver name, endpoint kind
(`"tcp-host"`, `"id"`, or `"none"`), default port (0 = none),
threading lane (`serial` | `per-device` | `parallel`), the
capability table, a `create` function, and an optional `discover`
function.

### Capabilities

Each capability has an id from the standard registry, 0–3 integer
args with `(min, max)` ranges, a `settle_ms`, and a `build` function
that serializes the arguments into a bounded buffer:

```c
typedef struct apollo_capability {
  const char *id;                    /* "power", "brightness", "hsv", "color_temp", "position" */
  int arg_count;
  struct { int min, max; } args[3];
  int settle_ms;                     /* minimum gap after this capability's job completes */
  int (*build)(void *ctx, const apollo_value_t *args, int argc,
               char *buf, int max_len);   /* < 0 on failure */
} apollo_capability_t;
```

Standard capabilities in ABI v1:

| ID | Args | Sun verb(s) |
|---|---|---|
| `power` | 0–1 | `on`, `off` |
| `brightness` | 0–100 | `brightness` |
| `hsv` | hue 0–360, saturation 0–100, value 0–100 | `hsv` |
| `color_temp` | 1800–10000 | `temp` |
| `position` | 0–100 | *(reserved; no Sun verb)* |

Ranges shown are the bundled drivers' declarations; the core
validates every invocation against *your* declared ranges and
returns `APOLLO_ERR_INVALID_ARG` before calling `build`, and
`APOLLO_ERR_UNSUPPORTED` for an undeclared capability. Use
`apollo/driver_util.h` (header-only, not ABI-frozen) for the bounded
buffer writers `apollo_buf_puts`/`apollo_buf_printf`, which return
`< 0` on truncation instead of writing past the buffer.

### Connector lifecycle

```c
typedef struct apollo_connector {
  void *ctx;
  void (*destroy)(void *ctx);        /* frees ctx only */
  int (*send_command)(void *ctx, const char *cmd, char *response,
                      int max_len);  /* < 0 = Apollo status code */
} apollo_connector_t;

apollo_connector_t *(*create)(const char *address, int port);
```

`create` must not touch the network; it binds an endpoint to a fresh
heap-allocated connector. The core owns the connector struct: on
device close it calls `destroy(ctx)` and frees the struct. Never
return a static connector. `send_command` returns `APOLLO_OK` (0) or
a negative `apollo_status_t` (`APOLLO_ERR_CONNECT`,
`APOLLO_ERR_SEND`, `APOLLO_ERR_TIMEOUT`, …) directly — timeouts on
Linux sockets surface as `EAGAIN`, so classify `ETIMEDOUT` and
`EAGAIN`/`EWOULDBLOCK` alike, and save `errno` before calling
`close()`. The transport helpers in `driver_util.h`
(`apollo_tcp_connect` with a poll-bounded connect, `apollo_send_all`,
`apollo_recv_exact`, and the length-prefixed pair) implement exactly
that discipline.

Loaded plugins are never `dlclose`d in-process; only the probe
subprocess exits.

### Discovery (optional)

`discover` may be NULL. When present, it reports one candidate per
sink call and returns `>= 0` (or a negative status on failure). The
descriptor's `discover` slot is part of ABI v1. The debug driver
returns one simulated candidate (`simulated-device`); the Kasa
driver's slot is NULL. `apollo devices discover` prints candidates
and registers nothing by itself.

### The manifest

`driver.sun` declares the same facts declaratively, and manifest
and descriptor must agree field for field. Driver name must equal
the folder name and match `[a-z][a-z0-9_-]*`:

```text
@driver kasa
@plugin "libapollo_kasa.so"
@abi 1
@endpoint tcp-host
@default-port 9999
@threading per-device
@capability power 0 1 settle 0ms
@capability brightness 0 100 settle 100ms
```

`@endpoint` is one of `none`, `tcp-host`, `id`. `@default-port`, when
present, is 1–65535. `@plugin` names a file inside the folder (no
path separators). Unknown directives are errors.

Discovery precedence, highest first: `$APOLLO_PLUGIN_PATH`, then
`$XDG_DATA_HOME/apollo/plugins` (fallback
`~/.local/share/apollo/plugins`), then `./plugins`, then the bundled
`<prefix>/share/apollo/plugins`. A folder without a parseable
`driver.sun` is reported as invalid, never silently ignored, and the
highest-precedence folder for a name wins even when invalid.

### Verification

`apollo plugins verify` is two-layered: static manifest checks in
the CLI, then a dynamic probe (`apollo-plugin-probe` subprocess, one
plugin per invocation) that loads the library, compares the
descriptor with the manifest, creates a connector with a dummy
endpoint, and calls every capability `build` once with mid-range
arguments — never `send_command`, so no hardware is contacted.
`apollo run` re-validates descriptor against manifest in-process
before creating any device and never trusts an earlier verify
result. Verification proves validity, not safety: a plugin `.so` is
arbitrary code running with your privileges, probe included.

Driver names are public contract: Sun `@device` declarations refer
to drivers by name, so never rename an existing one (`"kasa"`,
`"debug"`, `"simulated_plug"`).

## Adding a driver

1. Create the plugin folder with `driver.sun` (above), a shared
   library built from your source exporting `apollo_driver_entry`,
   and optionally a README. Keep the `@plugin` filename in sync with
   your build output.
2. For a bundled driver, add `lib/drivers/<name>/` with a
   `CMakeLists.txt` that builds `apollo_<name>` and installs the
   library and manifest under `share/apollo/plugins/<name>/`, and
   register `add_subdirectory(lib/drivers/<name>)` in the root
   `CMakeLists.txt`. For an external driver, clone the folder into
   any directory on the discovery path above.
3. Run `apollo plugins verify <name>`, register devices with
   `apollo devices add`, and run a scene.

Verify without hardware: no automated check may require a physical
bulb. Exercise new drivers through the debug driver, the simulated
plug, or a fake endpoint.
