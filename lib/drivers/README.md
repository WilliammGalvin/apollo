# Apollo drivers

Drivers are the hardware-facing layer of Apollo. They implement the
connector vtable declared in `lib/core/include/apollo/light.h`
(`apollo_connector_t`) and register themselves with the core registry
(`lib/core/include/apollo/registry.h`). The core (`lib/core`), the
aggregate library, and all callers (OCaml API, Go server, apps) stay
unchanged when a driver is added.

Existing drivers:

| Directory | Registered name | Constructor | Target |
|---|---|---|---|
| `lib/drivers/kasa/` | `"kasa"` | `kasa_connector_new` | `apollo_kasa` |
| `lib/drivers/debug/` | `"debug"` | `debug_connector_new` | `apollo_debug` |

## Driver contract

A driver must provide all of the following.

### 1. A constructor returning a fully populated vtable

```c
#include "apollo/light.h"

apollo_connector_t *<name>_connector_new(void);
```

The constructor allocates an `apollo_connector_t` and fills in every
function pointer below. No field may be left unset.

| Function | Signature | Contract |
|---|---|---|
| `send_command` | `int (*)(const char *host, int port, const char *cmd, char *response, int max_len)` | Send the command built by a `build_*` function to `host:port`; write any reply into `response` (bounded by `max_len`). Return `< 0` on failure, `>= 0` on success. |
| `build_on` | `int (*)(char *buf, int max_len, int on)` | Serialize an on/off command (`on != 0` = on) into `buf`. Return `< 0` on failure. |
| `build_brightness` | `int (*)(char *buf, int max_len, int brightness)` | Serialize a brightness command (0–100) into `buf`. Return `< 0` on failure. |
| `build_hsv` | `int (*)(char *buf, int max_len, int hue, int sat, int val)` | Serialize an HSV command into `buf`. Return `< 0` on failure. |
| `build_color_temp` | `int (*)(char *buf, int max_len, int temp)` | Serialize a colour-temperature command into `buf`. Return `< 0` on failure. |

All `build_*` functions must write at most `max_len` bytes (including the
terminating NUL) into `buf`, and return `0` (or another non-negative value)
on success.

### 2. Self-registration under a stable name

At load time the driver registers its constructor under a stable name —
the name callers pass to `apollo_create_connector(name)`:

```c
#include "apollo/registry.h"

__attribute__((constructor)) static void <name>_register(void) {
  apollo_register_connector("<name>", <name>_connector_new);
}
```

Registration relies on the aggregate `apollo` library linking every
driver (`CMakeLists.txt` links `apollo_<name>` into `apollo`), which is
what pulls the constructor into the process. The registered name is part
of the public contract (Sun `@device` driver strings, server config):
never rename an existing one.

### 3. Failure propagation

- If any `build_*` function returns `< 0`, the core (`lib/core/src/light.c`)
  returns `APOLLO_ERR_SEND` to the caller **without** calling
  `send_command`, and the status enum is unchanged for compatibility.
- If `send_command` returns `< 0`, the core likewise returns
  `APOLLO_ERR_SEND`.

Drivers must therefore use a negative return to signal "could not build /
could not send this command" instead of sending a placeholder command.

## Adding a driver

New hardware = a new driver directory; the core and callers do not change.

1. Create `lib/drivers/<name>/` with:
   - `include/apollo/<name>.h` — declares `<name>_connector_new(void)`.
   - `src/<name>.c` — implements the five vtable functions, the
     constructor, and the `__attribute__((constructor))` registration.
   - `CMakeLists.txt`:

     ```cmake
     add_library(apollo_<name> SHARED src/<name>.c)
     target_include_directories(apollo_<name> PUBLIC include)
     target_link_libraries(apollo_<name> PRIVATE apollo_core)
     ```

2. Wire it into the build: add `add_subdirectory(lib/drivers/<name>)` to
   the root `CMakeLists.txt` and link `apollo_<name>` into the aggregate
   `apollo` library there. Target names (`apollo_core`, `apollo_kasa`,
   `apollo_debug`, `apollo`) stay stable.
3. Verify without hardware, e.g. with the debug driver in automated
   checks — no physical bulb may be required:

   ```bash
   rm -rf build && cmake -B build && cmake --build build
   ```
