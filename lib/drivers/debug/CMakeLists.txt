add_library(apollo_debug SHARED src/debug.c)
target_include_directories(apollo_debug PUBLIC include ${CMAKE_SOURCE_DIR}/lib/core/include)
set_target_properties(apollo_debug PROPERTIES OUTPUT_NAME apollo_debug)
