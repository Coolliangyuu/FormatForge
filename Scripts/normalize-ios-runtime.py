#!/usr/bin/env python3
"""Normalize system Swift references and validate the entire iOS bundle.

Vendor frameworks target iOS 12.1 and use @rpath for a system Swift overlay.
The app targets iOS 27, where that overlay is supplied by the OS. An absolute
system install name also works when a host (e.g. LiveContainer) dlopens the app.
"""
import argparse
import json
import plistlib
import struct
import subprocess
from pathlib import Path

MAGIC_64 = 0xFEEDFACF
CPU_ARM64 = 0x0100000C
DEPENDENCY_COMMANDS = {0xC, 0x80000018, 0x8000001F, 0x20, 0x80000023}
MACHO_MAGICS = {b"\xcf\xfa\xed\xfe", b"\xca\xfe\xba\xbe", b"\xca\xfe\xba\xbf"}
REQUIRED_FRAMEWORKS = {"ffmpegkit", "libavcodec", "libavdevice", "libavfilter", "libavformat", "libavutil", "libswresample", "libswscale"}
SYSTEM_SWIFT = {"@rpath/libswiftCoreMedia.dylib": "/usr/lib/swift/libswiftCoreMedia.dylib"}


def inspect(binary):
    data = binary.read_bytes()
    if len(data) < 32 or data[:4] not in MACHO_MAGICS:
        return None
    base = 0
    container = "thin-arm64"
    if data[:4] in {b"\xca\xfe\xba\xbe", b"\xca\xfe\xba\xbf"}:
        _, slices = struct.unpack_from(">II", data)
        if slices != 1:
            raise RuntimeError(f"Expected a single iOS device architecture: {binary.name}, slices={slices}")
        if data[:4] == b"\xca\xfe\xba\xbe":
            cpu, _, base, slice_size, _ = struct.unpack_from(">iiIII", data, 8)
        else:
            cpu, _, base, slice_size, _, _ = struct.unpack_from(">iiQQII", data, 8)
        if cpu != CPU_ARM64 or base + slice_size > len(data):
            raise RuntimeError(f"Invalid iOS device universal image: {binary.name}")
        container = "universal-single-arm64"
    _, cpu, _, kind, count, command_bytes, _, _ = struct.unpack_from("<IiiIIIII", data, base)
    if struct.unpack_from("<I", data, base)[0] != MAGIC_64:
        raise RuntimeError(f"Invalid ARM64 Mach-O slice: {binary.name}")
    if cpu != CPU_ARM64 or kind not in {2, 6, 8}:
        raise RuntimeError(f"Unexpected executable architecture/type: {binary.name}")
    dependencies, rpaths = [], []
    platform = None
    offset = base + 32
    limit = offset + command_bytes
    if limit > len(data):
        raise RuntimeError(f"Truncated Mach-O header: {binary.name}")
    for _ in range(count):
        command, size = struct.unpack_from("<II", data, offset)
        if size < 8 or offset + size > limit:
            raise RuntimeError(f"Invalid Mach-O load command: {binary.name}")
        if command in DEPENDENCY_COMMANDS or command == 0x8000001C:
            start = struct.unpack_from("<I", data, offset + 8)[0]
            if start >= size:
                raise RuntimeError(f"Invalid load-command string: {binary.name}")
            value = data[offset + start:offset + size].split(b"\0", 1)[0].decode()
            (rpaths if command == 0x8000001C else dependencies).append(value)
        if command == 0x32:
            platform = struct.unpack_from("<I", data, offset + 8)[0]
        offset += size
    if platform != 2:
        raise RuntimeError(f"Expected iPhoneOS binary: {binary.name}, platform={platform}")
    return {"container": container, "dependencies": dependencies, "rpaths": rpaths}


def edit(*args):
    process = subprocess.run(["install_name_tool", *args], capture_output=True, text=True)
    if process.returncode:
        raise RuntimeError(process.stderr.strip() or process.stdout.strip())


def normalize(app, check_only=False):
    info = plistlib.loads((app / "Info.plist").read_bytes())
    main = app / info["CFBundleExecutable"]
    binaries = []
    for path in sorted(app.rglob("*")):
        if not path.is_file():
            continue
        with path.open("rb") as stream:
            if stream.read(4) not in MACHO_MAGICS:
                continue
        if inspect(path) is not None:
            binaries.append(path)
    if main not in binaries:
        raise RuntimeError("Main application binary was not found")
    for name in REQUIRED_FRAMEWORKS:
        required = app / "Frameworks" / f"{name}.framework" / name
        if required not in binaries:
            raise RuntimeError(f"Required framework was not inspected: {name}")
    changes = []
    if not check_only:
        for binary in binaries:
            original = inspect(binary)
            for old, new in SYSTEM_SWIFT.items():
                if old in original["dependencies"]:
                    edit("-change", old, new, str(binary))
                    changes.append({"binary": str(binary.relative_to(app)), "from": old, "to": new})
            additions = ["/usr/lib/swift"]
            if binary == main:
                additions += ["@loader_path/Frameworks", "@executable_path/Frameworks"]
            elif binary.parent.suffix == ".framework":
                additions += ["@loader_path/.."]
            elif binary.parent == app / "Frameworks":
                additions += ["@loader_path"]
            for rpath in additions:
                if rpath not in original["rpaths"]:
                    edit("-add_rpath", rpath, str(binary))
    report = []
    for binary in binaries:
        state = inspect(binary)
        if "/usr/lib/swift" not in state["rpaths"]:
            raise RuntimeError(f"System Swift search path is missing: {binary.relative_to(app)}")
        if binary == main and "@loader_path/Frameworks" not in state["rpaths"]:
            raise RuntimeError("Main binary is missing a dlopen-safe framework search path")
        if binary.parent.suffix == ".framework" and "@loader_path/.." not in state["rpaths"]:
            raise RuntimeError(f"Framework is missing its sibling search path: {binary.relative_to(app)}")
        for dependency in state["dependencies"]:
            if dependency in SYSTEM_SWIFT:
                raise RuntimeError(f"Unnormalized system Swift dependency: {binary.relative_to(app)} -> {dependency}")
            if dependency.startswith("@rpath/"):
                relative = dependency[len("@rpath/"):]
                candidates = [app / "Frameworks" / relative, app / relative]
                if not any(path.is_file() for path in candidates):
                    raise RuntimeError(f"Unresolved bundled dependency: {binary.relative_to(app)} -> {dependency}")
            elif dependency.startswith("@loader_path/"):
                candidate = binary.parent / dependency[len("@loader_path/"):]
                if not candidate.is_file():
                    raise RuntimeError(f"Unresolved loader dependency: {binary.relative_to(app)} -> {dependency}")
            elif not dependency.startswith(("/usr/lib/", "/System/Library/")):
                raise RuntimeError(f"Nonportable dependency: {binary.relative_to(app)} -> {dependency}")
        report.append({"binary": str(binary.relative_to(app)), **state})
    return {"bundle_identifier": info["CFBundleIdentifier"], "version": info["CFBundleShortVersionString"], "build": info["CFBundleVersion"], "normalized_system_references": changes, "binaries": report, "result": "PASS"}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("app", type=Path)
    parser.add_argument("--check-only", action="store_true")
    parser.add_argument("--report", type=Path)
    args = parser.parse_args()
    try:
        result = normalize(args.app.resolve(), args.check_only)
    except Exception as error:
        parser.exit(1, f"iOS runtime dependency check failed: {error}\n")
    if args.report:
        args.report.parent.mkdir(parents=True, exist_ok=True)
        args.report.write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n")
    print(f"iOS runtime dependency check: PASS ({len(result['binaries'])} Mach-O binaries, {len(result['normalized_system_references'])} system references normalized)")


if __name__ == "__main__":
    main()
