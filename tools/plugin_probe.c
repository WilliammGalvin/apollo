/* apollo-plugin-probe <plugin.so> <manifest.json>
 *
 * Internal helper: loads one plugin, compares its descriptor against
 * the manifest JSON the CLI generated, probes every capability build
 * once, and prints one JSON line. Never calls send_command.
 * The JSON parsing here is deliberately minimal field extraction:
 * the only producer of this JSON is our own CLI, with a fixed schema.
 */
#include "apollo/driver.h"
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static char *read_file(const char *path) {
  FILE *f = fopen(path, "rb");
  if (!f) return NULL;
  if (fseek(f, 0, SEEK_END) != 0) { fclose(f); return NULL; }
  long n = ftell(f);
  if (n < 0 || fseek(f, 0, SEEK_SET) != 0) { fclose(f); return NULL; }
  char *buf = malloc((size_t)n + 1);
  if (!buf) { fclose(f); return NULL; }
  if (n > 0 && fread(buf, 1, (size_t)n, f) != (size_t)n) { fclose(f); free(buf); return NULL; }
  buf[n] = '\0';
  fclose(f);
  return buf;
}

static const char *find_key(const char *json, const char *key, const char *from) {
  char pat[64];
  snprintf(pat, sizeof pat, "\"%s\"", key);
  const char *p = strstr(from ? from : json, pat);
  return p;
}

/* Extract a string value for key starting search at `from`. */
static int get_string(const char *key, const char *from, char *out, int out_sz) {
  const char *p = find_key(NULL, key, from);
  if (!p) return -1;
  p = strchr(p, ':');
  if (!p) return -1;
  p++;
  while (*p == ' ' || *p == '\t' || *p == '\n' || *p == '\r') p++;
  if (*p != '"') return -1;
  p++;
  int i = 0;
  while (*p && *p != '"' && i < out_sz - 1) out[i++] = *p++;
  out[i] = '\0';
  if (*p != '"') return -1; /* truncated or unterminated string */
  return 0;
}

static int get_int_after(const char *key, const char *from, int *out) {
  const char *p = find_key(NULL, key, from);
  if (!p) return -1;
  p = strchr(p, ':');
  if (!p) return -1;
  *out = (int)strtol(p + 1, NULL, 10);
  return 0;
}

static int get_int_value_at(const char *p, int *out) {
  char *end;
  long v = strtol(p, &end, 10);
  if (end == p) return -1;
  *out = (int)v;
  return 0;
}

#define MAX_CAPS 32
typedef struct {
  char id[64];
  int arg_count;
  int mins[3], maxs[3];
  int settle_ms;
} expected_cap_t;

static void json_escape_print(const char *s) {
  for (; *s; s++) {
    unsigned char c = (unsigned char)*s;
    if (*s == '"' || *s == '\\') printf("\\%c", *s);
    else if (c < 0x20) printf("\\u%04x", c);
    else putchar(*s);
  }
}

static int threading_from_string(const char *s) {
  if (strcmp(s, "serial") == 0) return 0;
  if (strcmp(s, "per-device") == 0) return 1;
  if (strcmp(s, "parallel") == 0) return 2;
  return -1;
}

int main(int argc, char **argv) {
  if (argc != 3) {
    fprintf(stderr, "usage: apollo-plugin-probe <plugin.so> <manifest.json>\n");
    return 2;
  }
  char *json = read_file(argv[2]);
  if (!json) {
    printf("{\"valid\":false,\"errors\":[\"cannot read manifest json\"],\"probed_capabilities\":[]}\n");
    return 1;
  }
  char errors[16][256];
  int nerrors = 0;
  #define ADD_ERR(...) do { if (nerrors < 16) snprintf(errors[nerrors++], 256, __VA_ARGS__); } while (0)

  char exp_name[128] = "", exp_endpoint[128] = "", exp_threading_s[64] = "";
  int exp_port = 0;
  if (get_string("name", json, exp_name, sizeof exp_name) != 0)
    ADD_ERR("manifest missing/invalid name");
  if (get_string("endpoint_kind", json, exp_endpoint, sizeof exp_endpoint) != 0)
    ADD_ERR("manifest missing/invalid endpoint_kind");
  if (get_string("threading", json, exp_threading_s, sizeof exp_threading_s) != 0)
    ADD_ERR("manifest missing/invalid threading");
  if (get_int_after("default_port", json, &exp_port) != 0)
    ADD_ERR("manifest missing/invalid default_port");
  int exp_threading = threading_from_string(exp_threading_s);
  if (exp_threading < 0) ADD_ERR("manifest unknown threading '%s'", exp_threading_s);

  expected_cap_t exp_caps[MAX_CAPS];
  int exp_count = 0;
  const char *cp = find_key(NULL, "capabilities", json);
  if (cp && exp_count < MAX_CAPS) {
    /* end of the capabilities array: bracket-depth scan from its '[' */
    const char *arr_end = NULL;
    const char *open = strchr(cp, '[');
    if (open) {
      int depth = 0;
      for (const char *p = open; *p; p++) {
        if (*p == '[') depth++;
        else if (*p == ']' && --depth == 0) { arr_end = p; break; }
      }
    }
    const char *cur = cp;
    while (exp_count < MAX_CAPS) {
      const char *idp = find_key(NULL, "id", cur + 10);
      if (!idp) break;
      if (arr_end && idp > arr_end) break;
      expected_cap_t *ec = &exp_caps[exp_count];
      memset(ec, 0, sizeof *ec);
      get_string("id", idp, ec->id, sizeof ec->id);
      get_int_after("settle_ms", idp, &ec->settle_ms);
      const char *ap = find_key(NULL, "args", idp);
      ec->arg_count = 0;
      if (ap) {
        const char *args_open = strchr(ap, '[');
        const char *args_end = NULL;
        if (args_open) {
          int depth = 0;
          for (const char *p = args_open; *p; p++) {
            if (*p == '[') depth++;
            else if (*p == ']' && --depth == 0) { args_end = p; break; }
          }
        }
        if (args_open && args_end) {
          const char *q = args_open + 1;
          while (q < args_end && ec->arg_count < 3) {
            const char *pair = strchr(q, '[');
            if (!pair || pair > args_end) break;
            const char *comma = strchr(pair, ',');
            int mn, mx;
            if (comma && comma < args_end &&
                get_int_value_at(pair + 1, &mn) == 0 &&
                get_int_value_at(comma + 1, &mx) == 0) {
              ec->mins[ec->arg_count] = mn;
              ec->maxs[ec->arg_count] = mx;
              ec->arg_count++;
            }
            q = pair + 1;
          }
        }
      }
      exp_count++;
      cur = idp + 3;
    }
  }

  void *handle = dlopen(argv[1], RTLD_NOW | RTLD_LOCAL);
  const apollo_plugin_descriptor_t *d = NULL;
  char probed[MAX_CAPS][64];
  int probed_count = 0;
  if (!handle) {
    ADD_ERR("dlopen failed: %s", dlerror() ? dlerror() : "unknown");
  } else {
    typedef const apollo_plugin_descriptor_t *(*entry_fn)(void);
    entry_fn entry = (entry_fn)dlsym(handle, "apollo_driver_entry");
    if (!entry) ADD_ERR("missing apollo_driver_entry symbol");
    else {
      d = entry();
      if (!d) ADD_ERR("apollo_driver_entry returned NULL");
      else if (d->abi_version != APOLLO_PLUGIN_ABI_VERSION)
        ADD_ERR("abi_version mismatch: got %u want %d", d->abi_version, APOLLO_PLUGIN_ABI_VERSION);
      else if (d->struct_size < sizeof(apollo_plugin_descriptor_t))
        ADD_ERR("struct_size too small: got %u", d->struct_size);
    }
  }

  if (d && nerrors == 0) {
    if (!d->name || strcmp(d->name, exp_name) != 0)
      ADD_ERR("name mismatch: descriptor '%s' manifest '%s'", d->name ? d->name : "(null)", exp_name);
    if (!d->endpoint_kind || strcmp(d->endpoint_kind, exp_endpoint) != 0)
      ADD_ERR("endpoint_kind mismatch: descriptor '%s' manifest '%s'", d->endpoint_kind ? d->endpoint_kind : "(null)", exp_endpoint);
    if (d->default_port != exp_port)
      ADD_ERR("default_port mismatch: descriptor %d manifest %d", d->default_port, exp_port);
    if (d->threading != exp_threading)
      ADD_ERR("threading mismatch: descriptor %d manifest '%s'", d->threading, exp_threading_s);
    if (d->threading < 0 || d->threading > 2)
      ADD_ERR("descriptor threading value %d out of range", d->threading);
    if ((int)d->capability_count != exp_count)
      ADD_ERR("capability_count mismatch: descriptor %zu manifest %d", d->capability_count, exp_count);
    if (d->capability_count > MAX_CAPS)
      ADD_ERR("descriptor capability_count %zu exceeds probe bound %d", d->capability_count, MAX_CAPS);
    else if (d->capability_count > 0 && !d->capabilities)
      ADD_ERR("descriptor capabilities is NULL with capability_count %zu", d->capability_count);
    for (int i = 0; d->capabilities && d->capability_count <= MAX_CAPS && i < exp_count && i < (int)d->capability_count; i++) {
      const apollo_capability_t *c = &d->capabilities[i];
      expected_cap_t *ec = &exp_caps[i];
      if (!c->id || strcmp(c->id, ec->id) != 0) {
        ADD_ERR("capability %d id mismatch: descriptor '%s' manifest '%s'", i, c->id ? c->id : "(null)", ec->id);
        continue;
      }
      if (c->settle_ms != ec->settle_ms)
        ADD_ERR("capability %s settle_ms mismatch: descriptor %d manifest %d", ec->id, c->settle_ms, ec->settle_ms);
      if (c->arg_count != ec->arg_count)
        ADD_ERR("capability %s arg_count mismatch: descriptor %d manifest %d", ec->id, c->arg_count, ec->arg_count);
      for (int a = 0; a < ec->arg_count && a < c->arg_count; a++)
        if (c->args[a].min != ec->mins[a] || c->args[a].max != ec->maxs[a])
          ADD_ERR("capability %s arg %d range mismatch: descriptor %d-%d manifest %d-%d",
                  ec->id, a, c->args[a].min, c->args[a].max, ec->mins[a], ec->maxs[a]);
    }
    if (!d->create) ADD_ERR("descriptor create is NULL");
    else if (!d->capabilities && d->capability_count > 0) {
      /* already reported above; never dereference NULL */
    } else if (d->capability_count > MAX_CAPS) {
      /* already reported above; never walk past the probe bound */
    } else {
      apollo_connector_t *conn = d->create("probe", 0);
      if (!conn) ADD_ERR("create(probe) returned NULL");
      else {
        for (size_t i = 0; i < d->capability_count && probed_count < MAX_CAPS; i++) {
          const apollo_capability_t *c = &d->capabilities[i];
          if (!c->id || !c->build || c->arg_count < 0 || c->arg_count > 3 ||
              c->settle_ms < 0) {
            ADD_ERR("capability %zu descriptor fields invalid", i);
            continue;
          }
          int ranges_ok = 1;
          for (int a = 0; a < c->arg_count; a++)
            if (c->args[a].min > c->args[a].max) ranges_ok = 0;
          if (!ranges_ok) {
            ADD_ERR("capability %s has an empty arg range", c->id);
            continue;
          }
          apollo_value_t args[3];
          for (int a = 0; a < 3; a++)
            args[a].integer =
                (int)((long long)c->args[a].min +
                      ((long long)c->args[a].max - (long long)c->args[a].min) / 2);
          char bufbuf[512 + 16];
          memset(bufbuf + 512, 0xAA, 16);
          int r = c->build ? c->build(conn->ctx, args, c->arg_count, bufbuf, 512) : -1;
          int canary_ok = 1;
          for (int k = 0; k < 16; k++) if ((unsigned char)bufbuf[512 + k] != 0xAA) canary_ok = 0;
          if (r < 0) ADD_ERR("capability %s build failed with midpoint args", c->id ? c->id : "?");
          else if (!canary_ok) ADD_ERR("capability %s build overran 512-byte buffer", c->id ? c->id : "?");
          else snprintf(probed[probed_count++], 64, "%s", c->id ? c->id : "?");
        }
        if (conn->destroy) conn->destroy(conn->ctx);
        free(conn);
      }
    }
  }

  printf("{\"valid\":%s,\"errors\":[", nerrors == 0 ? "true" : "false");
  for (int i = 0; i < nerrors; i++) {
    if (i) printf(",");
    printf("\"");
    json_escape_print(errors[i]);
    printf("\"");
  }
  printf("],\"probed_capabilities\":[");
  for (int i = 0; i < probed_count; i++) {
    if (i) printf(",");
    printf("\"");
    json_escape_print(probed[i]);
    printf("\"");
  }
  printf("]}\n");
  fflush(stdout);
  free(json);
  return nerrors == 0 ? 0 : 1;
}
