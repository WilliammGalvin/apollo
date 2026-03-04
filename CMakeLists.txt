set(CMAKE_EXPORT_COMPILE_COMMANDS ON)
cmake_minimum_required(VERSION 3.20)
project(apollo C CXX)

add_subdirectory(lib/core)
add_subdirectory(lib/connectors/kasa)

add_executable(apollo_test test/main.c)
target_link_libraries(apollo_test PRIVATE apollo_kasa apollo_core)
