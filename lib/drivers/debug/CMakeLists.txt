add_library(apollo_debug SHARED src/debug.c)
target_include_directories(apollo_debug PUBLIC include ${CMAKE_SOURCE_DIR}/lib/core/include)
set_target_properties(apollo_debug PROPERTIES OUTPUT_NAME apollo_debug)
# Bundled plugin package staging (spec section 3 installed layout).
install(TARGETS apollo_debug LIBRARY DESTINATION share/apollo/plugins/debug)
install(FILES driver.sun DESTINATION share/apollo/plugins/debug)
