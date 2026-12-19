#include "apollo/light.h"
#include <string.h>

#define RESPONSE_BUF_SIZE 4096
#define CMD_BUF_SIZE 512

apollo_status_t apollo_light_init(apollo_light_t *light, const char *host,
                                  int port, apollo_connector_t *connector) {
  strncpy(light->host, host, sizeof(light->host) - 1);
  light->host[sizeof(light->host) - 1] = '\0';
  light->port = port;
  light->connector = connector;
  return APOLLO_OK;
}

static apollo_status_t send(apollo_light_t *light, const char *cmd) {
  char response[RESPONSE_BUF_SIZE];
  int ret = light->connector->send_command(light->host, light->port, cmd,
                                           response, RESPONSE_BUF_SIZE);
  return ret < 0 ? APOLLO_ERR_SEND : APOLLO_OK;
}

apollo_status_t apollo_light_on(apollo_light_t *light) {
  char cmd[CMD_BUF_SIZE];
  if (light->connector->build_on(cmd, CMD_BUF_SIZE, 1) < 0)
    return APOLLO_ERR_SEND;
  return send(light, cmd);
}

apollo_status_t apollo_light_off(apollo_light_t *light) {
  char cmd[CMD_BUF_SIZE];
  if (light->connector->build_on(cmd, CMD_BUF_SIZE, 0) < 0)
    return APOLLO_ERR_SEND;
  return send(light, cmd);
}

apollo_status_t apollo_light_brightness(apollo_light_t *light, int brightness) {
  char cmd[CMD_BUF_SIZE];
  if (light->connector->build_brightness(cmd, CMD_BUF_SIZE, brightness) < 0)
    return APOLLO_ERR_SEND;
  return send(light, cmd);
}

apollo_status_t apollo_light_hsv(apollo_light_t *light, int hue, int sat,
                                 int val) {
  char cmd[CMD_BUF_SIZE];
  if (light->connector->build_hsv(cmd, CMD_BUF_SIZE, hue, sat, val) < 0)
    return APOLLO_ERR_SEND;
  return send(light, cmd);
}

apollo_status_t apollo_light_color_temp(apollo_light_t *light, int temp) {
  char cmd[CMD_BUF_SIZE];
  if (light->connector->build_color_temp(cmd, CMD_BUF_SIZE, temp) < 0)
    return APOLLO_ERR_SEND;
  return send(light, cmd);
}
