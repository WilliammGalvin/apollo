#include "apollo/driver.h"
#include "apollo/driver_util.h"
#include "apollo/registry.h"
#include <assert.h>
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/types.h>

const char *fake_last_command(void);

static void disc_sink(void *user, const char *name, const char *address, int port) {
  char (*out)[3][64] = user;
  snprintf((*out)[0], 64, "%s", name);
  snprintf((*out)[1], 64, "%s", address);
  /* port packed into third slot as text */
  snprintf((*out)[2], 64, "%d", port);
}

int main(void) {
  assert(APOLLO_PLUGIN_ABI_VERSION == 1);
  assert(APOLLO_ERR_UNSUPPORTED == -4 && APOLLO_ERR_ABI == -6);
  apollo_plugin_descriptor_t d0 = {0};
  assert(d0.discover == NULL);

  apollo_registry_t *r = apollo_registry_new();
  assert(r != NULL);
  assert(apollo_registry_load_plugin(r, "build/test-fixtures/libapollo_fakeplug.so") == APOLLO_OK);
  const apollo_plugin_descriptor_t *d = apollo_registry_find_driver(r, "fakeplug");
  assert(d != NULL && d->capability_count >= 1);
  assert(d->capabilities[0].id && strcmp(d->capabilities[0].id, "power") == 0);
  assert(apollo_registry_load_plugin(r, "/nonexistent.so") == APOLLO_ERR_INVALID_PLUGIN);

  apollo_status_t st;
  apollo_device_t *dev = apollo_device_open(r, "fakeplug", "ignored", 0, 0, &st);
  assert(dev != NULL && st == APOLLO_OK);
  apollo_value_t on = {1};
  assert(apollo_device_invoke(dev, "power", &on, 1) == APOLLO_OK);
  /* fake driver recorded the command; read it via the plugin's own export */
  void *fh = dlopen("build/test-fixtures/libapollo_fakeplug.so", RTLD_NOW);
  assert(fh != NULL);
  const char *(*fake_last)(void) = (const char *(*)(void))dlsym(fh, "fake_last_command");
  assert(fake_last && strcmp(fake_last(), "on") == 0);
  apollo_value_t bad = {7};
  assert(apollo_device_invoke(dev, "power", &bad, 1) == APOLLO_ERR_INVALID_ARG);
  assert(apollo_device_invoke(dev, "brightness", &on, 1) == APOLLO_ERR_UNSUPPORTED);
  assert(apollo_device_invoke(dev, "flaky", &on, 1) == APOLLO_ERR_TIMEOUT);
  /* NULL args with argc > 0 and negative argc are rejected, not crashed */
  assert(apollo_device_invoke(dev, "power", NULL, 1) == APOLLO_ERR_INVALID_ARG);
  assert(apollo_device_invoke(dev, "power", &on, -1) == APOLLO_ERR_INVALID_ARG);
  /* negative device settle is rejected at open */
  apollo_device_t *neg = apollo_device_open(r, "fakeplug", "x", 0, -1, &st);
  assert(neg == NULL && st == APOLLO_ERR_INVALID_ARG);
  apollo_device_t *nope = apollo_device_open(r, "nosuchdriver", "x", 0, 0, &st);
  assert(nope == NULL && st == APOLLO_ERR_UNSUPPORTED);
  apollo_device_close(dev);
  apollo_registry_free(r);

  {
    apollo_registry_t *r2 = apollo_registry_new();
    assert(apollo_registry_load_plugin(r2, "build/lib/drivers/debug/libapollo_debug.so") == APOLLO_OK);
    const apollo_plugin_descriptor_t *dd = apollo_registry_find_driver(r2, "debug");
    assert(dd && dd->capability_count == 4);
    assert(strcmp(dd->endpoint_kind, "none") == 0 && dd->default_port == 0);
    char disc[3][64] = {{0}};
    assert(apollo_device_discover(r2, "debug", disc_sink, &disc) == APOLLO_OK);
    assert(strcmp(disc[0], "simulated-device") == 0);
    assert(strcmp(disc[1], "127.0.0.1") == 0);
    apollo_registry_free(r2);
  }
  {
    apollo_registry_t *r3 = apollo_registry_new();
    assert(apollo_registry_load_plugin(r3, "build/lib/drivers/kasa/libapollo_kasa.so") == APOLLO_OK);
    const apollo_plugin_descriptor_t *k = apollo_registry_find_driver(r3, "kasa");
    assert(k && k->default_port == 9999);
    apollo_registry_free(r3);
  }
  {
    /* simulated_plug: power-only proof driver, writes to $SIMPLUG_LOG */
    const char *log_path = "build/simplug-test.log";
    remove(log_path);
    setenv("SIMPLUG_LOG", log_path, 1);
    apollo_registry_t *r4 = apollo_registry_new();
    assert(apollo_registry_load_plugin(r4, "build/lib/drivers/simulated_plug/libapollo_simulated_plug.so") == APOLLO_OK);
    const apollo_plugin_descriptor_t *sp = apollo_registry_find_driver(r4, "simulated_plug");
    assert(sp && sp->capability_count == 1);
    assert(strcmp(sp->endpoint_kind, "none") == 0 && sp->default_port == 0);
    assert(strcmp(sp->capabilities[0].id, "power") == 0);
    apollo_status_t st4;
    apollo_device_t *plug = apollo_device_open(r4, "simulated_plug", "", 0, 0, &st4);
    assert(plug != NULL && st4 == APOLLO_OK);
    apollo_value_t pv = {1};
    assert(apollo_device_invoke(plug, "power", &pv, 1) == APOLLO_OK);
    pv.integer = 0;
    assert(apollo_device_invoke(plug, "power", &pv, 1) == APOLLO_OK);
    /* light verb on a power-only device is refused by the core */
    assert(apollo_device_invoke(plug, "brightness", &pv, 1) == APOLLO_ERR_UNSUPPORTED);
    apollo_device_close(plug);
    apollo_registry_free(r4);
    unsetenv("SIMPLUG_LOG");
    FILE *lf = fopen(log_path, "r");
    assert(lf != NULL);
    char logbuf[128] = {0};
    size_t nread = fread(logbuf, 1, sizeof logbuf - 1, lf);
    fclose(lf);
    remove(log_path);
    assert(nread > 0 && strstr(logbuf, "power on") != NULL);
    assert(strstr(logbuf, "power off") != NULL);
  }
  {
    char buf[4]; apollo_buf_t b; apollo_buf_init(&b, buf, sizeof buf);
    assert(apollo_buf_puts(&b, "toolong") < 0);
    assert(buf[sizeof buf - 1] == '\0');
    int sv[2]; assert(socketpair(AF_UNIX, SOCK_STREAM, 0, sv) == 0);
    assert(apollo_send_all(sv[0], "abcd", 4) == 0);
    char got[5] = {0}; assert(apollo_recv_exact(sv[1], got, 4) == 0);
    assert(strcmp(got, "abcd") == 0);
    assert(apollo_send_length_prefixed(sv[0], "xy", 2) == 0);
    char lp[8] = {0}; int lp_len = 0;
    assert(apollo_recv_length_prefixed(sv[1], lp, sizeof lp, &lp_len) == 0);
    assert(lp_len == 2 && strcmp(lp, "xy") == 0);
    close(sv[0]); close(sv[1]);
    /* oversize peer length (>= 2^31) is rejected, never wraps negative */
    int sv2[2]; assert(socketpair(AF_UNIX, SOCK_STREAM, 0, sv2) == 0);
    unsigned char hdr[4] = {0xff, 0xff, 0xff, 0xff};
    assert(apollo_send_all(sv2[0], (const char *)hdr, 4) == 0);
    int bad_len = -99;
    assert(apollo_recv_length_prefixed(sv2[1], lp, sizeof lp, &bad_len) < 0);
    assert(bad_len == -99);
    close(sv2[0]); close(sv2[1]);
  }
  {
    /* load_directory reports failure when every .so in the dir is bad */
    const char *dir = "build/badplug-dir";
    mkdir(dir, 0755);
    FILE *bf = fopen("build/badplug-dir/bad.so", "w");
    assert(bf != NULL);
    fputs("not a plugin", bf);
    fclose(bf);
    apollo_registry_t *r5 = apollo_registry_new();
    assert(apollo_registry_load_directory(r5, dir) != APOLLO_OK);
    assert(apollo_registry_driver_count(r5) == 0);
    apollo_registry_free(r5);
    remove("build/badplug-dir/bad.so");
    /* rmdir via system() keeps the test free of extra headers */
    assert(system("rmdir build/badplug-dir") == 0);
  }
  return 0;
}
