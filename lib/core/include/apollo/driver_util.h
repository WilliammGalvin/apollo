#pragma once

/* Optional, header-only driver utilities. Not ABI-frozen: drivers may
 * use these helpers, but the core never depends on their layout. */

#include <errno.h>
#include <fcntl.h>
#include <netdb.h>
#include <poll.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/types.h>
#include <unistd.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
  char *buf;
  int max_len;
  int len;
} apollo_buf_t;

static inline void apollo_buf_init(apollo_buf_t *b, char *buf, int max_len) {
  b->buf = buf;
  b->max_len = max_len;
  b->len = 0;
  if (buf && max_len > 0) buf[0] = '\0';
}

/* Returns 0 on success, <0 on truncation. Buffer stays NUL-terminated
 * whenever max_len > 0. */
static inline int apollo_buf_puts(apollo_buf_t *b, const char *s) {
  if (!b || !s || !b->buf || b->max_len <= 0) return -1;
  int slen = (int)strlen(s);
  if (b->len + slen + 1 > b->max_len) {
    if (b->buf && b->max_len > 0) b->buf[b->max_len - 1] = '\0';
    return -1;
  }
  memcpy(b->buf + b->len, s, slen + 1);
  b->len += slen;
  return 0;
}

static inline int apollo_buf_printf(apollo_buf_t *b, const char *fmt, ...) {
  if (!b->buf || b->max_len <= 0) return -1;
  int avail = b->max_len - b->len;
  if (avail <= 0) return -1;
  va_list ap;
  va_start(ap, fmt);
  int n = vsnprintf(b->buf + b->len, (size_t)avail, fmt, ap);
  va_end(ap);
  if (n < 0 || n >= avail) {
    b->buf[b->max_len - 1] = '\0';
    return -1;
  }
  b->len += n;
  return 0;
}

/* Connect to host:port (getaddrinfo, checked). timeout_ms applies to
 * send/recv via socket options. Returns fd or -1. */
static inline int apollo_tcp_connect(const char *host, int port, int timeout_ms) {
  char port_str[16];
  snprintf(port_str, sizeof port_str, "%d", port);
  struct addrinfo hints;
  memset(&hints, 0, sizeof hints);
  hints.ai_family = AF_UNSPEC;
  hints.ai_socktype = SOCK_STREAM;
  struct addrinfo *res = NULL;
  if (getaddrinfo(host, port_str, &hints, &res) != 0) return -1;
  int fd = -1;
  for (struct addrinfo *rp = res; rp; rp = rp->ai_next) {
    fd = socket(rp->ai_family, rp->ai_socktype, rp->ai_protocol);
    if (fd < 0) continue;
    if (timeout_ms > 0) {
      struct timeval tv;
      tv.tv_sec = timeout_ms / 1000;
      tv.tv_usec = (timeout_ms % 1000) * 1000;
      if (setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof tv) < 0 ||
          setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &tv, sizeof tv) < 0) {
        close(fd);
        fd = -1;
        continue;
      }
      /* Socket timeouts do not bound connect(): use a non-blocking
       * connect bounded by poll(), then restore blocking mode. */
      int flags = fcntl(fd, F_GETFL, 0);
      if (flags < 0 || fcntl(fd, F_SETFL, flags | O_NONBLOCK) < 0) {
        close(fd);
        fd = -1;
        continue;
      }
      int cr = connect(fd, rp->ai_addr, rp->ai_addrlen);
      if (cr < 0 && errno == EINPROGRESS) {
        struct pollfd pfd;
        pfd.fd = fd;
        pfd.events = POLLOUT;
        pfd.revents = 0;
        int pr = poll(&pfd, 1, timeout_ms);
        int soerr = 0;
        socklen_t slen = sizeof soerr;
        if (pr > 0 && getsockopt(fd, SOL_SOCKET, SO_ERROR, &soerr, &slen) == 0 &&
            soerr == 0)
          cr = 0;
        else {
          errno = soerr ? soerr : ETIMEDOUT;
          cr = -1;
        }
      }
      fcntl(fd, F_SETFL, flags);
      if (cr == 0) break;
      close(fd);
      fd = -1;
      continue;
    }
    if (connect(fd, rp->ai_addr, rp->ai_addrlen) == 0) break;
    close(fd);
    fd = -1;
  }
  freeaddrinfo(res);
  return fd;
}

static inline int apollo_send_all(int fd, const char *buf, int len) {
  int sent = 0;
  while (sent < len) {
    ssize_t n = send(fd, buf + sent, (size_t)(len - sent), 0);
    if (n < 0) {
      if (errno == EINTR) continue;
      return -1;
    }
    if (n == 0) return -1;
    sent += (int)n;
  }
  return 0;
}

static inline int apollo_recv_exact(int fd, char *buf, int len) {
  int got = 0;
  while (got < len) {
    ssize_t n = recv(fd, buf + got, (size_t)(len - got), 0);
    if (n < 0) {
      if (errno == EINTR) continue;
      return -1;
    }
    if (n == 0) return -1;
    got += (int)n;
  }
  return 0;
}

static inline int apollo_send_length_prefixed(int fd, const char *buf, int len) {
  if (len < 0 || (len > 0 && !buf)) return -1;
  uint32_t net = (uint32_t)len;
  /* network byte order without extra headers beyond netdb/socket */
  unsigned char hdr[4] = {
      (unsigned char)((net >> 24) & 0xff), (unsigned char)((net >> 16) & 0xff),
      (unsigned char)((net >> 8) & 0xff), (unsigned char)(net & 0xff)};
  if (apollo_send_all(fd, (const char *)hdr, 4) < 0) return -1;
  if (len > 0) return apollo_send_all(fd, buf, len);
  return 0;
}

static inline int apollo_recv_length_prefixed(int fd, char *buf, int max_len,
                                              int *out_len) {
  if (max_len < 0 || (max_len > 0 && !buf)) return -1;
  unsigned char hdr[4];
  if (apollo_recv_exact(fd, (char *)hdr, 4) < 0) return -1;
  uint32_t len = ((uint32_t)hdr[0] << 24) | ((uint32_t)hdr[1] << 16) |
                 ((uint32_t)hdr[2] << 8) | (uint32_t)hdr[3];
  /* Compare in uint32_t: a peer-supplied length >= 2^31 must not wrap
   * negative through an (int) cast and slip past the bound. */
  if (len > (uint32_t)max_len) { errno = EMSGSIZE; return -1; }
  if (len > 0 && apollo_recv_exact(fd, buf, (int)len) < 0) return -1;
  if (out_len) *out_len = (int)len;
  return 0;
}

#ifdef __cplusplus
}
#endif
