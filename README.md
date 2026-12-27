# Signet

Signet is a standalone native iOS IPA signing app. Apple ID sign-in lives in the companion SignetStore app; Signet itself signs IPA files on-device with an imported P12 certificate and provisioning profile.

## Features

- Import IPA files from the iOS Files app or pick from the Signet library.
- Sign IPA packages locally with a KSign-style signing pass (unpack once, edit and sign inside-out, repack once) powered by the RorkSign engine.
- Import and validate P12 certificates and provisioning profiles; passwords are stored in Keychain.
- Browse user-configured GitHub IPA catalogs.
- Browse, search, import, rename, move, share, and delete files in the local file manager.
- Create folders and pack/unpack ZIP archives.
- Optionally inject one or more `.dylib` tweaks before the final IPA signing pass, including weak-load mode.
- Manage signed IPA files in the local library.
- Start a local HTTPS install flow for the signed IPA.

Signing credentials and private keys are handled on-device. The CI workflow builds an **unsigned** app package and does not request Apple ID passwords, 2FA codes, certificates, or pairing records.

The app uses native iOS 16+ SwiftUI with grouped lists, a five-tab navigation (Каталог, Подпись, Сертификаты, Файлы, Библиотека) and adaptive light/dark colors.

Tweak injection currently accepts standalone `.dylib` files. Debian `.deb` packages are not unpacked by the app yet.

## Requirements

- iOS 16.0 or later.
- Xcode with Swift Package Manager support.
- RorkSign 0.6.6 or later, resolved automatically from Swift Package Manager.

## Build

Open `Signet.xcodeproj`, select the `Signet` scheme, and build for an iOS device.

GitHub Actions also builds an unsigned IPA on pushes to `main` and manual workflow dispatch. The artifact must be signed with a compatible Apple provisioning setup before installation.

## Source

The IPA signing engine is powered by [RorkSign](https://github.com/rorkai/rork-sign).
