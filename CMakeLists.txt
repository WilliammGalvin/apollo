set(CMAKE_EXPORT_COMPILE_COMMANDS ON)
cmake_minimum_required(VERSION 3.20)
project(apollo C)

add_subdirectory(lib/core)
add_subdirectory(lib/connectors/kasa)
