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

# Installed layout (spec section 3): the dune-built `apollo` and
# `sun-lsp` binaries go to <prefix>/bin. CMake cannot build them, so
# copy the dune outputs at install time (run `dune build` first; this
# is what `make build` does). A missing binary is a fatal install
# error, never a silent warning. If patchelf is available, give each
# installed binary an $ORIGIN/../lib rpath so libapollo.so resolves
# from the prefix without LD_LIBRARY_PATH.
install(CODE "
  foreach(_pair \"apollo|apps/interpreter/bin/main.exe\" \"sun-lsp|apps/lsp/bin/main.exe\")
    string(REPLACE \"|\" \";\" _pair_list \${_pair})
    list(GET _pair_list 0 _name)
    list(GET _pair_list 1 _rel)
    set(_src \"${CMAKE_SOURCE_DIR}/_build/default/\${_rel}\")
    if(NOT EXISTS \${_src})
      message(FATAL_ERROR \"dune binary not found at \${_src}; run dune build before cmake --install\")
    endif()
    file(INSTALL \${_src}
         DESTINATION \"\${CMAKE_INSTALL_PREFIX}/bin\"
         RENAME \${_name}
         USE_SOURCE_PERMISSIONS)
    find_program(_patchelf patchelf)
    if(_patchelf)
      execute_process(COMMAND \${_patchelf} --set-rpath \\\$ORIGIN/../lib
                      \"\${CMAKE_INSTALL_PREFIX}/bin/\${_name}\"
                      RESULT_VARIABLE _prc)
      if(NOT _prc EQUAL 0)
        message(WARNING \"patchelf failed to set rpath on installed \${_name}\")
      endif()
    endif()
  endforeach()
")
