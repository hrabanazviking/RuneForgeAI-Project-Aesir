#!/usr/bin/env python3
"""Offline Linux/WSL build and terminal entry. No inference or package installation."""
import argparse
import fcntl
import hashlib
import json
import os
from pathlib import Path
import shutil
import signal
import stat
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parent.parent
BUILD = ROOT / ".aesir" / "launch"
REBUILD = "Run python3 scripts/launch.py --build in this checkout (prepared Pixi environment required)."
RUNTIME_LIBS = ("libKGENCompilerRTShared.so", "libAsyncRTMojoBindings.so",
                "libMSupportGlobals.so", "libAsyncRTRuntimeGlobals.so")


# Backend-explicit accelerator compile targets (A-028 target-flag audit).
# MAX requires an explicit accelerator architecture at compile time on hosts
# whose sources instantiate GPU gates (see A-002/A-003 ledgers); the target is
# a compile-time arch only and never implies accelerator execution.
#   NVIDIA CUDA targets: sm_<digits>   (e.g. sm_89 = Ada Lovelace)
#   AMD ROCm targets:    gfx<digits>   (e.g. gfx1151 = Radeon 8060S, Strix Halo)
NVIDIA_DEFAULT_TARGET = "sm_89"
AMD_DEFAULT_TARGET = "gfx1151"


def valid_target(target):
    return (target.startswith("sm_") and target[3:].isdigit()) or (
        target.startswith("gfx") and target[3:].isdigit())


def default_target():
    # Host-explicit default: an AMD ROCm compute node means the AMD target;
    # an NVIDIA device means the NVIDIA target; otherwise keep the historical
    # NVIDIA default rather than silently assuming AMD.
    if Path("/dev/kfd").exists():
        return AMD_DEFAULT_TARGET
    if Path("/dev/nvidia0").exists() or shutil.which("nvidia-smi"):
        return NVIDIA_DEFAULT_TARGET
    return NVIDIA_DEFAULT_TARGET


def digest(path):
    # Reject special files before opening; nonblocking/no-follow also closes the
    # final-component replacement window for a FIFO or symlink.
    fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK | os.O_NOFOLLOW)
    with os.fdopen(fd, "rb") as stream:
        if not stat.S_ISREG(os.fstat(stream.fileno()).st_mode):
            raise ValueError(f"Not a regular file: {path}")
        value = hashlib.sha256()
        for chunk in iter(lambda: stream.read(1024 * 1024), b""):
            value.update(chunk)
        return value.hexdigest()


def source_fingerprint():
    paths = [ROOT / "pixi.toml", ROOT / "pixi.lock", ROOT / "scripts/launch.py"]
    paths += sorted((ROOT / "aesir_engine").rglob("*.mojo"))
    stub = ROOT / "aesir_engine" / "hailo10h_stub.c"
    if stub.is_file():
        paths.append(stub)
    par_shim = ROOT / "aesir_engine" / "thread_par.c"
    if par_shim.is_file():
        paths.append(par_shim)
    if not (ROOT / "aesir_engine/main.mojo").is_file():
        raise ValueError("Missing aesir_engine/main.mojo; use a complete checkout.")
    value = hashlib.sha256()
    for path in paths:
        value.update(str(path.relative_to(ROOT)).encode() + b"\0")
        value.update(digest(path).encode() + b"\0")
    # Native library search paths can embed the environment's absolute path.
    value.update(str(ROOT).encode())
    return value.hexdigest()


def validate_build():
    try:
        fd = os.open(BUILD / "manifest.json", os.O_RDONLY | os.O_NONBLOCK | os.O_NOFOLLOW)
        with os.fdopen(fd, "r", encoding="utf-8") as stream:
            if not stat.S_ISREG(os.fstat(stream.fileno()).st_mode) or os.fstat(stream.fileno()).st_size > 16384:
                raise ValueError("Invalid launch manifest file")
            manifest = json.load(stream)
        if not isinstance(manifest, dict) or manifest.get("schema") != 1:
            raise ValueError("Unsupported launch manifest")
        if manifest.get("source") != source_fingerprint():
            raise ValueError("Build is stale or checkout has moved")
        binary = BUILD / "aesir"
        if manifest.get("binary") != digest(binary):
            raise ValueError("Build executable checksum mismatch")
        if not os.access(binary, os.X_OK):
            raise ValueError("Build executable permission is missing")
        for name in RUNTIME_LIBS:
            if not (ROOT / ".pixi/envs/default/lib" / name).is_file():
                raise ValueError(f"Prepared runtime library missing: {name}")
        return binary
    except (OSError, ValueError) as error:
        raise ValueError(f"Local build unavailable: {error}. {REBUILD}") from error


def prepare_hailo_bridge(temp):
    """Stages libaesir_hailo10h.so for the launcher link and returns its path.

    The canonical binary references the aesir_hailo10h_* C ABI. A real
    bridge built by scripts/build_hailo10h.sh (work/libaesir_hailo10h.so,
    or $AESIR_HAILO_LIB_DIR) is preferred. On machines without HailoRT
    the fail-closed stub (aesir_engine/hailo10h_stub.c) is compiled
    instead, so the launcher build succeeds and Hailo commands report
    the backend as unavailable at runtime rather than failing to link.
    """
    candidates = []
    env_dir = os.environ.get("AESIR_HAILO_LIB_DIR")
    if env_dir:
        candidates.append(Path(env_dir) / "libaesir_hailo10h.so")
    candidates.append(ROOT / "work" / "libaesir_hailo10h.so")
    staged = Path(temp) / "libaesir_hailo10h.so"
    for candidate in candidates:
        if candidate.is_file():
            shutil.copyfile(candidate, staged)
            return staged
    compiler = shutil.which("cc") or shutil.which("gcc")
    if not compiler:
        raise ValueError(
            "Hailo bridge unavailable and no C compiler found to build "
            "the fail-closed stub; previous build preserved."
        )
    status = subprocess.run(
        [compiler, "-std=c11", "-fPIC", "-shared",
         str(ROOT / "aesir_engine" / "hailo10h_stub.c"), "-o", str(staged)]
    ).returncode
    if status:
        raise ValueError("Hailo bridge stub build failed; previous build preserved.")
    return staged


def prepare_par_bridge(temp):
    """Stages libaesir_par.so (the pthread parallel-for shim) for the link.

    A prebuilt library (work/libaesir_par.so, or $AESIR_PAR_LIB_DIR) is
    preferred; otherwise aesir_engine/thread_par.c is compiled with the
    host C compiler, mirroring prepare_hailo_bridge. The engine's CPU
    GEMM paths degrade to serial execution if the shim misbehaves at
    runtime, but the canonical binary links against it, so a build
    without any way to produce it fails here rather than at link time.
    """
    candidates = []
    env_dir = os.environ.get("AESIR_PAR_LIB_DIR")
    if env_dir:
        candidates.append(Path(env_dir) / "libaesir_par.so")
    candidates.append(ROOT / "work" / "libaesir_par.so")
    staged = Path(temp) / "libaesir_par.so"
    for candidate in candidates:
        if candidate.is_file():
            shutil.copyfile(candidate, staged)
            return staged
    compiler = shutil.which("cc") or shutil.which("gcc")
    if not compiler:
        raise ValueError(
            "Parallel-for shim unavailable and no C compiler found to "
            "build it; previous build preserved."
        )
    status = subprocess.run(
        [compiler, "-std=c11", "-O2", "-fPIC", "-shared",
         str(ROOT / "aesir_engine" / "thread_par.c"), "-o", str(staged),
         "-lpthread"]
    ).returncode
    if status:
        raise ValueError("Parallel-for shim build failed; previous build preserved.")
    return staged


def build(target):
    pixi = shutil.which("pixi")
    if not pixi:
        candidate = Path.home() / ".pixi/bin/pixi"
        if candidate.is_file() and os.access(candidate, os.X_OK):
            pixi = str(candidate)
    if not pixi:
        raise ValueError("Pixi is missing. Prepare the documented Linux/WSL environment while connected; nothing was installed.")
    if not (ROOT / ".pixi/envs/default/bin/mojo").is_file():
        raise ValueError("Mojo environment is missing. Prepare this checkout's Pixi environment while connected; nothing was installed.")
    BUILD.mkdir(parents=True, exist_ok=True)
    with (BUILD / "build.lock").open("a+b") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        before = source_fingerprint()
        with tempfile.TemporaryDirectory(prefix="staging-", dir=BUILD) as temp:
            binary = Path(temp) / "aesir"
            bridge = prepare_hailo_bridge(temp)
            par_lib = prepare_par_bridge(temp)
            command = [pixi, "run", "--frozen", "--no-install", "--offline",
                       "--executable", "mojo", "build", "--target-accelerator",
                       target, "-I", str(ROOT),
                       "-Xlinker", f"-L{temp}", "-Xlinker", "-laesir_hailo10h",
                       "-Xlinker", "-laesir_par",
                       "-Xlinker", "-rpath", "-Xlinker", "$ORIGIN",
                       "aesir_engine/main.mojo", "-o", str(binary)]
            process = subprocess.Popen(command, cwd=ROOT, start_new_session=True)
            try:
                status = process.wait()
            except BaseException:
                # Compiler descendants belong to this isolated build group.
                # Kill/reap before staging cleanup, never a caller's process.
                try:
                    os.killpg(process.pid, signal.SIGKILL)
                except ProcessLookupError:
                    pass
                process.wait()
                raise
            if status:
                raise ValueError(f"Build failed (exit {status}); previous build preserved.")
            if before != source_fingerprint():
                raise ValueError("Source changed during build; previous build preserved. Retry after edits settle.")
            manifest = {"schema": 1, "source": before, "binary": digest(binary), "target": target}
            staged_manifest = Path(temp) / "manifest.json"
            staged_manifest.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
            # A crash between these replacements leaves a mismatched pair that
            # launch refuses. This is a local cache, not a durable model store.
            os.replace(binary, BUILD / "aesir")
            os.replace(bridge, BUILD / "libaesir_hailo10h.so")
            os.replace(par_lib, BUILD / "libaesir_par.so")
            os.replace(staged_manifest, BUILD / "manifest.json")
    print(f"Built and recorded local executable: {BUILD / 'aesir'}")


def main():
    # Detached callers can inherit SIG_IGN. Build cancellation needs KeyboardInterrupt.
    if signal.getsignal(signal.SIGINT) == signal.SIG_IGN:
        signal.signal(signal.SIGINT, signal.default_int_handler)
    parser = argparse.ArgumentParser(description=__doc__, epilog="Pass app options after --. Relative app paths resolve from this checkout.")
    parser.add_argument("--build", action="store_true", help="compile locally without installing or downloading")
    parser.add_argument("--target", default=default_target(), help="accelerator compile target: sm_<n> for NVIDIA CUDA or gfx<n> for AMD ROCm (default: host-detected, gfx1151 on AMD hosts, sm_89 on NVIDIA hosts)")
    parser.add_argument("--check", action="store_true", help="verify freshness and checksum without starting the app")
    parser.add_argument("args", nargs=argparse.REMAINDER)
    options = parser.parse_args()
    args = options.args[1:] if options.args[:1] == ["--"] else options.args
    if options.build and (options.check or args):
        parser.error("--build cannot be combined with --check or app arguments")
    if options.check and args:
        parser.error("--check cannot be combined with app arguments")
    if not valid_target(options.target):
        parser.error("--target must name a backend target: sm_<n> for NVIDIA CUDA (e.g. sm_89) or gfx<n> for AMD ROCm (e.g. gfx1151)")
    try:
        if options.build:
            build(options.target)
            return 0
        binary = validate_build()
        if options.check:
            print("Local build fingerprint and executable checksum match; inference is not tested.")
            return 0
        # Replace the launcher so terminal descriptors, signal handling and exit
        # status belong entirely to the existing native application.
        os.chdir(ROOT)
        os.execv(binary, [str(binary), *args])
    except (OSError, ValueError) as error:
        print(f"Aesir launcher: {error}", file=sys.stderr)
        print("If the loader reports missing shared libraries, restore this checkout's prepared Pixi runtime; see docs/LOCAL_LAUNCH.md.", file=sys.stderr)
        return 1


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        print("Build/launch cancelled.", file=sys.stderr)
        sys.exit(130)
