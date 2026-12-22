"""Emit compiler and Windows resource constants from Drift's app metadata."""
from pathlib import Path
import plistlib
import re

info = plistlib.loads((Path(__file__).resolve().parents[1] / "Source/Info.plist").read_bytes())
version = info["CFBundleShortVersionString"]
build = info["CFBundleVersion"]
if not re.fullmatch(r"(?:0|[1-9][0-9]*)" + r"(?:\.(?:0|[1-9][0-9]*)){2}", version):
    raise ValueError("Expected a three-part version")
if not re.fullmatch("[1-9][0-9]*", build) or max(map(int, [*version.split("."), build])) > 65535:
    raise ValueError("Version fields and build must fit in a Windows VERSIONINFO word")

if __name__ == "__main__":
    print(f'#define DRIFT_VERSION "{version}"')
    print(f'#define DRIFT_AGENT_W L"Drift/{version}"')
    print(f'#define DRIFT_COMPONENTS {version.replace(".", ",")}')
    print(f'#define DRIFT_FILE_VERSION DRIFT_COMPONENTS,{build}')
    print(f'#define DRIFT_FILE_STRING "{version}.{build}"')
