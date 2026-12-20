set(CMAKE_EXPORT_COMPILE_COMMANDS ON)
cmake_minimum_required(VERSION 3.20)
project(apollo C CXX)

option(APOLLO_BUILD_TESTS "Build C core tests and fixtures" OFF)
if(APOLLO_BUILD_TESTS)
  enable_testing()
endif()

add_subdirectory(lib/core)
add_subdirectory(lib/drivers/debug)
add_subdirectory(tools)
add_subdirectory(lib/drivers/kasa)
add_subdirectory(lib/drivers/simulated_plug)

# Installed layout (spec section 3): the dune-built `apollo` binary goes
# to <prefix>/bin/apollo. CMake cannot build it, so copy the dune output
# at install time (run `dune build` in apps/interpreter first; this is
# what `make build` does). If patchelf is available, give the installed
# binary an $ORIGIN/../lib rpath so libapollo.so resolves from the
# prefix without LD_LIBRARY_PATH.
install(CODE "
  set(_apollo_bin \"${CMAKE_SOURCE_DIR}/apps/interpreter/_build/default/bin/apollo.exe\")
  if(EXISTS \${_apollo_bin})
    file(INSTALL \${_apollo_bin}
         DESTINATION \"\${CMAKE_INSTALL_PREFIX}/bin\"
         RENAME apollo
         USE_SOURCE_PERMISSIONS)
    find_program(_patchelf patchelf)
    if(_patchelf)
      execute_process(COMMAND \${_patchelf} --set-rpath \\\$ORIGIN/../lib
                      \"\${CMAKE_INSTALL_PREFIX}/bin/apollo\"
                      RESULT_VARIABLE _prc)
      if(NOT _prc EQUAL 0)
        message(WARNING \"patchelf failed to set rpath on installed apollo\")
      endif()
    endif()
  else()
    message(WARNING \"apollo binary not found at \${_apollo_bin}; run dune build before cmake --install\")
  endif()
")
