# Ship Drift from the release Mac

Run this command from the repository root when you are ready to publish 0.3.4. For later releases, change just the version argument.

```sh
python3 Release/release.py 0.3.4 --publish
```

This publishes all commits on local `main`, including any ahead of GitHub, plus a new release commit. Review those changes first. Start with a clean checkout of `team-poem/drift`. Leave the current version and build number in `Source/Info.plist`. The command increments the build, sets the version on all platforms and updates the download links. Add `--notes /path/to/changes.md` to include a Markdown changelog after the download table.

## What the Mac needs

- Xcode Command Line Tools, Python 3.9 or later, Git and GitHub CLI logged in with permission to push to `main`, create tags and publish releases.
- Docker Desktop with Linux amd64 and arm64 support. The command starts Docker Desktop if necessary. The first run downloads the Debian build tools, MinGW and Wine.
- The existing Sparkle signing key in the macOS login Keychain under `com.team-poem.drift.release`. If macOS asks, check the account and the Sparkle tool before granting access. The private key stays on the Mac.

These signatures authenticate Drift updates. The Mac app still uses an ad hoc code signature. This process does not provide Apple notarization or Windows Authenticode signing.

## Test without publishing

| Command | Result |
| --- | --- |
| `python3 -B Release/test_release.py` | Offline tests for version changes and GitHub publication checks. If the pinned Sparkle tools are present, tests also sign sample data with a temporary key. |
| `python3 Release/release.py 0.3.4` | Build and check all four downloads without accessing the release key or writing to GitHub. |
| `python3 Release/release.py 0.3.4 --sign` | Build and sign locally with the release key. Leave the checkout and GitHub unchanged. |

Each build saves its own directory under `build/releases/`. Keep the signed files together. A fresh build can have different hashes, even for the same version.

## What happens during publication

1. The command checks GitHub’s latest version and Sparkle build against the checkout. It rejects existing tags and drafts. It exports committed sources to a temporary folder.
2. Docker builds Linux x64, Linux ARM64 and Windows x64. It runs the model, usage and updater tests and opens each app on a virtual display. Windows tests use Wine. The Mac build must contain arm64 and x86_64, pass code signature checks and survive a ZIP round trip.
3. Sparkle signs the Mac ZIP and feed and verifies both. For each other target, the command checks the archive, version and public key, signs a manifest and checks that the updater binary matches the tested executable.
4. The command rechecks GitHub, commits the version and documentation, and pushes `main` and the new tag together. It creates a draft with 15 assets. Every filename and digest must match before it publishes the draft as Latest.
5. It checks the latest release ID and downloads the public files, including the exact feed URL that Macs use. It retries while GitHub refreshes its caches.

The release contains four app downloads, one desktop source ZIP, a Mac feed, three pairs of `.bin` and `.update` files and three checksum files. Windows and Linux updates replace the executable only. If new runtime dependencies or other installed files must change, plan a manual upgrade before using this workflow.

## If the command stops

Before the version commit, fix the reported issue and rerun the command. After a push, keep the existing tag and the saved signed directory. The uploader retries missing files and never overwrites assets. If an upload still fails, inspect the draft and attach only the missing files from that run. Compare all 15 GitHub digests with the saved files before publishing. If only public verification fails, check the live release before taking further action. Never move a published tag or regenerate signatures over a different ZIP.

[Mac update format](../Source/Updates.md) · [Windows and Linux update format](../Desktop/update_release.md)
