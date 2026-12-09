# Included before project() for the HIP backend. With PSZ_HIP_ALL_TARGETS=ON
# and no CMAKE_HIP_ARCHITECTURES (or HIPARCHS) given, builds for every GPU
# target the ROCm distribution lists in share/therock/dist_info.json; with
# neither on Windows, for the GPUs of the build machine, as on Linux.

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

# Otherwise CMake builds for the GPUs that rocm_agent_enumerator reports, which
# ROCm on Windows does not have; there, amdgpu-arch beside the HIP compiler
# reports them.
if(WIN32 AND NOT PSZ_HIP_ALL_TARGETS AND NOT DEFINED CMAKE_HIP_ARCHITECTURES
   AND NOT DEFINED ENV{HIPARCHS})
  set(_hints "")
  foreach(_compiler "${CMAKE_HIP_COMPILER}" "$ENV{HIPCXX}")
    if(_compiler)
      get_filename_component(_dir "${_compiler}" DIRECTORY)
      list(APPEND _hints "${_dir}")
    endif()
  endforeach()
  foreach(_root ${CMAKE_PREFIX_PATH} $ENV{CMAKE_PREFIX_PATH} $ENV{ROCM_PATH} $ENV{HIP_PATH})
    list(APPEND _hints "${_root}/lib/llvm/bin")
  endforeach()
  find_program(_amdgpu_arch amdgpu-arch HINTS ${_hints} NO_CACHE)
  if(_amdgpu_arch)
    execute_process(COMMAND "${_amdgpu_arch}"
      RESULT_VARIABLE _rc OUTPUT_VARIABLE _out ERROR_QUIET OUTPUT_STRIP_TRAILING_WHITESPACE)
    if(_rc EQUAL 0 AND _out)
      string(REGEX REPLACE "[\r\n]+" ";" _targets "${_out}")
      list(REMOVE_DUPLICATES _targets)
      set(CMAKE_HIP_ARCHITECTURES "${_targets}" CACHE STRING "HIP architectures")
      message(STATUS "GPU targets of this machine: ${_targets}")
    endif()
  endif()
endif()
