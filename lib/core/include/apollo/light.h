#pragma once

#ifdef __cplusplus
extern "C" {
#endif

typedef enum {
  APOLLO_OK = 0,
  APOLLO_ERR_CONNECT = -1,
  APOLLO_ERR_SEND = -2,
  APOLLO_ERR_TIMEOUT = -3,
} apollo_status_t;

typedef struct apollo_connector {
  int (*send_command)(const char *host, int port, const char *cmd,
                      char *response, int max_len);
  int (*build_on)(char *buf, int max_len, int on);
  int (*build_brightness)(char *buf, int max_len, int brightness);
  int (*build_hsv)(char *buf, int max_len, int hue, int sat, int val);
  int (*build_color_temp)(char *buf, int max_len, int temp);
} apollo_connector_t;

typedef struct apollo_light {
  char host[64];
  int port;
  apollo_connector_t *connector;
} apollo_light_t;

apollo_status_t apollo_light_init(apollo_light_t *light, const char *host,
                                  int port, apollo_connector_t *connector);
apollo_status_t apollo_light_on(apollo_light_t *light);
apollo_status_t apollo_light_off(apollo_light_t *light);
apollo_status_t apollo_light_brightness(apollo_light_t *light, int brightness);
apollo_status_t apollo_light_hsv(apollo_light_t *light, int hue, int sat,
                                 int val);
apollo_status_t apollo_light_color_temp(apollo_light_t *light, int temp);

#ifdef __cplusplus
}
#endif
