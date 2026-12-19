#include <arpa/inet.h>
#include <string.h>
#include <sys/socket.h>
#include <unistd.h>

void kasa_encrypt(const char *input, char *output, size_t len);
void kasa_decrypt(const char *input, char *output, size_t len);

int kasa_send_command(const char *host, int port, const char *cmd, char *res,
                      int max_len) {
  int fd = socket(AF_INET, SOCK_STREAM, 0);
  if (fd < 0)
    return -1;

  struct timeval tv = {.tv_sec = 5, .tv_usec = 0};
  setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
  setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, sizeof(tv));

  struct sockaddr_in addr = {
      .sin_family = AF_INET,
      .sin_port = htons(port),
  };

  inet_pton(AF_INET, host, &addr.sin_addr);
  if (connect(fd, (struct sockaddr *)&addr, sizeof(addr)) < 0) {
    close(fd);
    return -1;
  }

  size_t cmd_len = strlen(cmd);
  char encrypted[cmd_len];
  kasa_encrypt(cmd, encrypted, cmd_len);

  uint32_t net_len = htonl((uint32_t)cmd_len);
  send(fd, &net_len, 4, 0);
  send(fd, encrypted, cmd_len, 0);

  uint32_t resp_len;
  if (recv(fd, &resp_len, 4, MSG_WAITALL) != 4) {
    close(fd);
    return -1;
  }

  resp_len = ntohl(resp_len);

  if ((int)resp_len > max_len - 1)
    resp_len = max_len - 1;

  char resp_encrypted[resp_len];
  int received = recv(fd, resp_encrypted, resp_len, MSG_WAITALL);
  close(fd);

  if (received <= 0)
    return -1;

  kasa_decrypt(resp_encrypted, res, received);
  res[received] = '\0';
  return received;
}
