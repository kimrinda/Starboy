# Signing and release trust

Public distribution is not the current focus. This document records the
basic, honest setup so releases are updateable and verifiable without
pretending to be more trusted than they are.

## Android

Release builds sign with a persistent RSA 4096 keystore that exists
only as encrypted GitHub Actions secrets:

- `ANDROID_KEYSTORE_BASE64`
- `ANDROID_KEYSTORE_PASSWORD`
- `ANDROID_KEY_ALIAS`
- `ANDROID_KEY_PASSWORD`

The workflow decodes the keystore into `RUNNER_TEMP`, injects it into
the Android export preset on the runner only, exports with
`--export-release`, verifies the APK with `apksigner verify --verbose
--print-certs`, and deletes the keystore in an always-run cleanup step.
No local copy or password is retained.

If any secret is absent, the workflow falls back to a generated debug
keystore, exports a debug signed APK, and the release notes say updates
may require uninstalling the previous build. It never silently claims
release signing.

The first release signed APK may require uninstalling an older debug
signed build once, because Android refuses updates whose signing key
changed. Future updates keep the same key and install over the top.

Backup warning: the key exists only in GitHub secrets. If the secrets
or repository access are lost, the key cannot be recovered, the signing
identity changes, and every player must uninstall and reinstall once.
GitHub secrets are write-only, so there is no download path later. If
public distribution ever becomes real, generate a new key, store an
offline backup in a password manager or hardware-backed vault, and
accept one more uninstall transition.

Godot note: the export preset carries one release password field, so
the keystore password and key password must match for the non-Gradle
export path used here.

## Windows

The exe carries company, product, file description and 0.4.0 file and
product version metadata from `export_presets.cfg`.

Authenticode signing is optional and secret-driven:

- `WINDOWS_CERTIFICATE_BASE64` (a PFX, base64 encoded)
- `WINDOWS_CERTIFICATE_PASSWORD`

When present, the workflow installs `osslsigncode` on Ubuntu, signs
with a DigiCert timestamp server, and verifies the signature. When
absent, the exe ships unsigned and the release notes say so. A
self-signed certificate would not create SmartScreen trust and is never
used or claimed.

Unsigned or newly signed builds trigger SmartScreen because the file
and publisher have no download reputation. The fix over time is a real
code signing identity plus consistent signed releases that accumulate
reputation. Options when distribution matters: an OV certificate
(reputation builds gradually), an EV certificate (faster reputation,
hardware token or cloud HSM), or Azure Trusted Signing (Microsoft
managed identity signing). None of that is set up now.

Player guidance stays in the README: download from the official
Releases page, verify `SHA256SUMS`, then More info and Run anyway.

## Checksums

Every release generates and uploads `SHA256SUMS` covering the APK and
the exe. The in-game updater verifies the GitHub asset digest when
present and falls back to the `SHA256SUMS` asset.
