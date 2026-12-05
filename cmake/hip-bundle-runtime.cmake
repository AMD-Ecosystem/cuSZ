# Install-time script (PSZ_HIP_BUNDLE_RUNTIME): copies the ROCm libraries that
# the installed executables and libraries resolve into the install tree. On
# Linux they keep their layout below the ROCm library directory, so their own
# $ORIGIN rpaths (rocm_sysdeps/lib) still resolve; on Windows they go beside
# the executable.

set(_root "$ENV{DESTDIR}${CMAKE_INSTALL_PREFIX}")
get_filename_component(_rocm_dir "${PSZ_ROCM_RUNTIME}" DIRECTORY)
get_filename_component(_rocm_real "${_rocm_dir}" REALPATH)

if(WIN32)
  set(_bundle_dir "${_root}/${PSZ_INSTALL_BINDIR}")
  file(GLOB _exes "${_root}/${PSZ_INSTALL_BINDIR}/*.exe")
  file(GLOB _libs "${_root}/${PSZ_INSTALL_BINDIR}/*.dll")
else()
  set(_bundle_dir "${_root}/${PSZ_INSTALL_LIBDIR}")
  file(GLOB _exes "${_root}/${PSZ_INSTALL_BINDIR}/*")
  file(GLOB _libs "${_root}/${PSZ_INSTALL_LIBDIR}/*.so*")
endif()

# Only this project's files, the ones this install run wrote, are inputs and
# get their rpath rewritten. A ROCm library copied by an earlier install into
# the same prefix keeps its own rpath, which its rocm_sysdeps closure needs.
set(_installed_names "")
foreach(_f IN LISTS CMAKE_INSTALL_MANIFEST_FILES)
  get_filename_component(_n "${_f}" NAME)
  list(APPEND _installed_names "${_n}")
endforeach()
foreach(_kind _exes _libs)
  set(_own "")
  foreach(_bin IN LISTS ${_kind})
    get_filename_component(_n "${_bin}" NAME)
    list(FIND _installed_names "${_n}" _i)
    if(NOT IS_SYMLINK "${_bin}" AND NOT IS_DIRECTORY "${_bin}" AND _i GREATER -1)
      list(APPEND _own "${_bin}")
    endif()
  endforeach()
  set(${_kind} ${_own})
endforeach()

file(GET_RUNTIME_DEPENDENCIES
  EXECUTABLES ${_exes}
  LIBRARIES ${_libs}
  DIRECTORIES "${_bundle_dir}" "${_rocm_dir}"
  PRE_EXCLUDE_REGEXES "^api-ms-" "^ext-ms-"
  RESOLVED_DEPENDENCIES_VAR _deps
  UNRESOLVED_DEPENDENCIES_VAR _unresolved
)

if(NOT WIN32)
  # clang also records the absolute ROCm library paths of the build machine.
  foreach(_bin IN LISTS _exes _libs)
    file(RPATH_SET FILE "${_bin}" NEW_RPATH "${PSZ_INSTALL_RPATH}")
  endforeach()
endif()

get_filename_component(_bundle_real "${_bundle_dir}" REALPATH)
foreach(_dep IN LISTS _deps)
  get_filename_component(_real "${_dep}" REALPATH)
  get_filename_component(_name "${_dep}" NAME)
  string(FIND "${_real}" "${_rocm_real}/" _at)
  if(_at EQUAL 0)
    file(RELATIVE_PATH _rel "${_rocm_real}" "${_real}")
  else()
    # Resolved to a copy an earlier install made: refresh it from ROCm.
    string(FIND "${_real}" "${_bundle_real}/" _at)
    list(FIND _installed_names "${_name}" _i)
    if(NOT _at EQUAL 0 OR _i GREATER -1)
      continue()
    endif()
    file(RELATIVE_PATH _rel "${_bundle_real}" "${_real}")
    if(NOT EXISTS "${_rocm_real}/${_rel}")
      continue()
    endif()
    get_filename_component(_real "${_rocm_real}/${_rel}" REALPATH)
    file(RELATIVE_PATH _rel "${_rocm_real}" "${_real}")
  endif()
  set(_dest "${_bundle_dir}")
  if(NOT WIN32)
    get_filename_component(_sub "${_rel}" DIRECTORY)
    if(_sub)
      string(APPEND _dest "/${_sub}")
    endif()
  endif()
  # Install under the name the binaries ask for (the soname), not the target
  # of its symlink chain.
  file(MAKE_DIRECTORY "${_dest}")
  message(STATUS "Bundling: ${_dest}/${_name}")
  file(COPY_FILE "${_real}" "${_dest}/${_name}" ONLY_IF_DIFFERENT)
endforeach()
