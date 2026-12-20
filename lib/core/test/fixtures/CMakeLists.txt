add_library(apollo_fakeplug SHARED fake_driver.c)
target_include_directories(apollo_fakeplug PRIVATE ${CMAKE_SOURCE_DIR}/lib/core/include)
set_target_properties(apollo_fakeplug PROPERTIES
  LIBRARY_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/test-fixtures)
