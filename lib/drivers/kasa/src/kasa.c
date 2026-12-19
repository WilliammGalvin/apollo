#include "apollo/kasa.h"
#include "apollo/registry.h"
#include <stdio.h>
#include <stdlib.h>

int kasa_send_command(const char *host, int port, const char *cmd,
                      char *response, int max_len);

static int kasa_build_on(char *buf, int max_len, int on) {
  snprintf(buf, max_len,
           "{\"smartlife.iot.smartbulb.lightingservice\":"
           "{\"transition_light_state\":{\"on_off\":%d}}}",
           on);
  return 0;
}

static int kasa_build_brightness(char *buf, int max_len, int brightness) {
  snprintf(buf, max_len,
           "{\"smartlife.iot.smartbulb.lightingservice\":"
           "{\"transition_light_state\":{\"on_off\":1,\"ignore_default\":1,"
           "\"brightness\":%d}}}",
           brightness);
  return 0;
}

static int kasa_build_hsv(char *buf, int max_len, int hue, int sat, int val) {
  snprintf(buf, max_len,
           "{\"smartlife.iot.smartbulb.lightingservice\":"
           "{\"transition_light_state\":{\"on_off\":1,\"ignore_default\":1,"
           "\"color_temp\":0,\"hue\":%d,\"saturation\":%d,\"brightness\":%d}}}",
           hue, sat, val);
  return 0;
}

static int kasa_build_color_temp(char *buf, int max_len, int temp) {
  snprintf(buf, max_len,
           "{\"smartlife.iot.smartbulb.lightingservice\":"
           "{\"transition_light_state\":{\"on_off\":1,\"ignore_default\":1,"
           "\"color_temp\":%d,\"hue\":0,\"saturation\":0}}}",
           temp);
  return 0;
}

apollo_connector_t *kasa_connector_new(void) {
  apollo_connector_t *c = malloc(sizeof(apollo_connector_t));
  c->send_command = kasa_send_command;
  c->build_on = kasa_build_on;
  c->build_brightness = kasa_build_brightness;
  c->build_hsv = kasa_build_hsv;
  c->build_color_temp = kasa_build_color_temp;
  return c;
}

__attribute__((constructor)) static void kasa_register(void) {
  apollo_register_connector("kasa", kasa_connector_new);
}
