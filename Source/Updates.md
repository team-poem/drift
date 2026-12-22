# Prepare a Drift update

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

Make the release the latest only when both assets are available. The feed URL follows the latest release, while the ZIP URL names a specific version. A new latest release without `appcast.xml` breaks update checks.
