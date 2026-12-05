find_package(Python 3.9 COMPONENTS Interpreter Development.Module REQUIRED)

execute_process(
  COMMAND "${Python_EXECUTABLE}" -m nanobind --cmake_dir
  OUTPUT_VARIABLE _NB_CMAKE_DIR OUTPUT_STRIP_TRAILING_WHITESPACE)
list(APPEND CMAKE_PREFIX_PATH "${_NB_CMAKE_DIR}")
find_package(nanobind CONFIG REQUIRED)

# High-level whole-pipeline compressor binding (cusz.h C API).
add_library(psz_comp_cuda STATIC src/compressor.cu)
if(PSZ_BACKEND STREQUAL "HIP" OR PSZ_BACKEND STREQUAL "hip")
  set_source_files_properties(src/compressor.cu PROPERTIES LANGUAGE HIP)
  set(_PSZ_PY_GPU_RT hip::device)
else()
  set(_PSZ_PY_GPU_RT CUDA::cudart)
endif()
set_target_properties(psz_comp_cuda PROPERTIES POSITION_INDEPENDENT_CODE ON)
target_include_directories(psz_comp_cuda PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/src)
target_link_libraries(psz_comp_cuda PUBLIC cusz psz_cu_compile_settings ${_PSZ_PY_GPU_RT})

nanobind_add_module(_psz_comp src/comp_bindings.cpp)
target_include_directories(_psz_comp PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/src)
target_link_libraries(_psz_comp PRIVATE psz_comp_cuda)
set_target_properties(_psz_comp PROPERTIES
  LIBRARY_OUTPUT_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR}/psz
  # `cmake --install` strips RPATH otherwise; point back at the build tree directly.
  # INSTALL_RPATH_USE_LINK_PATH skips in-build-tree deps, so list those dirs by hand.
  INSTALL_RPATH "${CMAKE_BINARY_DIR};${CMAKE_BINARY_DIR}/utils;${CMAKE_BINARY_DIR}/codec/hf;${CMAKE_BINARY_DIR}/codec/fzg"
  INSTALL_RPATH_USE_LINK_PATH TRUE)

install(TARGETS _psz_comp LIBRARY DESTINATION psz COMPONENT psz_python)

if(PSZ_BACKEND STREQUAL "HIP" OR PSZ_BACKEND STREQUAL "hip")
  if(NOT BUILD_SHARED_LIBS)
    # The cuSZ libraries are linked in; the ROCm runtime is loaded from the
    # ROCm Python packages by psz/_hip_runtime.py. The extension stays out of
    # the source package, which the wheel copies, so that a wheel built for one
    # Python version cannot pick up another version's extension.
    set_target_properties(_psz_comp PROPERTIES
      LIBRARY_OUTPUT_DIRECTORY ${CMAKE_CURRENT_BINARY_DIR}
      INSTALL_RPATH ""
      INSTALL_RPATH_USE_LINK_PATH FALSE)
    if(NOT WIN32)
      target_link_options(_psz_comp PRIVATE
        "$<$<OR:$<LINK_LANG_AND_ID:HIP,Clang>,$<LINK_LANG_AND_ID:CXX,Clang>>:-fno-rtlib-add-rpath>")
    endif()
  endif()
  install(FILES hip/_hip_runtime.py DESTINATION psz COMPONENT psz_python)
  if(DEFINED SKBUILD_METADATA_DIR)
    install(FILES ${PROJECT_SOURCE_DIR}/LICENSE
      DESTINATION ${SKBUILD_METADATA_DIR}/licenses COMPONENT psz_python)
    if(PSZ_ACTIVATE_LC)
      install(FILES ${PROJECT_SOURCE_DIR}/third_party/lc/LICENSE
        DESTINATION ${SKBUILD_METADATA_DIR}/licenses RENAME LICENSE-LC COMPONENT psz_python)
    endif()
  endif()
  # hip/rocm_metadata.py labelled the wheel before CMake found ROCm.
  string(REPLACE "." "\\." _rocm_re "${PSZ_ROCM_VERSION}")
  if(DEFINED SKBUILD_PROJECT_VERSION_FULL AND PSZ_ROCM_VERSION
     AND NOT SKBUILD_PROJECT_VERSION_FULL MATCHES "\\+rocm${_rocm_re}\\.")
    message(FATAL_ERROR
      "The wheel version ${SKBUILD_PROJECT_VERSION_FULL} names another ROCm than the "
      "ROCm ${PSZ_ROCM_VERSION} at ${PSZ_ROCM_ROOT}; set CMAKE_PREFIX_PATH in the "
      "environment to the ROCm root.")
  endif()
endif()
