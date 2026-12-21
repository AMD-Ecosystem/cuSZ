# Included before project() for the HIP backend. With no CMAKE_HIP_ARCHITECTURES
# (or HIPARCHS) given, CMake builds for the GPUs that rocm_agent_enumerator
# reports, which ROCm on Windows does not have; there, amdgpu-arch beside the
# HIP compiler reports them.

if(WIN32 AND NOT DEFINED CMAKE_HIP_ARCHITECTURES AND NOT DEFINED ENV{HIPARCHS})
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
