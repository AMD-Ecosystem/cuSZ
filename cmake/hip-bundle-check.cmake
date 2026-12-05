# Test for PSZ_HIP_BUNDLE_RUNTIME: installs the build tree twice into the same
# empty prefix, then checks that every bundled ROCm library is still identical
# to the ROCm file it was copied from and that the installed cusz starts.
#   cmake -DBUILD_DIR=<build> -DPREFIX=<scratch prefix> -DBINDIR=bin -DLIBDIR=lib -DPSZ_ROCM_RUNTIME=<libamdhip64> -P hip-bundle-check.cmake

file(REMOVE_RECURSE "${PREFIX}")
foreach(_pass 1 2)
  execute_process(
    COMMAND "${CMAKE_COMMAND}" --install "${BUILD_DIR}" --prefix "${PREFIX}"
    OUTPUT_QUIET
    RESULT_VARIABLE _rc)
  if(NOT _rc EQUAL 0)
    message(FATAL_ERROR "install ${_pass} into ${PREFIX} failed: ${_rc}")
  endif()
endforeach()

get_filename_component(_rocm_dir "${PSZ_ROCM_RUNTIME}" DIRECTORY)
get_filename_component(_rocm_real "${_rocm_dir}" REALPATH)
file(GLOB_RECURSE _files LIST_DIRECTORIES false RELATIVE "${PREFIX}/${LIBDIR}" "${PREFIX}/${LIBDIR}/*.so*")
set(_checked 0)
foreach(_rel IN LISTS _files)
  if(NOT EXISTS "${_rocm_real}/${_rel}")
    continue()
  endif()
  file(SHA256 "${PREFIX}/${LIBDIR}/${_rel}" _got)
  file(SHA256 "${_rocm_real}/${_rel}" _want)
  if(NOT _got STREQUAL _want)
    message(FATAL_ERROR "${PREFIX}/${LIBDIR}/${_rel} differs from ${_rocm_real}/${_rel} after a second install")
  endif()
  math(EXPR _checked "${_checked} + 1")
endforeach()
if(_checked EQUAL 0)
  message(FATAL_ERROR "no bundled ROCm library found in ${PREFIX}/${LIBDIR}")
endif()

execute_process(
  COMMAND "${CMAKE_COMMAND}" -E env --unset=LD_LIBRARY_PATH "${PREFIX}/${BINDIR}/cusz" --version
  RESULT_VARIABLE _rc
  OUTPUT_VARIABLE _out
  ERROR_VARIABLE _out)
if(NOT _rc EQUAL 0)
  message(FATAL_ERROR "${PREFIX}/${BINDIR}/cusz --version failed (${_rc}): ${_out}")
endif()
message(STATUS "${_checked} bundled ROCm libraries unchanged; cusz --version: ${_out}")
