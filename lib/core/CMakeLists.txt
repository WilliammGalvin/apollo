add_library(apollo_core SHARED src/registry.c src/loader.c src/device.c)
set_target_properties(apollo_core PROPERTIES OUTPUT_NAME apollo
  LIBRARY_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR})
target_include_directories(apollo_core PUBLIC include)
target_link_libraries(apollo_core PRIVATE ${CMAKE_DL_LIBS})

if(APOLLO_BUILD_TESTS)
  add_subdirectory(test/fixtures)
  add_executable(apollo_core_tests test/test_main.c)
  target_include_directories(apollo_core_tests PRIVATE include)
  target_link_libraries(apollo_core_tests PRIVATE apollo_core ${CMAKE_DL_LIBS})
  add_test(NAME apollo_core_tests COMMAND apollo_core_tests
           WORKING_DIRECTORY ${CMAKE_SOURCE_DIR})
endif()

# Installed layout (spec section 3): library + SDK headers.
install(TARGETS apollo_core LIBRARY DESTINATION lib)
install(DIRECTORY include/apollo/ DESTINATION include/apollo
        FILES_MATCHING PATTERN "*.h")
