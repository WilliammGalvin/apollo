set(CMAKE_EXPORT_COMPILE_COMMANDS ON)
cmake_minimum_required(VERSION 3.20)
project(apollo C)

option(APOLLO_BUILD_TESTS "Build C core tests and fixtures" OFF)
if(APOLLO_BUILD_TESTS)
  enable_testing()
endif()

add_subdirectory(lib/core)
# Bundled driver plugins are added back as they migrate to the
# descriptor ABI (debug, then kasa); see their respective tasks.
