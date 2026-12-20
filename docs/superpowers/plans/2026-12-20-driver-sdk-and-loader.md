# Driver SDK and Loader Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ship the versioned plugin ABI (SDK headers + descriptor), migrate bundled drivers onto it, add the dlopen loader and probe helper, parse `driver.sun` manifests, and make the checker capability-aware — ending with `apollo plugins list/verify` working against a fake external plugin.

**Architecture:** The C core gains an opaque registry instance API and a descriptor-based plugin ABI (capability table + nullable `discover`); drivers export `apollo_driver_entry`. The probe is a separate C executable spawned per plugin. In OCaml, a new `sun_plugins` library parses manifests over the existing lexer (line-oriented directives, no Menhir scene grammar) and feeds a context record into a context-taking `Sun_check.check_program`. The interpreter binary is renamed `sun` → `apollo` with `run`/`plugins` subcommands preserving today's scene behaviour.

**Tech Stack:** C11, C++ (bundled drivers), OCaml + Menhir/Sedlex, CMake/CTest, ctypes

**Spec:** `docs/superpowers/specs/2026-12-20-apollo-driver-platform-design.md` (§4–§6, §8–§9, §12 phases 0/2/3)

**Depends on:** `2026-12-20-repo-simplification.md` (may run in parallel; no shared files except Makefile/CI which this plan does not touch)

## Global Constraints

- ABI: `APOLLO_PLUGIN_ABI_VERSION = 1`; descriptor checked via `struct_size` + `abi_version` before any field beyond those two is trusted.
- Driver names `"kasa"`/`"debug"` never change. Status numerics frozen: `OK=0, ERR_CONNECT=-1, ERR_SEND=-2, ERR_TIMEOUT=-3`; new codes additive only (`ERR_UNSUPPORTED=-4, ERR_INVALID_PLUGIN=-5, ERR_ABI=-6, ERR_INVALID_ARG=-7, ERR_CANCELLED=-8`).
- Capability arg ranges are re-validated by the C core at invoke time even though the checker also validates.
- Plugins are Linux `.so` files loaded with `dlopen(RTLD_NOW|RTLD_LOCAL)`; runtime-loaded plugins are never `dlclose`d.
- No physical bulb in any automated check; probe never calls `send_command`.
- Error messages from the probe are structured (JSON-lines); `verify` human output is derived from them.

## Review Focus

- Descriptor/manifest disagreement at runtime must refuse the plugin, not crash — pinned by Task 7's mismatch test.
- A plugin whose `create` touches the network violates contract; probe uses a dummy endpoint and asserts no socket connects (fake driver records `create` calls) — pinned by Task 6.
- Truncated `build_*` output must fail, not clip silently — pinned by Task 4's buffer tests.
- `send_command` returning `ERR_CONNECT`/`ERR_TIMEOUT` must pass through distinctly, not collapse to `ERR_SEND` — pinned by Task 3.
- Duplicate driver names across plugin dirs: highest precedence wins, shadow reported — pinned by Task 10.

---

## Canonical interfaces (defined here; later plans consume exactly these)

```c
/* apollo/driver.h */
#define APOLLO_PLUGIN_ABI_VERSION 1
typedef enum { APOLLO_OK=0, APOLLO_ERR_CONNECT=-1, APOLLO_ERR_SEND=-2,
  APOLLO_ERR_TIMEOUT=-3, APOLLO_ERR_UNSUPPORTED=-4,
  APOLLO_ERR_INVALID_PLUGIN=-5, APOLLO_ERR_ABI=-6,
  APOLLO_ERR_INVALID_ARG=-7, APOLLO_ERR_CANCELLED=-8 } apollo_status_t;
typedef struct { int32_t integer; } apollo_value_t;
typedef void (*apollo_discovery_sink)(void *user, const char *name,
                                      const char *address, int port);
typedef struct apollo_capability {
  const char *id; int arg_count;
  struct { int min, max; } args[3];
  int settle_ms;
  int (*build)(void *ctx, const apollo_value_t *args, int argc,
               char *buf, int max_len);
} apollo_capability_t;
typedef enum { APOLLO_THREADING_SERIAL=0, APOLLO_THREADING_PER_DEVICE=1,
  APOLLO_THREADING_PARALLEL=2 } apollo_threading_t;
typedef struct apollo_connector {
  void *ctx; void (*destroy)(void *ctx);
  int (*send_command)(void *ctx, const char *cmd, char *response, int max_len);
} apollo_connector_t;
typedef struct apollo_plugin_descriptor {
  uint32_t abi_version; uint32_t struct_size;
  const char *name; const char *endpoint_kind; int default_port;
  int threading; /* apollo_threading_t */
  const apollo_capability_t *capabilities; size_t capability_count;
  apollo_connector_t *(*create)(const char *address, int port);
  int (*discover)(apollo_discovery_sink sink, void *user); /* may be NULL */
} apollo_plugin_descriptor_t;
/* each plugin exports: const apollo_plugin_descriptor_t *apollo_driver_entry(void); */

/* apollo/registry.h */
typedef struct apollo_registry apollo_registry_t;
apollo_registry_t *apollo_registry_new(void);
void apollo_registry_free(apollo_registry_t *r);        /* never dlcloses */
apollo_status_t apollo_registry_load_plugin(apollo_registry_t *r, const char *so_path);
apollo_status_t apollo_registry_load_directory(apollo_registry_t *r, const char *dir);
const apollo_plugin_descriptor_t *apollo_registry_find_driver(apollo_registry_t *r, const char *name);
size_t apollo_registry_driver_count(apollo_registry_t *r);
typedef struct apollo_device apollo_device_t;
apollo_device_t *apollo_device_open(apollo_registry_t *r, const char *driver,
    const char *address, int port, int settle_ms, apollo_status_t *status);
apollo_status_t apollo_device_invoke(apollo_device_t *d, const char *capability,
    const apollo_value_t *args, int argc);
apollo_status_t apollo_device_discover(apollo_registry_t *r, const char *driver,
    apollo_discovery_sink sink, void *user);
void apollo_device_close(apollo_device_t *d);
```

```ocaml
(* Sun_check — context-taking checker *)
type capability = { id : string; args : (int * int) list; settle_ms : int }
type driver_info = { name : string; endpoint_kind : string;
  default_port : int option; capabilities : capability list }
type device_info = { name : string; driver : string;
  address : string option; port : int option; settle_ms : int }
type context = { drivers : driver_info list; devices : device_info list }
val check_program : context -> Ast.program -> diagnostic list
```

## File Structure

- Create: `lib/core/include/apollo/{apollo.h,driver.h,driver_util.h,scheduler.h}` (scheduler.h is a stub declaration only; full scheduler is the scheduler plan), `lib/core/src/{device.c,loader.c}`, `tools/plugin_probe.c`
- Modify: `lib/core/include/apollo/{light.h,registry.h}` (superseded by driver.h/registry.h), `lib/core/src/{light.c,registry.c}`, `lib/core/CMakeLists.txt`, root `CMakeLists.txt`
- Modify: `lib/drivers/{kasa,debug}/src/*` (+ `driver.sun`, `CMakeLists.txt` each)
- Create: `lib/core/test/{test_main.c,fixtures/fake_driver.c,fixtures/CMakeLists.txt}`
- Create: `apps/interpreter/lib/plugins/{sun_plugins.mli,sun_plugins.ml,manifest_parser.ml,dune}` (library `sun_plugins`, deps: `sun_parser sun_lexer sun_check unix`)
- Modify: `apps/interpreter/lib/check/sun_check.{ml,mli}`, `apps/interpreter/lib/parser/{ast.ml,parser.mly,lexer.mll}` (only if manifest parsing needs tokens; prefer lexer reuse), `apps/interpreter/bin/{main.ml,dune}` (binary `apollo`, subcommands `run`/`plugins`)
- Modify: `lib/ocaml/apollo.{ml,mli}` (registry/device API over ctypes)
- Modify: `apps/interpreter/lib/eval/eval.ml` (consume resolved context; temporary inline-device path retained until device-registry plan)

### Task 1: SDK headers and status taxonomy

**Files:**
- Create: `lib/core/include/apollo/driver.h`, `lib/core/include/apollo/apollo.h`
- Test: `lib/core/test/test_main.c` (created here, grown by later tasks)

**Interfaces:**
- Produces: canonical C interfaces above, verbatim.

- [ ] **Step 1: Write the failing test**

```c
#include "apollo/driver.h"
#include <assert.h>
int main(void) {
  assert(APOLLO_PLUGIN_ABI_VERSION == 1);
  assert(APOLLO_ERR_UNSUPPORTED == -4 && APOLLO_ERR_ABI == -6);
  apollo_plugin_descriptor_t d = {0};
  assert(d.discover == NULL);
  return 0;
}
```

- [ ] **Step 2: Run it**

Run: `cc -Ilib/core/include lib/core/test/test_main.c -o /tmp/opencode/t1 && /tmp/opencode/t1`
Expected: FAIL — `apollo/driver.h: No such file or directory`.

- [ ] **Step 3: Create the headers**

Write `driver.h` exactly as the canonical block (with `#pragma once`, `extern "C"` guards, `<stddef.h>`/`<stdint.h>`), and `apollo.h` including `driver.h` + `registry.h`.

- [ ] **Step 4: Run it**

Run: Step 2 command.
Expected: exit 0.

- [ ] **Step 5: Commit**

```bash
git add lib/core/include/apollo/driver.h lib/core/include/apollo/apollo.h lib/core/test/test_main.c
git commit -m "add plugin SDK header (ABI v1)"
```

### Task 2: Registry instances and the dlopen loader

**Files:**
- Modify: `lib/core/include/apollo/registry.h`, `lib/core/src/registry.c`
- Create: `lib/core/src/loader.c`
- Test: `lib/core/test/test_main.c`, `lib/core/test/fixtures/fake_driver.c`

**Interfaces:**
- Consumes: Task 1 descriptor.
- Produces: `apollo_registry_*` functions above; `loader.c` internal `apollo_load_plugin_file(registry, path)` used by `load_plugin`/`load_directory`.

- [ ] **Step 1: Write the failing test**

```c
/* in test_main.c main(), after Task 1 asserts */
apollo_registry_t *r = apollo_registry_new();
assert(r != NULL);
assert(apollo_registry_load_plugin(r, "build/test-fixtures/libapollo_fakeplug.so") == APOLLO_OK);
const apollo_plugin_descriptor_t *d = apollo_registry_find_driver(r, "fakeplug");
assert(d != NULL && d->capability_count == 1);
assert(d->capabilities[0].id && strcmp(d->capabilities[0].id, "power") == 0);
assert(apollo_registry_load_plugin(r, "/nonexistent.so") == APOLLO_ERR_INVALID_PLUGIN);
```

- [ ] **Step 2: Run it**

Run: `cmake -B build -DAPOLLO_BUILD_TESTS=ON && cmake --build build && ctest --test-dir build -R apollo_core_tests`
Expected: FAIL — undefined `apollo_registry_new` (link error).

- [ ] **Step 3: Implement registry + loader**

Loader: `dlopen(path, RTLD_NOW|RTLD_LOCAL)` → NULL ⇒ `ERR_INVALID_PLUGIN`; `dlsym("apollo_driver_entry")` missing ⇒ same; call it; check `abi_version == APOLLO_PLUGIN_ABI_VERSION` and `struct_size >= sizeof(...)` minimal fields *before* trusting `name`/capabilities; NULL `name`/`create` ⇒ invalid; duplicate name ⇒ first wins, return `ERR_INVALID_PLUGIN` for the second load (caller decides reporting). Registry stores `{name, descriptor, dlopen handle}`; `free` releases the array only. `load_directory` iterates `*.so` entries sorted by filename.

- [ ] **Step 4: Run it**

Run: Step 2 command.
Expected: PASS (fakeplug fixture builds via its own CMake target into `build/test-fixtures/`).

- [ ] **Step 5: Commit**

```bash
git add lib/core lib/core/CMakeLists.txt CMakeLists.txt
git commit -m "registry instances and dlopen plugin loader"
```

### Task 3: Device lifecycle and capability invoke

**Files:**
- Create: `lib/core/src/device.c`
- Modify: `lib/core/include/apollo/registry.h` (device API above)
- Test: `lib/core/test/test_main.c`, `lib/core/test/fixtures/fake_driver.c`

**Interfaces:**
- Produces: `apollo_device_open/invoke/close/discover` above. `invoke`: find capability (−4 if absent), check `argc` and each arg within `args[i].min..max` (−7), call `build` into a 512-byte buffer (<0 ⇒ −2), call connector `send_command` with a 4096-byte response buffer, pass through its negative status verbatim. `open`: NULL driver ⇒ NULL + `*status = ERR_UNSUPPORTED`; `create` NULL ⇒ NULL + `ERR_INVALID_PLUGIN`; port 0 ⇒ descriptor `default_port`.

- [ ] **Step 1: Write the failing test**

```c
apollo_status_t st;
apollo_device_t *dev = apollo_device_open(r, "fakeplug", "ignored", 0, 0, &st);
assert(dev != NULL && st == APOLLO_OK);
apollo_value_t on = {1};
assert(apollo_device_invoke(dev, "power", &on, 1) == APOLLO_OK);
apollo_value_t bad = {7};
assert(apollo_device_invoke(dev, "power", &bad, 1) == APOLLO_ERR_INVALID_ARG);
assert(apollo_device_invoke(dev, "brightness", &on, 1) == APOLLO_ERR_UNSUPPORTED);
apollo_device_close(dev);
```

- [ ] **Step 2: Run it**

Run: `cmake --build build && ctest --test-dir build -R apollo_core_tests`
Expected: FAIL — undefined `apollo_device_open`.

- [ ] **Step 3: Implement `device.c`**

Fake fixture driver: `power` capability (arg 0–1, settle 0), `build` writes `on`/`off`, `send_command` records the command into a global buffer the test reads via an exported `fake_last_command()` — never any network.

- [ ] **Step 4: Run it**

Run: Step 2 command.
Expected: PASS, including distinct pass-through: add a fixture capability whose `send_command` returns `APOLLO_ERR_TIMEOUT` and assert invoke returns −3, not −2.

- [ ] **Step 5: Commit**

```bash
git commit -m "device lifecycle and capability invoke with core validation"
```

### Task 4: `driver_util.h` bounded buffer and transport helpers

**Files:**
- Create: `lib/core/include/apollo/driver_util.h`
- Test: `lib/core/test/test_main.c`

**Interfaces:**
- Produces: header-only `static inline` helpers: `apollo_buf_t` + `apollo_buf_init/puts/printf` (return <0 on truncation, buffer always NUL-terminated when max>0), `apollo_tcp_connect(host, port, timeout_ms) -> int fd or -1` (getaddrinfo, checked), `apollo_send_all(fd, buf, len)`, `apollo_recv_exact(fd, buf, len)`, `apollo_send_length_prefixed(fd, buf, len)` / `apollo_recv_length_prefixed(fd, buf, max, *out_len)` (uint32 network order).

- [ ] **Step 1: Write the failing test**

```c
char buf[4]; apollo_buf_t b; apollo_buf_init(&b, buf, sizeof buf);
assert(apollo_buf_puts(&b, "toolong") < 0);
assert(buf[sizeof buf - 1] == '\0');
int sv[2]; assert(socketpair(AF_UNIX, SOCK_STREAM, 0, sv) == 0);
assert(apollo_send_all(sv[0], "abcd", 4) == 0);
char got[5] = {0}; assert(apollo_recv_exact(sv[1], got, 4) == 0);
assert(strcmp(got, "abcd") == 0);
```

- [ ] **Step 2: Run it**

Run: Step 1 of Task 3 (build + ctest).
Expected: FAIL — `apollo_buf_t` undefined.

- [ ] **Step 3: Implement the header**

POSIX sockets only (`<sys/socket.h>`, `<netdb.h>`); `send_all` loops on partial sends and EINTR; `recv_exact` loops/`MSG_WAITALL` equivalent.

- [ ] **Step 4: Run it**

Run: `cmake --build build && ctest --test-dir build -R apollo_core_tests`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git commit -m "add driver_util.h buffer and transport helpers"
```

### Task 5: Migrate the debug driver to the descriptor ABI

**Files:**
- Modify: `lib/drivers/debug/src/debug.c`, `lib/drivers/debug/include/apollo/debug.h`, `lib/drivers/debug/CMakeLists.txt`
- Create: `lib/drivers/debug/driver.sun`

**Interfaces:**
- Produces: `libapollo_debug.so` exporting `apollo_driver_entry`; capabilities `power/brightness/hsv/color_temp` with the spec's ranges and settle 0; `send_command` prints `[DEBUG] addr -> cmd`, writes `ok`, returns 0; `discover` returns one simulated candidate (`simulated-device`, address `127.0.0.1`, port 9999).

- [ ] **Step 1: Write the failing test**

```c
/* Task 3 harness, in test_main.c */
assert(apollo_registry_load_plugin(r2, "build/lib/drivers/debug/libapollo_debug.so") == APOLLO_OK);
```

- [ ] **Step 2: Run it**

Run: `cmake --build build && ctest --test-dir build -R apollo_core_tests`
Expected: FAIL — no such file/symbol yet.

- [ ] **Step 3: Rewrite debug.c against driver.h**

One file, static descriptor, `create` ignores address/port. `driver.sun` matches the descriptor field-for-field (including `@threading parallel`).

- [ ] **Step 4: Run it**

Run: Step 2 command.
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git commit -m "debug driver migrated to descriptor ABI"
```

### Task 6: Probe helper executable

**Files:**
- Create: `tools/plugin_probe.c`, `tools/CMakeLists.txt`
- Modify: root `CMakeLists.txt` (add_subdirectory tools; executable `apollo-plugin-probe`)
- Test: `lib/core/test/test_main.c` (fork/exec helper on fakeplug + a deliberately broken fixture)

**Interfaces:**
- Consumes: registry API (Task 2) + manifest path argument.
- Produces: `apollo-plugin-probe <plugin.so> <manifest.json>` — the CLI writes a JSON rendering of the parsed manifest (`name`, `capabilities:[{id,args,settle_ms}]`, `threading`, `endpoint_kind`, `default_port`) to a temp file; helper prints one JSON line: `{"valid":bool,"errors":[...],"probed_capabilities":[...]}`; exit 0 valid / 1 invalid / 2 usage. Probe: load, compare descriptor to JSON (name, caps set incl. ranges+settle, threading, endpoint, default port), `create("probe",0)`, call each `build` with midpoint args into a canary-guarded 512-byte buffer, assert return ≥0 and canary intact, `destroy`. Never calls `send_command`.

- [ ] **Step 1: Write the failing test**

```sh
build/tools/apollo-plugin-probe build/test-fixtures/libapollo_fakeplug.so /tmp/opencode/fake.json
# expect exit 0 and "valid":true for matching JSON; exit 1 for a settle mismatch
```

- [ ] **Step 2: Run it**

Run: the command above.
Expected: FAIL — binary does not exist.

- [ ] **Step 3: Implement `plugin_probe.c`**

Keep it dependency-free beyond `libapollo` core + `dlfcn` (link `apollo_core` and `${CMAKE_DL_LIBS}`). JSON parsing: minimal field extraction is acceptable *inside this internal tool* only because the CLI generates the JSON; document that assumption in a comment.

- [ ] **Step 4: Run it**

Run: Step 1 commands (matching → 0, mismatch → 1 with the differing field named).
Expected: PASS both.

- [ ] **Step 5: Commit**

```bash
git commit -m "add apollo-plugin-probe helper executable"
```

### Task 7: Migrate the Kasa driver onto driver_util

**Files:**
- Modify: `lib/drivers/kasa/src/{kasa.c,crypto.c,transport.c}` (merge transport into `kasa.c` using `driver_util.h`; keep `crypto.c` separate), `lib/drivers/kasa/include/apollo/kasa.h`, `lib/drivers/kasa/CMakeLists.txt`
- Create: `lib/drivers/kasa/driver.sun`

**Interfaces:**
- Produces: `libapollo_kasa.so` descriptor: name `kasa`, endpoint `tcp-host`, default port 9999, threading `per-device`, capabilities power/brightness/hsv/color_temp with ranges per spec §6.3 and settle 0 until measured on hardware (do not invent numbers).

- [ ] **Step 1: Write the failing test**

```c
/* probe-style load in test_main.c: build functions called, send never invoked */
const apollo_plugin_descriptor_t *k = apollo_registry_find_driver(r3, "kasa");
assert(k && k->default_port == 9999);
```

- [ ] **Step 2: Run it**

Run: build + ctest.
Expected: FAIL until descriptor exists.

- [ ] **Step 3: Rewrite kasa.c**

`build_*` use `apollo_buf_*` and return its negative on truncation; transport uses `apollo_tcp_connect` (checked getaddrinfo — fixes unchecked `inet_pton`), `apollo_send_length_prefixed`, `apollo_recv_length_prefixed`; map socket timeouts to `APOLLO_ERR_TIMEOUT`, connect failure to `APOLLO_ERR_CONNECT`, other send failures to `APOLLO_ERR_SEND`.

- [ ] **Step 4: Run it**

Run: build + ctest + `apollo-plugin-probe` against the built kasa `.so` with its manifest JSON.
Expected: PASS, probe valid, no network traffic (probe never sends).

- [ ] **Step 5: Commit**

```bash
git commit -m "kasa driver migrated to descriptor ABI using driver_util"
```

### Task 8: Manifest parser and plugin discovery library

**Files:**
- Create: `apps/interpreter/lib/plugins/{sun_plugins.mli,sun_plugins.ml,manifest_parser.ml,dune}`
- Test: `apps/interpreter/test/test_sun_plugins.ml` (+ dune stanza)

**Interfaces:**
- Produces (in `Sun_plugins`):
```ocaml
type threading = Serial | Per_device | Parallel
type capability = Sun_check.capability
type plugin = { info : Sun_check.driver_info; folder : string;
                plugin_path : string; errors : string list }
val parse_manifest : string -> (plugin_manifest, string list) result
val discover : string list -> plugin list * (string * string) list
(* dirs in precedence order; partial context + collected (folder,error) *)
val to_context : plugin list -> Sun_check.context (* valid plugins only *)
```
`manifest_parser.ml` tokenizes via `Sun_lexer` and parses line-oriented directives: `@driver IDENT`, `@plugin STRING`, `@abi INT`, `@endpoint IDENT`, `@default-port INT`, `@threading IDENT`, `@capability IDENT [INT INT]... [settle DURATION]`. Errors accumulate with file:line:col.

- [ ] **Step 1: Write the failing test**

```ocaml
let good = {|@driver kasa
@plugin "libapollo_kasa.so"
@abi 1
@endpoint tcp-host
@default-port 9999
@threading per-device
@capability brightness 0 100 settle 100ms
|} in
check "manifest parses" (match Sun_plugins.parse_manifest good with
  | Ok _ -> true | Error _ -> false)
```

- [ ] **Step 2: Run it**

Run: `cd apps/interpreter && dune test test_sun_plugins.exe`
Expected: FAIL — module does not exist.

- [ ] **Step 3: Implement parser + discovery**

Discovery: list subdirs sorted by name per dir, parse each `driver.sun`, enforce folder-name == `@driver`, `@plugin` basename inside folder, duplicate names → first (highest precedence) wins and a `(folder, "shadowed by …")` error entry is recorded. Invalid folders appear in the error list, never in `to_context`.

- [ ] **Step 4: Run it**

Run: Step 2 command + full `dune test`.
Expected: PASS (new + existing).

- [ ] **Step 5: Commit**

```bash
git commit -m "sun_plugins: manifest parser and discovery"
```

### Task 9: Capability-aware checker context

**Files:**
- Modify: `apps/interpreter/lib/check/sun_check.{ml,mli}`
- Modify call sites: `apps/interpreter/bin/main.ml`, `apps/lsp/lib/server.ml`
- Test: `apps/interpreter/test/test_sun_check.ml` (existing cases get an explicit test context), `apps/lsp/test/test_lsp.ml`

**Interfaces:**
- Produces: `Sun_check.context/driver_info/device_info/capability` and `check_program : context -> Ast.program -> diagnostic list` exactly as canonical above. Old `known_drivers` deleted. Verb→capability mapping: `on/off→power`, `brightness→brightness`, `hsv→hsv`, `temp→color_temp`; missing capability ⇒ error naming driver+verb; numeric args validated against the *driver's* ranges (falling back to spec ranges when driver unknown — still an unknown-driver error).

- [ ] **Step 1: Write the failing test**

```ocaml
let ctx = { Sun_check.drivers = [ { name="plugdrv"; endpoint_kind="tcp-host";
  default_port=Some 9999; capabilities=[{id="power"; args=[(0,1)]; settle_ms=0}] } ];
  devices = [] } in
check "temp on power-only driver is an error"
  (has_error ctx "brightness" ~substr:"does not support")
```

- [ ] **Step 2: Run it**

Run: `cd apps/interpreter && dune test test_sun_check.exe`
Expected: FAIL — `check_program` arity/context missing.

- [ ] **Step 3: Implement**

In `check_program`, build a name→driver_info map from context; replace the `List.mem d.connector known_drivers` test; add per-verb capability checks in the statement walk. Update `main.ml`/`server.ml` call sites to pass an (initially empty-drivers) context so the tree stays green; Task 10 wires real discovery.

- [ ] **Step 4: Run it**

Run: `dune test` in both apps.
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git commit -m "checker takes driver context; capability-aware verb checks"
```

### Task 10: OCaml binding redesign and `apollo plugins` CLI

**Files:**
- Modify: `lib/ocaml/apollo.{ml,mli}`
- Modify: `apps/interpreter/bin/main.ml`, `apps/interpreter/bin/dune` (`public_name apollo`)
- Modify: `apps/interpreter/lib/eval/eval.ml` (temporary: resolve inline devices through new binding; registry-device form lands in the next plan)
- Test: `apps/interpreter/test/test_apollo.ml`, new `test_apollo_cli.ml`

**Interfaces:**
- Produces in `Apollo`:
```ocaml
type registry
val registry_new : unit -> registry
val load_plugin : registry -> string -> (unit, string) result
val load_directory : registry -> string -> (unit, string) result
type driver_descriptor = { d_name : string; d_endpoint_kind : string;
  d_default_port : int option; d_threading : string;
  d_capabilities : (string * (int * int) list * int) list }
val driver_info : registry -> string -> driver_descriptor option
(* descriptor as seen by the C core; the CLI compares it against the parsed
   manifest at runtime (spec §9) — lib/ocaml must not depend on sun_check *)
type device
val open_device : registry -> driver:string -> address:string option ->
  port:int option -> settle_ms:int -> (device, string) result
val invoke : device -> capability:string -> int list -> (unit, string) result
val on/off/brightness/hsv/color_temp : device -> ... (* typed wrappers over invoke *)
val discover : registry -> string -> (discovered list, string) result
```
CLI: `apollo run <file.sun>` (today's behaviour, context from discovery), `apollo plugins list [--json]` (valid + invalid with errors), `apollo plugins verify [--json] [name]` (static checks in OCaml; per-plugin probe via helper located by `APOLLO_PLUGIN_PROBE` env or exe-relative `../libexec/apollo/apollo-plugin-probe`). Usage errors exit 2; verify failures exit 1.

- [ ] **Step 1: Write the failing test**

```ocaml
(* test_apollo_cli.ml: run built binary against fixture plugin dir *)
check "transition: sun binary gone, apollo exists" (Sys.file_exists apollo_bin);
check "plugins list shows fakeplug" (output_contains "fakeplug")
```

- [ ] **Step 2: Run it**

Run: `cd apps/interpreter && dune test test_apollo_cli.exe`
Expected: FAIL — binary still named `sun`, no `plugins` subcommand.

- [ ] **Step 3: Implement**

Rewrite ctypes structs for the new C types; delete `create_connector`/`init` host/port API. `main.ml` dispatches on argv[1]. Probe invocation: write manifest JSON to temp file, `Unix` fork/exec helper with 5s timeout, parse one JSON line (hand-rolled minimal extraction is acceptable for *our own* helper's fixed schema; note it).

- [ ] **Step 4: Run it**

Run: `make test` equivalent (`dune test` in interpreter + lsp, ctest).
Expected: PASS; `dune exec bin/main.exe -- run examples/finite.sun` still works with the debug driver.

- [ ] **Step 5: Commit**

```bash
git commit -m "OCaml binding on device API; apollo CLI with plugins list/verify"
```
