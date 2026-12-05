"""Wheel metadata provider for scikit-build-core (provider-path = "hip").

Labels a PSZ_BACKEND=HIP wheel with the ROCm release it is built against: the
version becomes <version>+rocm<X.Y>.amd<rocm_revision>, both read from
cmake/package-version.json, and the dependencies gain rocm>=X.Y,<X.(Y+1).
"""

import json
import os
import re
from pathlib import Path


def _rocm_roots():
    for var in ("CMAKE_PREFIX_PATH", "ROCM_PATH", "HIP_PATH"):
        for path in os.environ.get(var, "").split(os.pathsep):
            if path:
                yield Path(path)
    # <root>/bin/amdclang++ or <root>/lib/llvm/bin/clang++
    parents = list(Path(os.environ.get("HIPCXX", "")).parents)
    yield from parents[1:4:2]


def _rocm_release():
    version = None
    for root in _rocm_roots():
        info = root / ".info" / "version"
        if info.is_file():
            version = info.read_text().strip()
            break
    if version is None:
        try:
            from importlib.metadata import version as dist_version

            version = dist_version("rocm")
        except Exception:
            pass
    if version is None and Path("/opt/rocm/.info/version").is_file():
        version = Path("/opt/rocm/.info/version").read_text().strip()
    match = re.match(r"(\d+)\.(\d+)", version or "")
    if not match:
        raise RuntimeError(
            "PSZ_BACKEND=HIP: cannot tell the ROCm version (<ROCm root>/.info/version); "
            "set CMAKE_PREFIX_PATH to the ROCm root"
        )
    return int(match.group(1)), int(match.group(2))


def dynamic_metadata(field, settings=None, project=None):
    major, minor = _rocm_release()
    if field == "version":
        package = json.loads(
            (Path(__file__).parents[2] / "cmake" / "package-version.json").read_text()
        )
        return f"{package['version']}+rocm{major}.{minor}.amd{int(package['rocm_revision'])}"
    if field == "dependencies":
        base = list((settings or {}).get("base", []))
        return base + [f"rocm>={major}.{minor},<{major}.{minor + 1}"]
    raise RuntimeError(f"rocm_metadata cannot provide {field}")
