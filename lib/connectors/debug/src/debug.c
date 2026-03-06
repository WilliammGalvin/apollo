#include "apollo/debug.h"
#include "apollo/registry.h"
#include <stdio.h>
#include <stdlib.h>

static int debug_send_command(const char *host, int port, const char *cmd,
                              char *response, int max_len) {
  printf("[DEBUG] %s:%d -> %s\n", host, port, cmd);
  snprintf(response, max_len, "ok");
  return 0;
}

static int debug_build_on(char *buf, int max_len, int on) {
  snprintf(buf, max_len, on ? "light on" : "light off");
  return 0;
}

static int debug_build_brightness(char *buf, int max_len, int brightness) {
  snprintf(buf, max_len, "brightness %d", brightness);
  return 0;
}

static int debug_build_hsv(char *buf, int max_len, int hue, int sat, int val) {
  snprintf(buf, max_len, "hsv %d %d %d", hue, sat, val);
  return 0;
}

static int debug_build_color_temp(char *buf, int max_len, int temp) {
  snprintf(buf, max_len, "temp %d", temp);
  return 0;
}

apollo_connector_t *debug_connector_new(void) {
  apollo_connector_t *c = malloc(sizeof(apollo_connector_t));
  c->send_command = debug_send_command;
  c->build_on = debug_build_on;
  c->build_brightness = debug_build_brightness;
  c->build_hsv = debug_build_hsv;
  c->build_color_temp = debug_build_color_temp;
  return c;
}

__attribute__((constructor)) static void debug_register(void) {
  apollo_register_connector("debug", debug_connector_new);
}
