#include "apollo/driver.h"
#include <assert.h>
int main(void) {
  assert(APOLLO_PLUGIN_ABI_VERSION == 1);
  assert(APOLLO_ERR_UNSUPPORTED == -4 && APOLLO_ERR_ABI == -6);
  apollo_plugin_descriptor_t d = {0};
  assert(d.discover == NULL);
  return 0;
}
