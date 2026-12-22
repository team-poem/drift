# Prepare a signed Windows or Linux update

Drift offers **Update & Relaunch** for a newer stable version when GitHub’s latest release has the platform archive, an executable and a signed manifest. With just the archive, users get **View on GitHub**. A missing or invalid signature also leaves the manual download available.

An in-app update replaces only the running executable. Use a manual release for a change that also needs new files, dependencies, installer logic or license notices. On Linux the updater also changes the executable checksum in `.installed` so that the installer can still verify the files.

## Build and check the packages

For a normal release, use the [all-platform release command](../Release/README.md). It builds and signs the Mac, Windows and Linux downloads together. The commands below cover individual packages.

For a standalone build, set the version and build number in [Info.plist](../Source/Info.plist) and follow the [desktop build instructions](README.md#build-from-source). The Makefile generates the version header for the app, updater and Windows resources from the same file the packaging script reads.

On the release Mac, put the finished archives in `build/packages`. Run these checks from the repository root for each target you plan to release.

```sh
python3 Desktop/update_package.py windows-x64 --check
python3 Desktop/update_package.py linux-x64 --check
python3 Desktop/update_package.py linux-arm64 --check
```

The default check reads the executable from the archive, checks its format, architecture, embedded version string and public key, then prints its SHA-256 digest. Compare it with the hash of the tested executable. The check does not access Keychain.

## Sign and publish

Prepare the pinned Sparkle tools with `sh Source/sparkle.sh` on the [release Mac](../Source/Updates.md). Use the Keychain account `com.team-poem.drift.release` that matches `SUPublicEDKey`. Keep the private key in Keychain.

Run the signing command once per target. For example, to sign the Windows update, run

```sh
python3 Desktop/update_package.py windows-x64 --sign
```

The script verifies the signature with Sparkle and writes two files under `build/updates/Drift-<version>-<platform>/`. Use `--out` with a new directory to prepare a second candidate. Nothing is uploaded.

| Release asset | Contents |
| --- | --- |
| `Drift-<version>-<platform>.bin` | The executable from the ZIP or tarball, unchanged. |
| `Drift-<version>-<platform>.update` | A signed manifest that binds the filename, including the version and platform, to the executable’s SHA-256 digest. |

Attach both files and the original ZIP or tarball to the matching GitHub release tagged `v<version>`. Keep the filenames and bytes unchanged. Include the [macOS assets](../Source/Updates.md) on the same release before marking it as Latest.

## What Drift verifies

The manifest contains three ASCII lines, each ending in LF. They hold `com.team-poem.drift`, the full `.bin` filename, and the lowercase 64-character SHA-256 digest. The last 64 bytes are the raw Ed25519 signature over those three lines, including the final LF. Drift verifies it with [Monocypher 4.0.3](https://monocypher.org/manual/ed25519) (CC0-1.0) and the public key pinned in [update_internal.hpp](update_internal.hpp).

Drift fetches the executable only after the user clicks **Update & Relaunch**. It rechecks the manifest, limits the download to 32 MiB, checks the executable’s architecture and digest, then runs its `--self-test` in a temporary folder beside the current executable. The user must have permission to replace the files. On Linux the user must own the executable and its folder, and neither can be writable by group or others.

If the new process cannot start, Drift tries to restore the previous files. A crash after the process starts does not trigger rollback. Windows can keep the old executable locked in a `.drift-*/previous.exe` backup until the old process exits. After confirming that the new version works, you can delete that backup.
