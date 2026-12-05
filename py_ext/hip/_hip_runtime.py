"""Loads the ROCm runtime that _psz_comp links, from the ROCm Python packages."""


def preload():
    try:
        import rocm_sdk
    except ImportError:
        # A source build against a system ROCm finds it through the loader path.
        return
    rocm_sdk.initialize_process(preload_shortnames=["amdhip64"])
