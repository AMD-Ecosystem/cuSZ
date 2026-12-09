# Install-time script (PSZ_HIP_BUNDLE_RUNTIME): copies the ROCm libraries that
# the installed executables and libraries resolve into the install tree. On
# Linux they keep their layout below the ROCm library directory, so their own
# $ORIGIN rpaths (rocm_sysdeps/lib) still resolve; on Windows they go beside
# the executable, with amd_comgr, which the HIP runtime loads. The license
# files of the bundled ROCm components, and of the ROCm headers compiled into
# the libraries, go to licenses/, together with a folder for each subfolder of
# PSZ_EXTRA_LICENSE_DIR (see below).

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
else()
  # The system directory, where the display driver installs its own amdhip64
  # and rocm_kpack, is searched before DIRECTORIES, so each dependency is
  # bundled from the ROCm directory by name, wherever it resolved, and so is
  # every DLL of the ROCm directory those copies import (their imports resolve
  # beside them first). The HIP runtime loads amd_comgr at run time, so no
  # import names it.
  set(_from_rocm "")
  foreach(_dep IN LISTS _deps _unresolved)
    get_filename_component(_name "${_dep}" NAME)
    if(EXISTS "${_rocm_dir}/${_name}")
      list(APPEND _from_rocm "${_rocm_dir}/${_name}")
    endif()
  endforeach()
  file(GLOB _comgr "${_rocm_dir}/amd_comgr*.dll")
  list(APPEND _from_rocm ${_comgr})
  set(_deps "")
  if(_from_rocm)
    string(REGEX REPLACE "([][+.*?()^$|\\])" "\\\\\\1" _rocm_re "${_rocm_dir}")
    file(GET_RUNTIME_DEPENDENCIES
      LIBRARIES ${_from_rocm}
      DIRECTORIES "${_rocm_dir}"
      PRE_EXCLUDE_REGEXES "^api-ms-" "^ext-ms-"
      POST_INCLUDE_REGEXES "^${_rocm_re}/"
      POST_EXCLUDE_REGEXES "."
      RESOLVED_DEPENDENCIES_VAR _deps
    )
  endif()
  list(APPEND _deps ${_from_rocm})
  list(REMOVE_DUPLICATES _deps)
endif()

get_filename_component(_bundle_real "${_bundle_dir}" REALPATH)
set(_bundled "")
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
  list(APPEND _bundled "${_name}")
endforeach()

# License files: ROCm keeps them in share/doc/<component> of the ROCm root and,
# for the runtime libraries, of the directory above the runtime's lib.
set(_doc_dirs "${PSZ_ROCM_ROOT}/share/doc" "${_rocm_real}/../share/doc")
set(_components ${PSZ_ROCM_HEADER_COMPONENTS})
foreach(_name IN LISTS _bundled)
  string(REGEX REPLACE "^lib" "" _c "${_name}")
  string(REGEX REPLACE "(\\.so.*|\\.dll)$" "" _c "${_c}")
  string(REGEX REPLACE "^rocm_sysdeps_" "" _c "${_c}")
  if(_c MATCHES "^amdhip64")
    set(_c hip)
  elseif(_c MATCHES "^amd_comgr")
    set(_c amd_comgr)
  elseif(_c MATCHES "^hsa-runtime64")
    set(_c rocr)
  endif()
  list(APPEND _components "${_c}")
endforeach()
list(REMOVE_DUPLICATES _components)
foreach(_c IN LISTS _components)
  set(_found FALSE)
  foreach(_d IN LISTS _doc_dirs)
    if(IS_DIRECTORY "${_d}/${_c}")
      file(COPY "${_d}/${_c}" DESTINATION "${_root}/licenses")
      set(_found TRUE)
      break()
    endif()
  endforeach()
  if(NOT _found)
    message(WARNING "The ROCm installation has no license file for ${_c} (share/doc/${_c}).")
  endif()
endforeach()
foreach(_d IN LISTS _doc_dirs)
  if(EXISTS "${_d}/NOTICES.txt")
    file(COPY "${_d}/NOTICES.txt" DESTINATION "${_root}/licenses")
    break()
  endif()
endforeach()
# For each subfolder <name> of PSZ_EXTRA_LICENSE_DIR: if the ROCm root has a
# license folder of the same name in share/doc/<name> or
# lib/rocm_sysdeps/share/doc/<name>, that folder is copied instead of ours;
# otherwise ours is. A name already present in licenses/ is never overwritten.
if(PSZ_EXTRA_LICENSE_DIR)
  file(GLOB _extra LIST_DIRECTORIES true "${PSZ_EXTRA_LICENSE_DIR}/*")
  foreach(_e IN LISTS _extra)
    get_filename_component(_c "${_e}" NAME)
    if(NOT IS_DIRECTORY "${_e}" OR EXISTS "${_root}/licenses/${_c}")
      continue()
    endif()
    set(_src "${_e}")
    foreach(_d "${PSZ_ROCM_ROOT}/share/doc" "${PSZ_ROCM_ROOT}/lib/rocm_sysdeps/share/doc")
      if(IS_DIRECTORY "${_d}/${_c}")
        set(_src "${_d}/${_c}")
        break()
      endif()
    endforeach()
    file(COPY "${_src}" DESTINATION "${_root}/licenses")
  endforeach()
endif()
