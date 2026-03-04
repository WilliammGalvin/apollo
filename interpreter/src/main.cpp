#include "apollo/kasa.h"
#include "apollo/light.h"

#include <chrono>
#include <iostream>
#include <thread>

int main() {
  std::cout << "Apollo C++ test starting...\n";

  apollo_connector_t *kasa = kasa_connector_new();
  if (!kasa) {
    std::cerr << "Failed to create Kasa connector\n";
    return 1;
  }

  apollo_light_t bulb{};
  if (apollo_light_init(&bulb, "10.88.111.62", 9999, kasa) != APOLLO_OK) {
    std::cerr << "Failed to initialize light\n";
    return 1;
  }

  std::cout << "Turning off...\n";
  apollo_light_off(&bulb);
  std::this_thread::sleep_for(std::chrono::seconds(1));

  std::cout << "Turning on...\n";
  apollo_light_on(&bulb);
  std::this_thread::sleep_for(std::chrono::seconds(1));

  std::cout << "Setting red...\n";
  apollo_light_hsv(&bulb, 0, 100, 100);
  std::this_thread::sleep_for(std::chrono::seconds(1));

  std::cout << "Setting blue...\n";
  apollo_light_hsv(&bulb, 240, 100, 100);

  std::cout << "Done.\n";
  return 0;
}
