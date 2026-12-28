"""Build Drift on a Mac. Only --publish can create a GitHub release."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import shutil
import subprocess
import sys
import tempfile
import time
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
REPO = "team-poem/drift"
URL = f"https://github.com/{REPO}"
API = f"repos/{REPO}"
PLIST = "Source/Info.plist"
VERSION_FILES = (PLIST, "README.md", "Source/README.md")
TARGETS = {"windows-x64": "amd64/Drift.exe", "linux-x64": "amd64/drift",
           "linux-arm64": "arm64/drift"}
CHECKS = "SHA256SUMS"


def require(ok, reason):
    if not ok:
        raise SystemExit(reason)


def run(*args, cwd=ROOT, capture=False, env=None):
    result = subprocess.run(args, cwd=cwd, check=True, env=env, text=True,
                            stdout=subprocess.PIPE if capture else None)
    return result.stdout.strip() if capture else None


def git(*args):
    return run("git", *args, capture=True)


def api(path, *args):
    return json.loads(run("gh", "api", "--hostname", "github.com", API + path, *args, capture=True))


def version_tuple(s):
    require(re.fullmatch(r"(?:0|[1-9][0-9]{0,4})(?:\.(?:0|[1-9][0-9]{0,4})){2}", s),
            f"Invalid release version {s!r}")
    numbers = tuple(map(int, s.split(".")))
    require(max(numbers) <= 65535, "Version fields must fit in 16 bits.")
    return numbers


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def bump(src, version):
    plist = src / PLIST
    data = plistlib.loads(plist.read_bytes())
    old = data["CFBundleShortVersionString"]
    build = int(data["CFBundleVersion"]) + 1
    require(version_tuple(version) > version_tuple(old) and version_tuple(version) >= (0, 3, 4),
            f"Choose a version above {old}, starting with 0.3.4.")
    require(build <= 65535, "Windows build number exceeds 65535.")
    xml = plist.read_text()
    for field, value in (("CFBundleShortVersionString", version), ("CFBundleVersion", str(build))):
        xml, count = re.subn(f"(<key>{field}</key>\\s*<string>)[^<]*(</string>)",
                             lambda m: m[1] + value + m[2], xml)
        require(count == 1, f"Could not set {field}.")
    plist.write_text(xml)
    readme = src / "README.md"
    text = readme.read_text()
    for before, after in [
        (f"## Download Drift {old}", f"## Download Drift {version}"),
        ("#download-drift-" + old.replace(".", ""), "#download-drift-" + version.replace(".", "")),
        (f"releases/download/v{old}/Drift-{old}", f"releases/download/v{version}/Drift-{version}"),
        (f"releases/tag/v{old})", f"releases/tag/v{version})"),
    ]:
        require(before in text, f"Missing release link or heading: {before}")
        text = text.replace(before, after)
    readme.write_text(text)
    guide = src / "Source/README.md"
    guide.write_text(guide.read_text().replace(old, version))
    return old, build


def snapshot(src, commit=None):
    # Never send .git, cached credentials, local bundles or build outputs to Docker.
    paths = ["Source", "Desktop", "Release", "README.md", "LICENSE", "NOTICE"]
    if commit:
        archive = src.parent / "source.tar"
        src.mkdir()
        run("git", "archive", "-o", archive, commit, "--", *paths)
        run("tar", "-xf", archive, "-C", src)
    else:
        for name in paths:
            path = ROOT / name
            if path.is_dir():
                shutil.copytree(path, src / name, ignore=shutil.ignore_patterns(
                    "__pycache__", "*.pyc", ".DS_Store", "*.app", "build", ".env*"))
            else:
                shutil.copyfile(path, src / name)
    cache = ROOT / "build/Sparkle-2.11.0.tar.xz"
    if cache.is_file():
        (src / "build").mkdir()
        shutil.copyfile(cache, src / "build" / cache.name)
    # Docker checks every cached dependency against the pinned digests.
    for name in ("web.zip", "sqlite-amalgamation-3510300.zip", "nlohmann/json.hpp", "monocypher.c",
                 "monocypher.h", "monocypher-ed25519.c", "monocypher-ed25519.h"):
        cached = ROOT / "build/include" / name
        if cached.is_file():
            target = src / "build/include" / name
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(cached, target)


def build_all(src, work):
    if subprocess.run(["docker", "info"], stdout=subprocess.DEVNULL,
                      stderr=subprocess.DEVNULL).returncode:
        run("docker", "desktop", "start", "--timeout", "120")
    for arch in ("amd64", "arm64"):
        run("docker", "build", "--platform", "linux/" + arch, "--progress=plain",
            "-f", "Release/Dockerfile", "--output", f"type=local,dest={work / arch}", ".", cwd=src)
    run("sh", "Source/build.sh", cwd=src, env=dict(os.environ, TMPDIR=str(work) + "/"))
    arches = run("xcrun", "lipo", "-archs", src / "Drift.app/Contents/MacOS/Drift", capture=True)
    require(set(arches.split()) == {"arm64", "x86_64"}, "Expected a universal Mac app.")


def inventory(version, signed):
    name = f"Drift-{version}"
    names = {name + ".zip", name + ".zip.sha256", name + "-desktop-source.zip",
             name + "-desktop-SHA256SUMS.txt", CHECKS}
    if signed:
        names.add("appcast.xml")
    for target in TARGETS:
        base = name + "-" + target
        names.add(base + (".zip" if target.startswith("windows") else ".tar.gz"))
        if signed:
            names.update([base + ".bin", base + ".update"])
    return names


def checksums(paths):
    return "".join(f"{sha(path)}  {path.name}\n" for path in sorted(paths))


def payloads(src, work, out, version, signed):
    out.mkdir()
    python = [sys.executable, "-B"]
    name = "Drift-" + version
    for target, relative in TARGETS.items():
        run(*python, "Desktop/package.py", target, "--binary", work / relative, "--out", out, cwd=src)
        run(*python, "Desktop/update_package.py", target, "--packages", out, "--check", cwd=src)
    run(*python, "Desktop/package.py", "desktop-source", "--out", out, cwd=src)
    desktop = sorted(out.iterdir())
    (out / (name + "-desktop-SHA256SUMS.txt")).write_text(checksums(desktop))
    mac = work / "mac"
    env = dict(os.environ, DRIFT_CHECK_ONLY="0" if signed else "1")
    env.pop("DRIFT_RELEASE_ZIP", None)
    run("sh", "Source/release.sh", mac, cwd=src, env=env)
    archive = out / (name + ".zip")
    shutil.copyfile(mac / archive.name, archive)
    (out / (archive.name + ".sha256")).write_text(checksums([archive]))
    if signed:
        feed = out / "appcast.xml"
        shutil.copyfile(mac / feed.name, feed)
        item = ET.parse(feed).find("./channel/item")
        build = plistlib.loads((src / PLIST).read_bytes())["CFBundleVersion"]
        require(item.findtext("{*}version") == build and item.findtext("{*}shortVersionString") == version
                and item.find("enclosure").get("url") == f"{URL}/releases/download/v{version}/{name}.zip",
                "The signed feed does not match the candidate.")
        for target, relative in TARGETS.items():
            run(*python, "Desktop/update_package.py", target, "--packages", out,
                "--out", work / "signed", "--sign", cwd=src)
            base = name + "-" + target
            files = work / "signed" / base
            binary = files / (base + ".bin")
            manifest = files / (base + ".update")
            message = f"com.team-poem.drift\n{binary.name}\n{sha(binary)}\n".encode()
            require(binary.read_bytes() == (work / relative).read_bytes()
                    and manifest.read_bytes()[:-64] == message, f"Invalid update pair for {target}.")
            for path in (binary, manifest):
                shutil.copyfile(path, out / path.name)
    (out / CHECKS).write_text(checksums(out.iterdir()))
    require({p.name for p in out.iterdir()} == inventory(version, signed), "Incomplete release set.")
    run("shasum", "-a", "256", "-c", CHECKS, cwd=out)
    return {p.name: sha(p) for p in out.iterdir()}


def notes(readme, extra):
    downloads = readme.split("## Download Drift ", 1)[1].split("\n\n**Upgrading", 1)[0]
    return ("## Download Drift " + downloads + "\n\n" +
            (extra.strip() + "\n\n" if extra.strip() else "") +
            "Use **Update & Relaunch** in Drift or install the archive for your system. "
            "The .bin and .update files are for Drift’s updater. "
            "Use SHA256SUMS to check the downloads.\n")


def preflight(version):
    require(git("branch", "--show-current") == "main" and not git("status", "--porcelain"),
            "Publish from a clean main checkout.")
    require(git("remote", "get-url", "--push", "origin") in
            (URL, URL + ".git", f"git@github.com:{REPO}.git"), "Unexpected origin.")
    head = git("rev-parse", "HEAD")
    remote = api("/git/ref/heads/main")["object"]["sha"]
    git("merge-base", "--is-ancestor", remote, head)
    require(not git("ls-remote", "origin", f"refs/tags/v{version}"), "Tag already exists.")
    latest = api("/releases/latest")
    current = plistlib.loads((ROOT / PLIST).read_bytes())
    require(latest["tag_name"] == "v" + current["CFBundleShortVersionString"],
            "Check the version in main against the latest release.")
    require(not any(r["tag_name"] == "v" + version for r in api("/releases?per_page=100")),
            "This release or draft already exists.")
    # Sparkle compares build numbers, independently of the visible version.
    xml = run("curl", "-qfsSL", "--proto", "=https", "--proto-redir", "=https",
              "--max-time", "45", URL + "/releases/latest/download/appcast.xml", capture=True)
    item = ET.fromstring(xml).find("./channel/item")
    require(item.findtext("{*}version") == current["CFBundleVersion"] and
            item.findtext("{*}shortVersionString") == current["CFBundleShortVersionString"],
            "Published Sparkle version differs from main.")
    return head, latest["id"], remote


def check_assets(release, expected):
    files = release["assets"]
    require(len(files) == len(expected) and {x["name"] for x in files} == set(expected),
            "GitHub asset list differs from the build.")
    for asset in files:
        require(asset["state"] == "uploaded" and asset.get("digest") == "sha256:" + expected[asset["name"]],
                f"GitHub did not confirm the digest of {asset['name']}.")


def publish_draft(tag, commit, previous, out, expected, body):
    draft = api("/releases", "-X", "POST", "-f", "tag_name=" + tag, "-f", "target_commitish=" + commit,
                "-f", "name=Drift " + tag[1:], "-F", "draft=true", "-f", "body=" + body)
    endpoint = "/releases/" + str(draft["id"])
    require(draft["draft"] and draft["tag_name"] == tag, "Unexpected release draft.")
    print("Draft", draft["html_url"], flush=True)
    missing = set(expected)
    for attempt in range(3):
        try:
            run("gh", "release", "upload", tag, "--repo", "github.com/" + REPO,
                *(out / name for name in sorted(missing)))
            break
        except subprocess.CalledProcessError:
            if attempt == 2:
                raise
            # Never replace a release asset. Retry only files GitHub did not receive.
            time.sleep(3)
            partial = api(endpoint)
            uploaded = {a["name"] for a in partial["assets"]}
            require(partial["draft"] and partial["tag_name"] == tag and
                    partial["target_commitish"] == commit and uploaded <= set(expected),
                    "Upload interrupted and draft changed.")
            check_assets(partial, {name: expected[name] for name in uploaded})
            missing = set(expected) - uploaded
            if not missing:
                break
    staged = api(endpoint)
    require(staged["draft"] and not staged["prerelease"] and staged["tag_name"] == tag
            and staged["target_commitish"] == commit, "Draft changed before publication.")
    check_assets(staged, expected)
    require(api("/releases/latest")["id"] == previous and
            api("/git/ref/tags/" + tag)["object"]["sha"] == commit,
            "Tag or latest release changed during upload.")
    return api(endpoint, "-X", "PATCH", "-F", "draft=false", "-f", "make_latest=true")


def verify_public(tag, rid, expected, work):
    for delay in (0, 3, 7, 15, 30, 45):
        time.sleep(delay)
        release = api("/releases/latest")
        if release["id"] != rid:
            continue
        require(release["tag_name"] == tag and not release["draft"] and not release["prerelease"],
                "Wrong latest release.")
        check_assets(release, expected)
        for name, digest in expected.items():
            path = work / name
            if path.is_file() and sha(path) == digest:
                continue
            route = "latest/download" if name == "appcast.xml" else f"download/{tag}"
            try:
                run("curl", "-qfsSL", "--proto", "=https", "--proto-redir", "=https",
                    "--max-time", "90", "-o", path, URL + f"/releases/{route}/" + name)
            except subprocess.CalledProcessError:
                break
            if sha(path) != digest:
                break
        else:
            print("Published and verified", release["html_url"])
            return
    raise SystemExit("Release published. Public downloads did not all match. Check GitHub before retrying.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("version", help="Next version, e.g. 0.3.4")
    parser.add_argument("--notes", type=Path, help="Optional Markdown release notes")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--sign", action="store_true", help="Sign locally without publishing")
    mode.add_argument("--publish", action="store_true", help="Sign, commit, push and publish to team-poem/drift")
    args = parser.parse_args()
    version = args.version
    version_tuple(version)
    tag = "v" + version
    signed = args.publish or args.sign
    extra = args.notes.read_text() if args.notes else ""
    if args.publish:
        base = preflight(version)
        print(f"Publishing main through {base[0]} and a new version commit.", flush=True)
    with tempfile.TemporaryDirectory(prefix="drift-release-") as temp:
        work = Path(temp)
        src = work / "src"
        snapshot(src, base[0] if args.publish else None)
        old, build = bump(src, version)
        print(f"Building {old} → {version} (build {build})", flush=True)
        body = notes((src / "README.md").read_text(), extra)
        build_all(src, work)
        out = work / "assets"
        expected = payloads(src, work, out, version, signed)
        folder = ROOT / "build/releases"
        folder.mkdir(parents=True, exist_ok=True)
        dest = Path(tempfile.mkdtemp(prefix=tag + ("-signed-" if signed else "-check-"), dir=folder))
        shutil.copytree(out, dest / "assets")
        (dest / "notes.md").write_text(body)
        print("Local release files:", dest, flush=True)
        if not args.publish:
            return
        require(preflight(version) == base, "GitHub or the checkout changed during the build.")
        for name in VERSION_FILES:
            shutil.copyfile(src / name, ROOT / name)
        git("commit", "--only", "-m", "Release Drift " + version, "--", *VERSION_FILES)
        commit = git("rev-parse", "HEAD")
        require(git("rev-parse", "HEAD^") == base[0] and not git("status", "--porcelain"),
                "Unexpected release commit.")
        (dest / "commit.txt").write_text(commit + "\n")
        git("push", "--atomic", "origin", commit + ":refs/heads/main", commit + ":refs/tags/" + tag)
        result = publish_draft(tag, commit, base[1], out, expected, body)
        public = work / "public"
        public.mkdir()
        verify_public(tag, result["id"], expected, public)


if __name__ == "__main__":
    main()
