# Releasing

What is left before the first public release, and the steps for each one.

## Once, before the repository goes public

- [ ] Check the Git history for secrets and personal data. The author address of every commit becomes public.
- [ ] Turn on private vulnerability reporting; [SECURITY.md](../SECURITY.md) refers to it.
- [ ] Add a description and topics to the repository.
- [ ] Join the Apple Developer Program and create a Developer ID certificate. Without notarization, macOS blocks the app on other Macs. Then add the secrets below.
- [ ] Test Proxmox, the Claude API and Spotify with real accounts, and the battery widget on a MacBook.
- [ ] Check the [terms of Open-Meteo](https://open-meteo.com/en/terms); the free service is for non-commercial use.

## For each release

1. Set `MARKETING_VERSION` in `Config/Glasdeck.xcconfig` and raise `CURRENT_PROJECT_VERSION`.
2. Move the entries under *Unreleased* in [CHANGELOG.md](../CHANGELOG.md) to the new version.
3. If the profile format has changed, add a sample file of the released format to the tests.
4. Run the package tests and the self-test, also with `--editor` and `--looks`.
5. Commit, then push the tag `v<version>`. GitHub runs the package tests, builds the app and creates a **draft** release with the ZIP file, its checksum and the entries of the changelog. A tag that does not match `MARKETING_VERSION`, or a version without a changelog entry, stops it.
6. Start the ZIP file of the draft on a Mac that has never seen Glasdeck and go through the first steps of the README.
7. Publish the draft. Only then does the app tell users about it; it compares the tag with its own version.
8. Update the Homebrew cask, once there is one.

## Automation

- `.github/workflows/tests.yml` runs the package tests and builds the app on every push to `master` and every pull request, unless only documentation has changed. The self-test needs a touch display and stays local.
- `.github/workflows/release.yml` builds the release. Started by hand under *Actions*, it creates no release; the result is attached to the run for 14 days.
- `Scripts/release.sh` does the work and runs on any Mac: `Scripts/release.sh` writes to `dist/`.

Both use the runner `xcode-27` with a fixed Xcode version. For a private repository, macOS minutes count against the quota of the account and cost more than Linux ones.

To sign and notarize, add these under *Settings › Secrets and variables › Actions*. Without them, the app is signed ad hoc and the release notes say how to open it.

| Secret | Content |
|---|---|
| `DEVELOPER_ID_CERTIFICATE` | Developer ID Application certificate with its key as a P12 file, in Base64: `base64 -i certificate.p12 \| pbcopy` |
| `DEVELOPER_ID_PASSWORD` | password of the P12 file |
| `NOTARY_KEY` | content of the P8 file of an App Store Connect API key |
| `NOTARY_KEY_ID`, `NOTARY_ISSUER` | its key ID and issuer ID |

Signing and notarization in the workflow are untested until there is a certificate.
