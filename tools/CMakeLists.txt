add_executable(apollo-plugin-probe plugin_probe.c)
target_include_directories(apollo-plugin-probe PRIVATE ${CMAKE_SOURCE_DIR}/lib/core/include)
target_link_libraries(apollo-plugin-probe PRIVATE apollo_core ${CMAKE_DL_LIBS})
set_target_properties(apollo-plugin-probe PROPERTIES
  INSTALL_RPATH "$ORIGIN/../../lib")

install(TARGETS apollo-plugin-probe RUNTIME DESTINATION libexec/apollo)
