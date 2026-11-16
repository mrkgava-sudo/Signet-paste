# Signet Paste

An open-source iOS sideloading workspace built around the current Signet app.

## First milestone
The first milestone preserves the existing Signet iOS project and its unsigned IPA GitHub Actions workflow. The build must be validated before upstream integrations are added.

## Planned integration
- **Signet** — local certificate/profile management and IPA signing.
- **SideStore** — refresh and pairing workflow, following supported upstream setup.
- **LiveContainer** — optional app-container integration.
- **Installer** — guided setup and on-device pairing where supported by the iOS version.

## Security and limits
Apple ID authentication, 2FA, private keys and pairing records must remain on-device and use supported upstream flows. Never send credentials or pairing records to a project server.
Free Apple developer provisioning limits remain unchanged, including the normal 7-day signing period and app limits.

## Build
GitHub Actions produces an unsigned iOS IPA artifact. It is not installable until signed with a compatible provisioning profile.
