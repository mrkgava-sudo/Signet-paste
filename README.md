# Signet Paste

Signet Paste is built by combining the real **SideInstaller by FrizzleM** app and its Rust/Swift engine with the existing Signet IPA signer.

## Integrated app

- SideInstaller is the application base: device pairing, iOS 27 Remote Pairing, LocalDevVPN connection, Apple ID sign-in and 2FA, certificate handling, IPA install pipeline, diagnostics and Live Activity remain upstream implementations.
- Signet is added as a native tab inside the same app. Its existing IPA signing UI and signing engine are copied from this repository's `Signet/` sources and use the upstream RorkSign Swift package.
- The upstream pairing and install engine is not reimplemented or replaced with placeholder screens.
- The build pins SideInstaller to commit `73688730de0b11aaaeb6920a41a8105ef8e3edef` so the integration is reproducible.

## Build

GitHub Actions checks out the pinned SideInstaller source, overlays the Signet files, adds the Signet tab and RorkSign package dependency, builds the Rust FFI framework, generates the Xcode project and compiles an unsigned IPA.

The resulting artifact is **unsigned**. It must be signed with a compatible Apple provisioning setup before installation. The GitHub workflow does not collect Apple ID passwords, 2FA codes, certificates or pairing records.

## Requirements

- iOS 17.4 or later for the SideInstaller engine; iOS 27 supports on-device self-pairing.
- Xcode 27.1+ / iOS 27.1 SDK and Rust toolchain as required by the pinned upstream build.
- LocalDevVPN from the App Store for the supported on-device install workflow.

## Upstream attribution and license

SideInstaller by FrizzleM: https://github.com/FrizzleM/SideInstaller

The SideInstaller source is used under its included `LICENSE.md`. This repository retains the upstream license and copyright notice in the build source. SideInstaller's license restricts commercial use and distribution of compiled binaries; obtain written permission from the upstream author before public or commercial binary distribution.

Signet signer source: https://github.com/mrkgava-sudo/iOS-signer

SideStore: https://github.com/SideStore/SideStore

LiveContainer: https://github.com/LiveContainer/LiveContainer
