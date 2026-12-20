add_library(apollo_kasa SHARED src/kasa.c src/crypto.c)
target_include_directories(apollo_kasa PUBLIC include ${CMAKE_SOURCE_DIR}/lib/core/include)
set_target_properties(apollo_kasa PROPERTIES OUTPUT_NAME apollo_kasa)
