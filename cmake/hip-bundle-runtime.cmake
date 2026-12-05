# Install-time script (PSZ_HIP_BUNDLE_RUNTIME): copies the ROCm libraries that
# the installed executables and libraries resolve into the install tree. On
# Linux they keep their layout below the ROCm library directory, so their own
# $ORIGIN rpaths (rocm_sysdeps/lib) still resolve; on Windows they go beside
# the executable.

set(_root "$ENV{DESTDIR}${CMAKE_INSTALL_PREFIX}")
get_filename_component(_rocm_dir "${PSZ_ROCM_RUNTIME}" DIRECTORY)
get_filename_component(_rocm_real "${_rocm_dir}" REALPATH)

if(WIN32)
  file(GLOB _exes "${_root}/${PSZ_INSTALL_BINDIR}/*.exe")
  file(GLOB _libs "${_root}/${PSZ_INSTALL_BINDIR}/*.dll")
  set(_search "${_root}/${PSZ_INSTALL_BINDIR}" "${_rocm_dir}")
else()
  file(GLOB _exes "${_root}/${PSZ_INSTALL_BINDIR}/*")
  file(GLOB _libs "${_root}/${PSZ_INSTALL_LIBDIR}/*.so*")
  set(_search "${_root}/${PSZ_INSTALL_LIBDIR}" "${_rocm_dir}")
endif()

if(NOT WIN32)
  # clang also records the absolute ROCm library paths of the build machine.
  foreach(_bin IN LISTS _exes _libs)
    if(NOT IS_SYMLINK "${_bin}")
      file(RPATH_SET FILE "${_bin}" NEW_RPATH "${PSZ_INSTALL_RPATH}")
    endif()
  endforeach()
endif()

file(GET_RUNTIME_DEPENDENCIES
  EXECUTABLES ${_exes}
  LIBRARIES ${_libs}
  DIRECTORIES ${_search}
  PRE_EXCLUDE_REGEXES "^api-ms-" "^ext-ms-"
  RESOLVED_DEPENDENCIES_VAR _deps
  UNRESOLVED_DEPENDENCIES_VAR _unresolved
)

foreach(_dep IN LISTS _deps)
  get_filename_component(_real "${_dep}" REALPATH)
  string(FIND "${_real}" "${_rocm_real}/" _at)
  if(NOT _at EQUAL 0)
    continue()
  endif()
  if(WIN32)
    set(_dest "${_root}/${PSZ_INSTALL_BINDIR}")
  else()
    file(RELATIVE_PATH _rel "${_rocm_real}" "${_real}")
    get_filename_component(_sub "${_rel}" DIRECTORY)
    set(_dest "${_root}/${PSZ_INSTALL_LIBDIR}")
    if(_sub)
      string(APPEND _dest "/${_sub}")
    endif()
  endif()
  # Install under the name the binaries ask for (the soname), not the target
  # of its symlink chain.
  get_filename_component(_name "${_dep}" NAME)
  file(MAKE_DIRECTORY "${_dest}")
  message(STATUS "Bundling: ${_dest}/${_name}")
  file(COPY_FILE "${_real}" "${_dest}/${_name}" ONLY_IF_DIFFERENT)
endforeach()
