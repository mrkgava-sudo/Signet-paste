# Signet Paste

A native iOS installer hub for the Signet / SideStore / LiveContainer ecosystem.

## Current build milestone

The iOS app target is now a native **Signet Paste installer interface**, not the Signet signer. It provides:
- A home screen for SideStore, LiveContainer and Signet.
- Links to the upstream release pages for each project.
- A pairing guidance screen that points to the official SideInstaller and SideStore procedures.
- A project list and a dark purple iOS-style interface.

## Important implementation status

This is the first installer-shell milestone. It does **not yet embed the SideStore pairing engine, Apple ID sign-in, 2FA flow, IPA download/install pipeline, or LiveContainer integration**. The pairing screen explicitly opens official documentation rather than pretending that pairing has completed. These integrations must be added and tested against upstream open-source implementations before describing them as functional.

## Security and Apple limits

Apple ID passwords, 2FA codes, private keys and pairing records must remain on-device and use supported upstream flows. Do not send them to project servers or chat.
Free Apple developer provisioning limits remain unchanged.

## Upstream projects

- SideStore: https://github.com/SideStore/SideStore
- LiveContainer: https://github.com/LiveContainer/LiveContainer
- SideInstaller: https://github.com/FrizzleM/SideInstaller
- Signet: https://github.com/mrkgava-sudo/iOS-signer

This project must retain upstream copyright notices, licenses and attribution when source code is integrated.

## Build

GitHub Actions builds an unsigned iOS IPA artifact. It must be signed with a compatible provisioning profile before installation.
