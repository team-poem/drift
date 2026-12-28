"""Prepare Microsoft's x64 WebView2 loader for MinGW."""
import hashlib
import pathlib
import subprocess
import sys
import zipfile

root = pathlib.Path(sys.argv[1])
package = root / "web.zip"
if not package.exists():
    subprocess.run(["curl", "-fsSL", "https://api.nuget.org/v3-flatcontainer/microsoft.web.webview2/"
                    "1.0.2903.40/microsoft.web.webview2.1.0.2903.40.nupkg", "-o", str(package)], check=True)
if hashlib.sha256(package.read_bytes()).hexdigest() != "ef128016dd1e51c59178c827ed5b8aa3322c57afa8675d930f8109505542ad74":
    sys.exit("Invalid WebView2 SDK archive")
with zipfile.ZipFile(package) as archive:
    (root / "WebView2Loader.dll").write_bytes(archive.read("build/native/x64/WebView2Loader.dll"))
    header = archive.read("build/native/include/WebView2.h")
    (root / "WebView2.h").write_bytes(header.replace(b"EventToken.h", b"eventtoken.h"))
