# Publishing a release

Releases use the Apple Developer team `6RX8GEVB43` and go to [nikstar/scratchpad-app](https://github.com/nikstar/scratchpad-app/releases). You need a Mac with that team signed into Xcode, the Scratchpad Sparkle key in your Keychain, and the GitHub CLI signed in.

1. In the Scratchpad target, raise `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION`. Sparkle orders updates by the second, so it must increase every time.
2. Write the release notes in `docs/releases/<version>.md`. They appear on GitHub and in the update window.
3. Run the tests, commit, and push the release commit to `main`.
4. Run `scripts/release.sh`. It archives the committed source for Apple silicon and Intel, notarizes it through Xcode, checks the app extracted from the final ZIP, and signs the update feed. If Apple is still processing, run it again at the same commit; it resumes the same submission.
5. Run `scripts/release.sh --publish`. It tags the commit `v<version>` and publishes the ZIP, its checksum, and `appcast.xml` together.

Artifacts are in `build/releases/<commit>/`. Keep that folder until the release is published.

To install the exact build you published, run `scripts/install.sh build/releases/<commit>/export/Scratchpad.app`.

## The update key

Updates are signed with an Ed25519 key stored in the Keychain under the account `me.nikstar.Scratchpad`. Installed copies trust the matching `SUPublicEDKey` in `Scratchpad/Info.plist`, so keep that value and back up the private key. Sparkle's `generate_keys --account me.nikstar.Scratchpad -x <file>` exports it; store the file somewhere secure and never commit it.

Every release must include `appcast.xml`. The app reads it from `releases/latest/download/appcast.xml`, so a latest release without one breaks update checks.
