add_library(apollo_core SHARED src/light.c src/registry.c)
target_include_directories(apollo_core PUBLIC include)
