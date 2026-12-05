# Included before project() for the HIP backend. With PSZ_HIP_ALL_TARGETS=ON
# and no CMAKE_HIP_ARCHITECTURES (or HIPARCHS) given, builds for every GPU
# target the ROCm distribution lists in share/therock/dist_info.json.

option(PSZ_HIP_ALL_TARGETS "build for every GPU target of the ROCm distribution" OFF)

if(PSZ_HIP_ALL_TARGETS AND NOT DEFINED CMAKE_HIP_ARCHITECTURES AND NOT DEFINED ENV{HIPARCHS})
  # The ROCm root: the prefix path, ROCM_PATH or HIP_PATH, or the directory of
  # the HIP compiler (<root>/bin or <root>/lib/llvm/bin).
  set(_roots ${CMAKE_PREFIX_PATH})
  foreach(_var CMAKE_PREFIX_PATH ROCM_PATH HIP_PATH)
    if(DEFINED ENV{${_var}})
      if(WIN32)
        list(APPEND _roots $ENV{${_var}})
      else()
        string(REPLACE ":" ";" _paths "$ENV{${_var}}")
        list(APPEND _roots ${_paths})
      endif()
    endif()
  endforeach()
  foreach(_compiler "${CMAKE_HIP_COMPILER}" "$ENV{HIPCXX}")
    if(_compiler)
      get_filename_component(_dir "${_compiler}" DIRECTORY)
      get_filename_component(_dir "${_dir}" DIRECTORY)
      list(APPEND _roots "${_dir}")
      get_filename_component(_dir "${_dir}" DIRECTORY)
      get_filename_component(_dir "${_dir}" DIRECTORY)
      list(APPEND _roots "${_dir}")
    endif()
  endforeach()
  set(_dist_info "")
  foreach(_root IN LISTS _roots)
    if(EXISTS "${_root}/share/therock/dist_info.json")
      set(_dist_info "${_root}/share/therock/dist_info.json")
      break()
    endif()
  endforeach()
  if(NOT _dist_info)
    message(FATAL_ERROR
      "PSZ_HIP_ALL_TARGETS: no share/therock/dist_info.json under ${_roots}. "
      "Set CMAKE_PREFIX_PATH to the ROCm root, or list the targets in CMAKE_HIP_ARCHITECTURES.")
  endif()
  file(READ "${_dist_info}" _json)
  string(JSON _targets GET "${_json}" dist_amdgpu_targets)
  set(CMAKE_HIP_ARCHITECTURES "${_targets}" CACHE STRING "HIP architectures")
  message(STATUS "GPU targets from ${_dist_info}: ${_targets}")
endif()
