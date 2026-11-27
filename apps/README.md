# Preinstalled Chrome

`Chrome.apk` is the standalone x86_64 APK for Google Chrome 158.0.8127.42,
version code 812704208, minimum API 29 (compatible with Android 12/API 31).
It is copied into `/system/product/app/Chrome` by `Dockerfile.gapps`, so a
fresh Android data volume includes Chrome without a Google account.

Source:
https://www.apkmirror.com/apk/google-inc/chrome/google-chrome-158-0-8127-42-release/google-chrome-158-0-8127-42-4-android-apk-download/

Verified using Android SDK `apksigner verify --print-certs`:
- Google signing certificate SHA-256:
  `f0fd6c5b410f25cb25c3b53346c8972fae30f8ee7411df910480ad6b2d60db83`
- APK SHA-256:
  `e3bd8833e0ed9223ec8ba7917507f2b320b51061c0e872e41987843c7094b0a3`

The APK is excluded from Git but must be available locally to rebuild the image.

## Redroid shared-memory compatibility

Chrome 158 checks for size seals on memfd-backed shared memory. The pinned
Redroid Android 12 libcutils omitted these, causing a native startup crash.
`fix-memfd.py` (Python + lief 1.0.0) produces `libcutils-memfd.so` from the pinned
`libcutils-original.so`, adding F_SEAL_GROW | F_SEAL_SHRINK after ftruncate.
The Dockerfile installs the corrected system library; the Google APK is unchanged.
`check-memory.c` checks the Android ASharedMemory API's resulting seals.
Original SHA-256: `74833290aab697a3a958fa225f85963e8537cf56a70198f9ec9892c1e2acf3e0`.
Verified on a fresh Android volume: seals=6, Chrome first-run activity stays alive,
and the crash buffer is empty.

## Gmail installer

`Gmail.apk` is installed on demand using **Apps / Install → Install Gmail**.
Package: `com.google.android.gm`; version `2026.11.02.1020540846.Release`
(66160196), minimum API 24, universal APK including x86 and x86_64 libraries.

Source:
https://www.apkmirror.com/apk/google-inc/gmail/gmail-2026-11-02-1020540846-release-release/gmail-2026-11-02-1020540846-release-2-android-apk-download/

Verified with SDK `apksigner verify --print-certs`:
- APK SHA-256: `b623783b05a5ec9d47b4c047fde5499909d071a462bdc1ef10e4365b1416152c`
- Google signer SHA-256 (API 24–32): `f0fd6c5b410f25cb25c3b53346c8972fae30f8ee7411df910480ad6b2d60db83`
- Rotated signer SHA-256 (API 33+): `7ce83c1b71f3d572fed04c8d40c5cb10ff75e6d87d9df6fbd53f0468c2905053`

Installation does not require Play Store sign-in. Add a mail account in Gmail
after opening it. Keep this APK locally for the Install Gmail button.
