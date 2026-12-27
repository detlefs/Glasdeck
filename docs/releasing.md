# Releasing

What is left before the first public release, and the steps for each one.

## Once, before the repository goes public

- [ ] Decide whether `prototype/` stays. It is no longer needed to build the app.
- [ ] Check the Git history for secrets and personal data. The author address of every commit becomes public.
- [ ] Turn on private vulnerability reporting; [SECURITY.md](../SECURITY.md) refers to it.
- [ ] Add a description and topics to the repository.
- [ ] Join the Apple Developer Program and create a Developer ID certificate. Without notarization, macOS blocks the app on other Macs.
- [ ] Set up GitHub Actions for the package tests.
- [ ] Test Proxmox, the Claude API and Spotify with real accounts, and the battery widget on a MacBook.
- [ ] Check the [terms of Open-Meteo](https://open-meteo.com/en/terms); the free service is for non-commercial use.

## For each release

1. Set `MARKETING_VERSION` in `Config/Glasdeck.xcconfig` and raise `CURRENT_PROJECT_VERSION`.
2. Move the entries under *Unreleased* in [CHANGELOG.md](../CHANGELOG.md) to the new version.
3. If the profile format has changed, add a sample file of the released format to the tests.
4. Run the package tests and the self-test, also with `--editor` and `--looks`.
5. Archive with the Developer ID certificate, notarize with `xcrun notarytool submit --wait` and attach the ticket with `xcrun stapler staple`.
6. Start the result on a Mac that has never seen Glasdeck and go through the first steps of the README.
7. Create a GitHub release with the tag `v<version>`. The app compares this tag with its own version and tells users about it.
8. Update the Homebrew cask, once there is one.
