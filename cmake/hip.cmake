# ------------------------------------------------------------------------------
# HIP (ROCm) backend. Mirrors cmake/cuda.cmake: the same single-source
# .cu/.cu.inl kernel and host files are reused and marked LANGUAGE HIP, with the
# CUDA->HIP translation supplied by the force-included cmake/hip-compat prelude
# and the portable c_cu2hip macros. Library targets keep their _cu names so the
# shared install/test plumbing is backend-agnostic.
# ------------------------------------------------------------------------------

add_compile_definitions(
  PSZ_USE_HIP
  _PORTABLE_USE_HIP
)

if(WIN32)
  # The libraries carry no export annotations, so a DLL build exports
  # everything. CMake's Windows-Clang module links with -fuse-ld=lld-link,
  # which the GNU-style clang++ driver rejects as a linker name; -fuse-ld=lld
  # selects lld-link for the MSVC target.
  set(CMAKE_WINDOWS_EXPORT_ALL_SYMBOLS ON)
  foreach(_lang C CXX HIP)
    set(CMAKE_${_lang}_USING_LINKER_DEFAULT "-fuse-ld=lld")
  endforeach()
  # Windows looks for a DLL beside the executable that loads it, so the build
  # tree's executables and DLLs share one directory, where the tests run them.
  if(NOT CMAKE_RUNTIME_OUTPUT_DIRECTORY)
    set(CMAKE_RUNTIME_OUTPUT_DIRECTORY "${PROJECT_BINARY_DIR}")
  endif()
endif()

find_package(hip REQUIRED)
find_package(hiprand REQUIRED)
find_package(rocthrust REQUIRED)
find_package(rocprim REQUIRED)

# The ROCm release this build uses, from <ROCm root>/.info/version; it names
# the packages built from this tree.
get_filename_component(PSZ_ROCM_ROOT "${hip_DIR}/../../.." ABSOLUTE)
set(PSZ_ROCM_VERSION "")
if(EXISTS "${PSZ_ROCM_ROOT}/.info/version")
  file(STRINGS "${PSZ_ROCM_ROOT}/.info/version" _rocm_version LIMIT_COUNT 1)
  string(REGEX MATCH "^[0-9]+\\.[0-9]+" PSZ_ROCM_VERSION "${_rocm_version}")
endif()

include(GNUInstallDirs)
include(CTest)

# Self-contained install tree: copy the ROCm runtime the installed binaries
# load next to them, found through $ORIGIN-relative rpaths (on Windows the DLLs
# go beside the executable).
option(PSZ_HIP_BUNDLE_RUNTIME "copy the ROCm runtime into the install tree" OFF)
set(PSZ_HIP_EXTRA_LICENSE_DIR "" CACHE PATH
  "with PSZ_HIP_BUNDLE_RUNTIME, a directory whose folders of license files for bundled libraries go to licenses/")
if(PSZ_HIP_BUNDLE_RUNTIME AND NOT WIN32)
  set(CMAKE_INSTALL_RPATH "$ORIGIN/../${CMAKE_INSTALL_LIBDIR};$ORIGIN")
endif()

configure_file(
  "${CMAKE_CURRENT_SOURCE_DIR}/psz/src/cusz_version.h.in"
  "${CMAKE_CURRENT_BINARY_DIR}/psz/include/cusz_version.h"
  @ONLY
)

# All .cu/.cu.inl sources are compiled as HIP without renaming. A single helper
# marks a list of sources LANGUAGE HIP.
function(psz_mark_hip)
  set_source_files_properties(${ARGN} PROPERTIES LANGUAGE HIP)
endfunction()

# ------------------------------------------------------------------------------
# Common compile settings (interface target)
# ------------------------------------------------------------------------------

add_library(psz_cu_compile_settings INTERFACE)

target_compile_features(psz_cu_compile_settings
  INTERFACE
    cxx_std_17
)

target_compile_definitions(psz_cu_compile_settings
  INTERFACE
    $<$<COMPILE_LANG_AND_ID:HIP,Clang>:__STRICT_ANSI__>
)

# Force-include the HIP compatibility prelude (hip runtime + cooperative groups
# + CUDA->HIP translation macros) and put the include shims (cuda_runtime.h,
# cooperative_groups.h, curand.h) ahead of the rest of the include path.
target_compile_options(psz_cu_compile_settings
  INTERFACE
    $<$<COMPILE_LANGUAGE:HIP>:-Wno-deprecated-declarations>
    $<$<COMPILE_LANGUAGE:HIP>:-include;${CMAKE_CURRENT_SOURCE_DIR}/cmake/hip-compat/psz_hip_compat.h>
)

target_include_directories(psz_cu_compile_settings
  INTERFACE
    $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/cmake/hip-compat>
    $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/psz/src>
    $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/psz/include>
    $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/psz/include/cusz>
    $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/utils/include>
    $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/portable/include>
    $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/third_party/>
    $<BUILD_INTERFACE:${CMAKE_CURRENT_BINARY_DIR}/include>
    $<BUILD_INTERFACE:${CMAKE_CURRENT_BINARY_DIR}/psz/include>
    $<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>
    $<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}/cusz>
    $<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}/cusz/include>
    $<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}/cusz/include/cusz>
)

# ------------------------------------------------------------------------------
# Dependencies (installed or fallback)
# ------------------------------------------------------------------------------

find_package(PORTABLE QUIET)
if(NOT TARGET PORTABLE::PORTABLE AND NOT TARGET PORTABLE)
  add_subdirectory(portable)
endif()

set(_PORTABLE_TARGET "")
if(TARGET PORTABLE::PORTABLE)
  set(_PORTABLE_TARGET PORTABLE::PORTABLE)
elseif(TARGET PORTABLE)
  set(_PORTABLE_TARGET PORTABLE)
else()
  message(FATAL_ERROR
    "PORTABLE target not available. Provide PORTABLE or add the portable subdirectory."
  )
endif()

if(NOT TARGET DEPS::deps)
  add_library(DEPS::deps ALIAS "${_PORTABLE_TARGET}")
endif()

target_link_libraries(psz_cu_compile_settings
  INTERFACE
    DEPS::deps
)

find_package(FZG QUIET)
if(NOT TARGET FZG::fzg_cu AND NOT FZG_FOUND)
  add_subdirectory(codec/fzg)
endif()

find_package(EVAL QUIET)
if(NOT TARGET EVAL::utils_headers AND NOT EVAL_FOUND)
  add_subdirectory(utils)
endif()

# ------------------------------------------------------------------------------
# Libraries
# ------------------------------------------------------------------------------

find_package(PHF QUIET)
if(NOT TARGET PHF::phf_cu AND NOT PHF_FOUND)
  add_subdirectory(codec/hf)
endif()
if(TARGET phf_cu AND NOT TARGET PSZ::CUDA::phf)
  add_library(PSZ::CUDA::phf ALIAS phf_cu)
  add_library(CUSZ::phf      ALIAS phf_cu)
elseif(TARGET PHF::phf_cu AND NOT TARGET PSZ::CUDA::phf)
  add_library(PSZ::CUDA::phf ALIAS PHF::phf_cu)
  add_library(CUSZ::phf      ALIAS PHF::phf_cu)
endif()

add_library(psz_seq_core
  psz/src/kernel/lrz.seq.cc
  psz/src/kernel/spvn.seq.cc
)
target_link_libraries(psz_seq_core
  PUBLIC
    psz_cu_compile_settings
)

set(psz_cu_mem_sources
  psz/src/buf_comp.cc
  psz/src/buf_comp_dummy.cu
)
psz_mark_hip(psz/src/buf_comp_dummy.cu)
add_library(psz_cu_mem ${psz_cu_mem_sources})
target_link_libraries(psz_cu_mem
  PUBLIC
    psz_cu_compile_settings
    EVAL::stat_cu
    DEPS::deps
    PHF::phf_cu
    FZG::fzg_cu
    hip::device
)

set(psz_cu_core_sources
  psz/src/compile/spvn.cu
  psz/src/compile/cast.cu
  psz/src/compile/lrz_c.cu
  psz/src/compile/lrz_x.cu
  psz/src/compile/spl_y24_c_u1.cu
  psz/src/compile/spl_y24_c_u2.cu
  psz/src/compile/spl_y24_c_u4.cu
  psz/src/compile/spl_y24_x_u1.cu
  psz/src/compile/spl_y24_x_u2.cu
  psz/src/compile/spl_y24_x_u4.cu
  psz/src/compile/spl_y25_c_u1.cu
  psz/src/compile/spl_y25_c_u2.cu
  psz/src/compile/spl_y25_c_u4.cu
  psz/src/compile/spl_y25_x_u1.cu
  psz/src/compile/spl_y25_x_u2.cu
  psz/src/compile/spl_y25_x_u4.cu
)
psz_mark_hip(${psz_cu_core_sources})
add_library(psz_cu_core ${psz_cu_core_sources})
target_link_libraries(psz_cu_core
  PUBLIC
    psz_cu_compile_settings
    psz_cu_mem
    PHF::phf_cu
    hip::device
)

# verinfo.cu (NVML) and verinfo_nv.cu (CUDA driver-API deviceQuery) are replaced
# by verinfo_hip.cu, which reports the HIP/ROCm toolchain and device properties.
set(psz_cu_utils_sources
  psz/src/cli/verinfo.cc
  psz/src/cli/verinfo_hip.cu
  psz/src/cli/context.cc
  psz/src/header.c
)
psz_mark_hip(psz/src/cli/verinfo_hip.cu)
add_library(psz_cu_utils ${psz_cu_utils_sources})
target_link_libraries(psz_cu_utils
  PUBLIC
    psz_cu_compile_settings
    PHF::phf_cu
    EVAL::stat_seq
    EVAL::viewer_cu
    hip::device
)

if(PSZ_ACTIVATE_LC)
  add_compile_definitions(PSZ_USE_LC_FIXED)
  set(lc_gen_sources
    third_party/lc_gen/lc_connector.cu
    third_party/lc_gen/comp-tcms.cu third_party/lc_gen/decomp-tcms.cu
    third_party/lc_gen/comp-bitr.cu third_party/lc_gen/decomp-bitr.cu
    third_party/lc_gen/comp-rtr.cu  third_party/lc_gen/decomp-rtr.cu
    third_party/lc_gen/comp-drh.cu  third_party/lc_gen/decomp-drh.cu
  )
  psz_mark_hip(${lc_gen_sources})
  add_library(lc_gen ${lc_gen_sources})
  target_compile_options(lc_gen PRIVATE
    $<$<COMPILE_LANGUAGE:HIP>:-O3 -ffp-contract=off>
    $<$<COMPILE_LANGUAGE:CXX>:-O3 -march=native -mno-fma>
  )
  target_link_libraries(lc_gen PUBLIC psz_cu_compile_settings hip::device)
endif()

add_library(cusz
  psz/src/compressor.cc
  psz/src/libcusz.cc
)
target_link_libraries(cusz
  PUBLIC
    psz_cu_compile_settings
    psz_cu_core
    psz_cu_mem
    psz_cu_utils
    EVAL::stat_cu
    PHF::phf_cu
    FZG::fzg_cu
    hip::device
)
if(PSZ_ACTIVATE_LC)
  target_link_libraries(cusz PUBLIC lc_gen)
endif()

# ------------------------------------------------------------------------------
# Executable
# ------------------------------------------------------------------------------

add_executable(cusz-bin psz/src/cli/cli.cc psz/src/cli/executor.cc)
psz_mark_hip(psz/src/cli/cli.cc psz/src/cli/executor.cc)
target_link_libraries(cusz-bin PRIVATE cusz)
set_target_properties(cusz-bin PROPERTIES OUTPUT_NAME cusz)

# ------------------------------------------------------------------------------
# Examples / Tests
# ------------------------------------------------------------------------------

if(PSZ_BUILD_EXAMPLES)
  add_subdirectory(example)
endif()

if(PSZ_BUILD_PYBINDING)
  add_subdirectory(py_ext)
endif()

if(BUILD_TESTING)
  add_subdirectory(test)

  include(ProcessorCount)
  ProcessorCount(N)
  if(N EQUAL 0)
    set(N 8)
  endif()
  add_custom_target(check
    COMMAND ${CMAKE_CTEST_COMMAND} --output-on-failure --parallel ${N}
    USES_TERMINAL
  )
endif()

# ------------------------------------------------------------------------------
# Installation (CUSZ:: namespace, back compat)
# ------------------------------------------------------------------------------

install(TARGETS psz_cu_compile_settings EXPORT CUSZTargets)

# only exist locally when EVAL wasn't resolved via find_package above
set(_cusz_install_targets psz_seq_core psz_cu_core psz_cu_mem psz_cu_utils cusz)
if(NOT TARGET EVAL::utils_headers AND NOT EVAL_FOUND)
  list(APPEND _cusz_install_targets eval_cu eval_seq eval_viewer_cu)
endif()

install(TARGETS
  ${_cusz_install_targets}
  EXPORT CUSZTargets
  LIBRARY DESTINATION ${CMAKE_INSTALL_LIBDIR}
  ARCHIVE DESTINATION ${CMAKE_INSTALL_LIBDIR}
  RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR}
  INCLUDES DESTINATION ${CMAKE_INSTALL_INCLUDEDIR}
)
if(PSZ_ACTIVATE_LC)
  install(TARGETS
    lc_gen
    EXPORT CUSZTargets
    LIBRARY DESTINATION ${CMAKE_INSTALL_LIBDIR}
    ARCHIVE DESTINATION ${CMAKE_INSTALL_LIBDIR}
    RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR}
    INCLUDES DESTINATION ${CMAKE_INSTALL_INCLUDEDIR}
  )
endif()

install(TARGETS
  cusz-bin
  RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR}
)

install(
  EXPORT CUSZTargets
  NAMESPACE CUSZ::
  DESTINATION ${CMAKE_INSTALL_LIBDIR}/cmake/CUSZ
)

include(CMakePackageConfigHelpers)

configure_package_config_file(
  "${CMAKE_CURRENT_SOURCE_DIR}/cmake/CUSZConfig.cmake.in"
  "${CMAKE_CURRENT_BINARY_DIR}/CUSZConfig.cmake"
  INSTALL_DESTINATION ${CMAKE_INSTALL_LIBDIR}/cmake/CUSZ
)

write_basic_package_version_file(
  "${CMAKE_CURRENT_BINARY_DIR}/CUSZConfigVersion.cmake"
  VERSION "${PROJECT_VERSION}"
  COMPATIBILITY AnyNewerVersion
)

install(FILES
  "${CMAKE_CURRENT_BINARY_DIR}/CUSZConfig.cmake"
  "${CMAKE_CURRENT_BINARY_DIR}/CUSZConfigVersion.cmake"
  DESTINATION ${CMAKE_INSTALL_LIBDIR}/cmake/CUSZ
)

install(FILES
  psz/include/cusz.h
  DESTINATION ${CMAKE_INSTALL_INCLUDEDIR}/cusz/include
)

install(FILES
  psz/include/cusz/type.h
  psz/include/cusz/header.h
  DESTINATION ${CMAKE_INSTALL_INCLUDEDIR}/cusz/include/cusz
)

install(FILES
  "${CMAKE_CURRENT_BINARY_DIR}/psz/include/cusz_version.h"
  DESTINATION ${CMAKE_INSTALL_INCLUDEDIR}/cusz
)

if(PSZ_HIP_BUNDLE_RUNTIME)
  install(CODE "
    set(PSZ_ROCM_RUNTIME \"$<TARGET_FILE:hip::amdhip64>\")
    set(PSZ_INSTALL_BINDIR \"${CMAKE_INSTALL_BINDIR}\")
    set(PSZ_INSTALL_LIBDIR \"${CMAKE_INSTALL_LIBDIR}\")
    set(PSZ_INSTALL_RPATH \"$ORIGIN/../${CMAKE_INSTALL_LIBDIR}:$ORIGIN\")
    set(PSZ_ROCM_ROOT \"${PSZ_ROCM_ROOT}\")
    set(PSZ_ROCM_HEADER_COMPONENTS \"rocprim;rocthrust;hipcub\")
    set(PSZ_EXTRA_LICENSE_DIR \"${PSZ_HIP_EXTRA_LICENSE_DIR}\")
  ")
  install(FILES LICENSE DESTINATION .)
  if(PSZ_ACTIVATE_LC)
    install(FILES third_party/lc/LICENSE DESTINATION . RENAME LICENSE-LC)
  endif()
  install(SCRIPT "${CMAKE_CURRENT_SOURCE_DIR}/cmake/hip-bundle-runtime.cmake")
  if(BUILD_TESTING AND NOT WIN32)
    add_test(NAME hip_bundle_reinstall
      COMMAND ${CMAKE_COMMAND}
        -DBUILD_DIR=${CMAKE_BINARY_DIR}
        -DPREFIX=${CMAKE_CURRENT_BINARY_DIR}/hip_bundle_reinstall
        -DBINDIR=${CMAKE_INSTALL_BINDIR}
        -DLIBDIR=${CMAKE_INSTALL_LIBDIR}
        -DPSZ_ROCM_RUNTIME=$<TARGET_FILE:hip::amdhip64>
        -P ${CMAKE_CURRENT_SOURCE_DIR}/cmake/hip-bundle-check.cmake)
  endif()

  # The package target archives the bundled install tree as
  # cusz-<version>+rocm<X.Y>.amd<rocm_revision>-<os>-<arch>.tar.xz (.zip on
  # Windows), named after the ROCm release the build uses.
  if(PSZ_ROCM_VERSION)
    file(READ "${CMAKE_CURRENT_SOURCE_DIR}/cmake/package-version.json" _package)
    string(JSON _package_version GET "${_package}" version)
    string(JSON _package_revision GET "${_package}" rocm_revision)
    string(TOLOWER "${CMAKE_SYSTEM_NAME}" _os)
    string(TOLOWER "${CMAKE_SYSTEM_PROCESSOR}" _arch)
    if(_arch STREQUAL "amd64")
      set(_arch x86_64)
    endif()
    set(CPACK_PACKAGE_NAME cusz)
    set(CPACK_PACKAGE_VERSION "${_package_version}")
    set(_package_file
      "cusz-${_package_version}+rocm${PSZ_ROCM_VERSION}.amd${_package_revision}-${_os}-${_arch}")
    set(CPACK_PACKAGE_FILE_NAME "${_package_file}")
    if(WIN32)
      set(CPACK_GENERATOR ZIP)
      string(APPEND _package_file ".zip")
    else()
      set(CPACK_GENERATOR TXZ)
      string(APPEND _package_file ".tar.xz")
    endif()
    set(CPACK_THREADS 0)
    include(CPack)
    message(STATUS "Package target writes ${_package_file}")
  else()
    message(WARNING "No ROCm release in ${PSZ_ROCM_ROOT}/.info/version; no package target.")
  endif()
endif()
