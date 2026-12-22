"""Offline release checks. No GitHub writes or access to the release Keychain."""
import base64
import os
from pathlib import Path
import plistlib
import shutil
import subprocess
import tempfile
import unittest
from unittest.mock import patch
import xml.etree.ElementTree as ET

import release as r


class ReleaseTests(unittest.TestCase):
    def test_bump_is_repeatable(self):
        with tempfile.TemporaryDirectory() as temp:
            src = Path(temp)
            for file in r.VERSION_FILES:
                (src / file).parent.mkdir(exist_ok=True)
                shutil.copyfile(r.ROOT / file, src / file)
            old = plistlib.loads((src / r.PLIST).read_bytes())
            major, minor, patch_no = r.version_tuple(old["CFBundleShortVersionString"])
            for step in (1, 2):
                version = f"{major}.{minor}.{patch_no + step}"
                _, build = r.bump(src, version)
                self.assertEqual(build, int(old["CFBundleVersion"]) + step)
                self.assertEqual(plistlib.loads((src / r.PLIST).read_bytes())["CFBundleShortVersionString"],
                                 version)
                text = (src / "README.md").read_text()
                self.assertIn("#download-drift-" + version.replace(".", ""), text)
                body = r.notes(text, "Release highlights")
                for name in ("", "-windows-x64", "-linux-x64", "-linux-arm64"):
                    self.assertIn(f"/v{version}/Drift-{version}{name}.", body)
                self.assertIn("Release highlights", body)
                with self.assertRaises(SystemExit):
                    r.bump(src, version)

    def test_bad_versions(self):
        for version in ("0.3.4-rc", "0.3.04", "../4", "0.3", "0.3.4\n", "65536.1.0"):
            with self.assertRaises(SystemExit):
                r.version_tuple(version)

    def test_draft_requires_every_file(self):
        names = r.inventory("0.3.4", True)
        self.assertEqual(len(names), 15)
        expected = {name: r.sha(Path(__file__)) for name in names}
        assets = [{"name": n, "state": "uploaded", "digest": "sha256:" + expected[n]} for n in names]
        draft = dict(id=22, tag_name="v0.3.4", target_commitish="abc", draft=True,
                     prerelease=False, html_url="test", assets=assets)
        for case in ("missing", "wrong", "duplicate", "changed", "incomplete", "latest", "ok"):
            with self.subTest(case), patch.object(r, "api") as api, patch.object(r, "run") as run:
                staged = dict(draft, assets=[dict(x) for x in assets])
                if case == "missing":
                    staged["assets"].pop()
                if case == "wrong":
                    staged["assets"][0]["digest"] = "sha256:wrong"
                if case == "duplicate":
                    staged["assets"][0] = staged["assets"][1]
                if case == "changed":
                    staged["target_commitish"] = "other"
                if case == "incomplete":
                    staged["assets"][0]["state"] = "starter"
                api.side_effect = [draft, staged, {"id": 24 if case == "latest" else 21},
                                   {"object": {"sha": "abc"}}, {"draft": False}]
                def publish():
                    return r.publish_draft("v0.3.4", "abc", 21, Path("test"), expected, "Notes")
                if case == "ok":
                    self.assertFalse(publish()["draft"])
                    self.assertIn("make_latest=true", api.call_args.args)
                else:
                    with self.assertRaises(SystemExit):
                        publish()
                    self.assertFalse(any("PATCH" in c.args for c in api.call_args_list))
                self.assertNotIn("--clobber", run.call_args.args)

    def test_partial_upload(self):
        draft = dict(id=12, tag_name="v0.3.4", target_commitish="abc", draft=True,
                     prerelease=False, html_url="test")
        files = [dict(name=name, state="uploaded", digest="sha256:" + name) for name in ("a", "b")]
        with patch.object(r, "api") as api, patch.object(r, "run") as run, patch.object(r.time, "sleep"):
            api.side_effect = [draft, dict(draft, assets=files[:1]), dict(draft, assets=files),
                               {"id": 10}, {"object": {"sha": "abc"}}, {"draft": False}]
            run.side_effect = [subprocess.CalledProcessError(1, "gh"), None]
            r.publish_draft("v0.3.4", "abc", 10, Path("tmp"), {"a": "a", "b": "b"}, "Notes")
            self.assertIn(Path("tmp/b"), run.call_args.args)
            self.assertNotIn(Path("tmp/a"), run.call_args.args)

    def test_cache_delay_and_download_urls(self):
        with tempfile.TemporaryDirectory() as temp, patch.object(r, "api") as api, \
                patch.object(r, "run") as run, patch.object(r.time, "sleep"):
            root = Path(temp)
            reference = root / "reference"
            reference.write_bytes(b"correct")
            names = ["appcast.xml", "Drift-0.3.4-linux-x64.update"]
            expected = {name: r.sha(reference) for name in names}
            api.return_value = dict(id=12, tag_name="v0.3.4", draft=False, prerelease=False,
                                    html_url="test", assets=[
                                        dict(name=k, state="uploaded", digest="sha256:" + v)
                                        for k, v in expected.items()])
            def fetch(*args):
                path = args[-2]
                path.write_bytes(b"cached previous feed" if run.call_count == 1 else b"correct")
            run.side_effect = fetch
            r.verify_public("v0.3.4", 12, expected, root)
            self.assertEqual(run.call_count, 3)
            self.assertTrue(run.call_args_list[0].args[-1].endswith("/latest/download/appcast.xml"))
            self.assertIn("/download/v0.3.4/", run.call_args.args[-1])

    def test_sparkle_formats_with_disposable_key(self):
        tool = r.ROOT / "build/Sparkle-2.11.0/bin/sign_update"
        if not tool.is_file():
            self.skipTest("Prepare the pinned Sparkle tools first.")
        # The seed stays in memory. Sparkle reads it on stdin for this test only.
        seed = base64.b64encode(os.urandom(32))
        def invoke(*args):
            return subprocess.check_output([tool, "--ed-key-file", "-", *args], input=seed).strip()
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp)
            archive = path / "Drift-0.3.4.zip"
            archive.write_bytes(b"sample")
            token = invoke("-p", archive)
            invoke("--verify", archive, token)
            feed = path / "appcast.xml"
            feed.write_text('<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">'
                            '<channel><title>Drift</title><item><sparkle:version>28</sparkle:version>'
                            f'<enclosure url="https://example.com/test.zip" length="6" type="application/octet-stream" sparkle:edSignature="{token.decode()}"/>'
                            '</item></channel></rss>')
            invoke("-p", feed)
            invoke("--verify", feed)
            self.assertEqual(ET.parse(feed).findtext("./channel/item/{*}version"), "28")
            for target in r.TARGETS:
                name = f"Drift-0.3.4-{target}.bin"
                msg = f"com.team-poem.drift\n{name}\n{r.sha(archive)}\n".encode()
                proof = path / "update.txt"
                proof.write_bytes(msg)
                signature = invoke("-p", proof)
                invoke("--verify", proof, signature)
                self.assertEqual(proof.read_bytes(), msg)
                self.assertEqual(len(base64.b64decode(signature, validate=True)), 64)


if __name__ == "__main__":
    unittest.main()
