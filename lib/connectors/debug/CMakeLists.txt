add_library(apollo_debug SHARED src/debug.c)
target_include_directories(apollo_debug  PUBLIC include)
target_link_libraries(apollo_debug PRIVATE apollo_core)
