add_library(apollo_kasa SHARED src/kasa.c src/crypto.c src/transport.c)
target_include_directories(apollo_kasa PUBLIC include)
target_link_libraries(apollo_kasa PRIVATE apollo_core)
