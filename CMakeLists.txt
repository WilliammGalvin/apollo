set(CMAKE_EXPORT_COMPILE_COMMANDS ON)
cmake_minimum_required(VERSION 3.20)
project(apollo C)

add_subdirectory(lib/core)
add_subdirectory(lib/drivers/debug)
add_subdirectory(lib/drivers/kasa)

add_library(apollo SHARED lib/core/src/apollo.c)
target_link_libraries(apollo PUBLIC apollo_core apollo_debug apollo_kasa)
# apollo.c references no driver/core symbols, so linkers with --as-needed
# (e.g. Ubuntu) would drop the core and driver libraries from the aggregate
# shared object, leaving apollo_create_connector undefined at dlopen time.
target_link_options(apollo PRIVATE "LINKER:--no-as-needed")
