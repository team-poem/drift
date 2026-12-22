"""Prepare signed Windows or Linux update assets on the release Mac. Never uploads."""
import argparse
import base64
import hashlib
from pathlib import Path
import plistlib
import subprocess
import tarfile
import tempfile
import zipfile

import package

ACCOUNT = "com.team-poem.drift.release"
TOOLS = package.root / "build" / "Sparkle-2.11.0" / "bin"
LIMIT = 32 * 1024 * 1024


def read_executable(folder, name, windows):
    """Read only the exact executable that users get in the manual package."""
    if windows:
        with zipfile.ZipFile(folder / (name + ".zip")) as archive:
            files = [x for x in archive.infolist() if x.filename == name + "/Drift.exe"]
            if len(files) == 1 and 64 <= files[0].file_size <= LIMIT:
                return archive.read(files[0])
    else:
        with tarfile.open(folder / (name + ".tar.gz"), "r:gz") as archive:
            files = [x for x in archive if x.name == name + "/drift"]
            if len(files) == 1 and files[0].isfile() and 64 <= files[0].size <= LIMIT:
                return archive.extractfile(files[0]).read()
    raise SystemExit(f"Expected exactly one Drift executable up to 32 MiB in {name}.")


def sign(path, expected_key):
    def sparkle(tool, *args):
        return subprocess.check_output(
            [TOOLS / tool, "--account", ACCOUNT, *args], text=True
        ).strip()

    if sparkle("generate_keys", "-p") != expected_key:
        raise SystemExit("The Sparkle account does not match SUPublicEDKey.")
    encoded = sparkle("sign_update", "-p", path)
    signature = base64.b64decode(encoded, validate=True)
    if len(signature) != 64:
        raise SystemExit("Expected an Ed25519 signature from Sparkle.")
    sparkle("sign_update", "--verify", path, encoded)
    return signature


def prepare(target, folder, output, *, sign_update=False):
    version = package.version
    info = plistlib.loads((package.root / "Source" / "Info.plist").read_bytes())
    if info["CFBundleShortVersionString"] != version:
        raise SystemExit("Desktop/package.py and Source/Info.plist have different versions.")
    public = info["SUPublicEDKey"]
    key = base64.b64decode(public, validate=True)
    name = f"Drift-{version}-{target}"
    data = read_executable(folder, name, target == "windows-x64")
    if len(key) != 32 or key not in data or f"Drift {version}\0".encode() not in data:
        raise SystemExit("Check the executable's update public key and --version string.")
    digest = hashlib.sha256(data).hexdigest()
    message = f"com.team-poem.drift\n{name}.bin\n{digest}\n".encode("ascii")
    with tempfile.TemporaryDirectory() as temporary:
        binary = Path(temporary) / (name + ".bin")
        binary.write_bytes(data)
        package.check_platform(binary, target)
        print(digest, binary.name, sep="  ")
        if not sign_update:
            return
        destination = output / name
        if destination.exists() or destination.is_symlink():
            raise SystemExit(f"Choose a new output directory. {destination} already exists.")
        manifest = Path(temporary) / "update.txt"
        manifest.write_bytes(message)
        signature = sign(manifest, public)
        if manifest.read_bytes() != message:
            raise SystemExit("The manifest changed during signing.")
        destination.mkdir(parents=True)
        (destination / binary.name).write_bytes(data)
        (destination / (name + ".update")).write_bytes(message + signature)
        print("Prepared the executable and signed manifest in", destination)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("target", choices=[p for p in package.platforms if p != "desktop-source"])
    parser.add_argument("--packages", type=Path, default=package.root / "build" / "packages")
    parser.add_argument("--out", type=Path, default=package.root / "build" / "updates")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--check", action="store_true", help="Check inputs without signing (default).")
    mode.add_argument("--sign", action="store_true", help="Sign the manifest with the release Keychain account.")
    args = parser.parse_args()
    prepare(args.target, args.packages, args.out, sign_update=args.sign)
