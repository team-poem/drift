"""Package Windows and Linux builds or their source files for release."""
import argparse
import hashlib
from pathlib import Path
import struct
import tarfile
import zipfile

from version import version

root = Path(__file__).resolve().parents[1]
desktop = root / "Desktop"
platforms = ("windows-x64", "linux-x64", "linux-arm64", "desktop-source")


def check_platform(binary, platform):
    header = binary.read_bytes()[:4096]
    if platform == "windows-x64":
        offset = struct.unpack_from("<I", header, 60)[0]
        if header[:2] == b"MZ" and header[offset:offset+6] == b"PE\0\0d\x86":
            return
    else:
        machine = 183 if platform == "linux-arm64" else 62
        if header[:6] == b"\x7fELF\x02\x01" and struct.unpack_from("<H", header, 18)[0] == machine:
            return
    raise SystemExit(f"{binary} does not match {platform}")


def package(platform, out, binary):
    name = f"Drift-{version}-{platform}"
    files = {"LICENSE": root / "LICENSE", "NOTICE": root / "NOTICE"}
    if platform == "desktop-source":
        for file in desktop.iterdir():
            if file.is_file() and (file.name in {".clang-format", "Makefile"}
                    or file.suffix in {".inc", ".hpp", ".h", ".c", ".cpp", ".txt", ".rc", ".manifest",
                                       ".js", ".ico", ".png", ".sh", ".md", ".py"}):
                files["Desktop/" + file.name] = file
        files["Source/Info.plist"] = root / "Source/Info.plist"
        for header in ("Harbor", "Voyage", "MarketArt", "Reef", "AgentStore", "AgentActivity", "Glance", "Whale", "Breach", "LifeArt", "Shark", "Cetacean", "Companion", "Gesture", "Steering", "Ambient", "LivingOcean", "Stroke", "Course", "WorkArea", "Encounters", "School", "FeedingStroke"):
            key = f"Source/{header}.h"
            files[key] = root / key
    else:
        executable = "Drift.exe" if platform == "windows-x64" else "drift"
        binary = binary or root / "build" / "desktop" / platform.split("-")[0] / executable
        check_platform(binary, platform)
        files[executable] = binary
        files["README.txt"] = desktop / "README.md"
        files["JSON-LICENSE.txt"] = desktop / "JSON-LICENSE.txt"
        if platform.startswith("linux"):
            files["drift.png"] = desktop / "drift.png"
            files["install.sh"] = desktop / "install.sh"
    out.mkdir(parents=True, exist_ok=True)
    if platform.startswith("linux"):
        dest = out / (name + ".tar.gz")
        with tarfile.open(dest, "x:gz", format=tarfile.USTAR_FORMAT) as archive:
            for key, file in sorted(files.items()):
                info = tarfile.TarInfo(name + "/" + key)
                info.size = file.stat().st_size
                info.mode = 0o755 if key in {"install.sh", "drift"} else 0o644
                info.mtime = int(file.stat().st_mtime)
                with file.open("rb") as source:
                    archive.addfile(info, source)
    else:
        dest = out / (name + ".zip")
        with zipfile.ZipFile(dest, "x", zipfile.ZIP_DEFLATED) as archive:
            for key, file in sorted(files.items()):
                archive.write(file, name + "/" + key)
    print(hashlib.sha256(dest.read_bytes()).hexdigest(), dest.name, sep="  ")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("target", choices=platforms)
    parser.add_argument("--binary", type=Path)
    parser.add_argument("--out", type=Path, default=root / "build" / "packages")
    args = parser.parse_args()
    package(args.target, args.out, args.binary)
