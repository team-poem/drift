# Prepare a Drift update

For 0.3.4 and later, use the [all-platform release command](../Release/README.md) to build, sign and publish Drift. The steps below cover macOS alone.

Run `sh Source/release.sh` from the repository root on the release Mac. It prepares a signed Sparkle feed and ZIP locally. Publishing is a separate step.

## Before packaging

1. Set `CFBundleShortVersionString` in [Info.plist](Info.plist) to the release version and increase `CFBundleVersion` above the last published build number. Sparkle uses the build number to compare releases.
2. Run `sh Source/build.sh` to build `Drift.app` and prepare Sparkle 2.11.0. Finish any Developer ID signing, notarization and stapling before packaging. The release script verifies the app’s existing code signature and leaves the bundle unchanged.
3. Use the Mac account that holds the Sparkle signing key under the Keychain account `com.team-poem.drift.release`. The script looks up its public key and compares it with `SUPublicEDKey` in the built app. If they differ, check the build and signing account before continuing. Keep the private key out of the repository and release assets.

Drift reads [appcast.xml](https://github.com/team-poem/drift/releases/latest/download/appcast.xml) from the latest GitHub release. The script checks this URL and requires `SURequireSignedFeed`, `SURequireFeedBundleIdentifier` and `SUVerifyUpdateBeforeExtraction` to be true. The feed identifies Drift as `com.team-poem.drift`.

## Package and verify

```sh
sh Source/release.sh
```

The script creates `build/release/v<version>/`. To make another candidate for the same version, choose a new output directory, for example `sh Source/release.sh build/release/candidate-2`. Existing directories stay untouched.

| File | What to check |
| --- | --- |
| `Drift-<version>.zip` | The only top-level entry is `Drift.app`. The script extracts the archive and verifies the app’s code signature again. |
| `appcast.xml` | The signed feed contains one update. Its enclosure points to the ZIP under the matching `v<version>` tag and includes its byte count and Sparkle signature. |
| `SHA256SUMS` | The checksums cover the final ZIP and signed XML. |

The script verifies both Sparkle signatures. To check a copy of the release files later, run `shasum -a 256 -c SHA256SUMS` inside the output directory. Both files should report `OK`.

## When publishing

Use the tag `v<version>` and attach the original ZIP and `appcast.xml` to the same GitHub release. Include `SHA256SUMS` for anyone who wants to check the downloads. Keep the filenames unchanged. Repacking the ZIP or editing the feed invalidates its signature.

GitHub’s Latest label controls where Drift looks for `appcast.xml`. Attach the ZIP and signed feed before marking the release as Latest. By default, Drift checks for updates at launch and every hour. Opening the dashboard triggers another check if the last one was at least 10 minutes ago. If the feed download fails, Drift looks up the latest release on GitHub. A newer stable release with a ZIP and no feed gets a **View on GitHub** button. Only an offer that Sparkle verifies can show **Update & Relaunch**.

### Add a feed to the 0.3.3 manual download

Extract the published ZIP into a clean copy of the v0.3.3 checkout so that `Drift.app` contains the exact release build. Keep the ZIP and checksum from [v0.3.3](https://github.com/team-poem/drift/releases/tag/v0.3.3) in `build/manual/`. Prepare the pinned Sparkle tools with `sh Source/sparkle.sh`. On the release Mac, run these commands from the repository root.

```sh
(cd build/manual && shasum -a 256 -c Drift-0.3.3.zip.sha256) &&
  DRIFT_RELEASE_ZIP=build/manual/Drift-0.3.3.zip sh Source/release.sh
```

The script compares the extracted app with the original build before requesting Keychain access. It signs the existing ZIP without repacking it. Confirm that its SHA-256 matches the published file, then attach only `appcast.xml` and `SHA256SUMS` to v0.3.3. Keep the existing ZIP and checksum in place. Verify the public downloads against `SHA256SUMS` and check that the [latest feed URL](https://github.com/team-poem/drift/releases/latest/download/appcast.xml) serves the signed file. In 0.3.2, use **Settings → General → Updates** to check that Drift offers 0.3.3. Choose **Later** to leave the test copy in place.
