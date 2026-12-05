"""Loads the ROCm runtime that _psz_comp links, from the ROCm Python packages."""

import ctypes
import os
import sys


def _already_loaded(name):
    if sys.platform == "win32":
        kernel32 = ctypes.WinDLL("kernel32", use_last_error=True)
        kernel32.GetModuleHandleW.argtypes = [ctypes.c_wchar_p]
        kernel32.GetModuleHandleW.restype = ctypes.c_void_p
        return bool(kernel32.GetModuleHandleW(name))
    try:
        ctypes.CDLL(name, mode=os.RTLD_NOLOAD | ctypes.RTLD_GLOBAL)
    except OSError:
        return False
    return True


def preload():
    try:
        import rocm_sdk
    except ImportError:
        # A source build against a system ROCm finds it through the loader path.
        return
    # A process must hold one HIP runtime: device pointers allocated by one copy
    # are host pointers to another. If a package imported earlier (CuPy built
    # against another ROCm install) already loaded one, _psz_comp binds to it
    # by soname, so load nothing.
    runtime = rocm_sdk.find_libraries("amdhip64")
    if runtime and _already_loaded(runtime[0].name):
        return
    rocm_sdk.initialize_process(preload_shortnames=["amdhip64"])
