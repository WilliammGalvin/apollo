add_library(apollo_simulated_plug SHARED src/simulated_plug.cpp)
target_include_directories(apollo_simulated_plug PUBLIC ${CMAKE_SOURCE_DIR}/lib/core/include)
set_target_properties(apollo_simulated_plug PROPERTIES OUTPUT_NAME apollo_simulated_plug)
# Bundled plugin package staging (spec section 3 installed layout).
install(TARGETS apollo_simulated_plug LIBRARY DESTINATION share/apollo/plugins/simulated_plug)
install(FILES driver.sun DESTINATION share/apollo/plugins/simulated_plug)
