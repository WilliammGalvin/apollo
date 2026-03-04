#include <stddef.h>

void kasa_encrypt(const char *input, char *output, size_t len) {
  unsigned char key = 0xAB;
  for (size_t i = 0; i < len; ++i) {
    unsigned char cipher = (unsigned char)input[i] ^ key;
    output[i] = cipher;
    key = cipher;
  }
}

void kasa_decrypt(const char *input, char *output, size_t len) {
  unsigned char key = 0xAB;
  for (size_t i = 0; i < len; ++i) {
    unsigned char cipher = (unsigned char)input[i];
    output[i] = cipher ^ key;
    key = cipher;
  }
}
