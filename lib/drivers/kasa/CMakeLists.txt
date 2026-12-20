add_library(apollo_kasa SHARED src/kasa.c src/crypto.c)
target_include_directories(apollo_kasa PUBLIC include ${CMAKE_SOURCE_DIR}/lib/core/include)
set_target_properties(apollo_kasa PROPERTIES OUTPUT_NAME apollo_kasa)
# Bundled plugin package staging (spec section 3 installed layout).
install(TARGETS apollo_kasa LIBRARY DESTINATION share/apollo/plugins/kasa)
install(FILES driver.sun DESTINATION share/apollo/plugins/kasa)
