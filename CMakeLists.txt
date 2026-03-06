set(CMAKE_EXPORT_COMPILE_COMMANDS ON)
cmake_minimum_required(VERSION 3.20)
project(apollo C)

add_subdirectory(lib/core)
add_subdirectory(lib/connectors/debug)
add_subdirectory(lib/connectors/kasa)

add_library(apollo SHARED lib/core/src/apollo.c)
target_link_libraries(apollo PUBLIC apollo_core apollo_debug apollo_kasa)
