# Signet 2.1

Signet is a standalone native iOS IPA signing app. Apple ID sign-in lives in the companion SignetStore app; Signet itself signs IPA files on-device with an imported P12 certificate and provisioning profile.

## What's new in 2.1

- **Full dark redesign:** deep dark canvas with a red glow, glossy cards, new gradient buttons, icon tiles and pill badges across every screen.
- **Floating glass tab bar** with the red gradient highlight on the active tab, replacing the system tab bar.
- **Signing history:** the Подпись tab lists the last signed IPAs from SignetFolder with size and date, and lets you install or export any of them without re-signing.
- **Extension-aware signing:** nested app extensions are signed together with the app using the selected profile, with no extra checks.
- **New instrument-panel interface:** every screen (Каталог, Подпись, Сертификаты, Файлы, Библиотека, редактор IPA, настройки) rebuilt from scratch with serif display titles, monospaced technical labels, flat hairline panels and a dedicated bottom signing console — the progress ring now lives in the bottom console above the tab deck.
- **`.deb` tweak injection:** the Подпись tab accepts `.deb` packages alongside `.dylib` files. The package is unpacked on device (ar + tar with `.lzma`, `.gz` or `.xz` data archives), its tweak dylibs are injected into the app, and preference bundles / helper dylibs are copied and signed with it.
- Version label is now Signet 2.1.

## Features

- Import IPA files from the iOS Files app or pick from the Signet library.
- Sign IPA packages locally with a KSign-style signing pass (unpack once, edit and sign inside-out, repack once) powered by the RorkSign engine.
- Import and validate P12 certificates and provisioning profiles; passwords are stored in Keychain.
- Browse user-configured GitHub IPA catalogs.
- Browse, search, import, rename, move, share, and delete files in the local file manager.
- Create folders and pack/unpack ZIP archives.
- Optionally inject one or more `.dylib` tweaks or `.deb` packages before the final IPA signing pass, including weak-load mode.
- Manage signed IPA files in the local library.
- Start a local HTTPS install flow for the signed IPA.

Signing credentials and private keys are handled on-device. The CI workflow builds an **unsigned** app package and does not request Apple ID passwords, 2FA codes, certificates, or pairing records.

The app uses native iOS 16+ SwiftUI with a dark red design system, a custom five-tab bar (Каталог, Подпись, Сертификаты, Файлы, Библиотека) and card-based screens.

Tweak injection accepts standalone `.dylib` files and Debian `.deb` packages. `.deb` packages are unpacked on-device (ar container, `data.tar.lzma`, `.gz` or `.xz`): dylibs from `DynamicLibraries` (or every dylib when there is no tweak filter folder) are injected into the app with `@executable_path` load commands, and `.bundle` resources and helper dylibs are copied into the app and signed together with it.

## Requirements

- iOS 16.0 or later.
- Xcode with Swift Package Manager support.
- RorkSign 0.6.6 or later, resolved automatically from Swift Package Manager.

## Build

Open `Signet.xcodeproj`, select the `Signet` scheme, and build for an iOS device.

GitHub Actions also builds an unsigned IPA on pushes to `main` and manual workflow dispatch. The artifact must be signed with a compatible Apple provisioning setup before installation.

## Source

The IPA signing engine is powered by [RorkSign](https://github.com/rorkai/rork-sign).
