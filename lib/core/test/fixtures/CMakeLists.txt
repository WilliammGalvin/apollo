add_library(apollo_fakeplug SHARED fake_driver.c)
target_include_directories(apollo_fakeplug PRIVATE ${CMAKE_SOURCE_DIR}/lib/core/include)
target_link_libraries(apollo_fakeplug PRIVATE Threads::Threads)
set_target_properties(apollo_fakeplug PROPERTIES
  LIBRARY_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/test-fixtures)

add_library(apollo_fakeplugpar SHARED fake_driver_par.c)
target_include_directories(apollo_fakeplugpar PRIVATE ${CMAKE_SOURCE_DIR}/lib/core/include)
target_link_libraries(apollo_fakeplugpar PRIVATE Threads::Threads)
set_target_properties(apollo_fakeplugpar PROPERTIES
  LIBRARY_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/test-fixtures)
