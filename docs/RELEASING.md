# Releasing Nucleus

Releases are built, signed and notarized on your Mac, then published on GitHub's **Releases** page as a DMG and a ZIP. Installed copies of Nucleus update themselves through [Sparkle](https://sparkle-project.org): they check `appcast.xml` in this repository once a day, and offer the new version when one is listed.

## One-time setup

You need the Apple Developer account for team **TJTJGTN329**, Xcode, and the GitHub CLI (`brew install gh`, then `gh auth login`).

1. **Developer ID certificate.** In Xcode → Settings → Accounts, select the team → **Manage Certificates…** → **+** → **Developer ID Application**. Only the team's Account Holder can create one. It goes into your login keychain, where the release script finds it.

2. **Notarization credentials.** Create an app-specific password for your Apple ID at [account.apple.com](https://account.apple.com) → Sign-In and Security → App-Specific Passwords. Then save it in your keychain under the name `nucleus-notary`:

   ```bash
   xcrun notarytool store-credentials nucleus-notary --apple-id YOUR_APPLE_ID_EMAIL --team-id TJTJGTN329
   ```

   It asks for the app-specific password. Nothing is stored in the repository.

3. **Sparkle update key.** Sparkle signs every update, so installed copies only accept updates from you:

   ```bash
   cd ~/dev/nucleus
   scripts/bundle.sh          # once, so Sparkle's tools are downloaded
   scripts/setup-sparkle-keys.sh
   git add scripts/sparkle-public-key.txt && git commit -m "Add Sparkle public key" && git push
   ```

   The **private** key stays in your login keychain. Back it up and keep it safe: without it you can't ship updates to people who already have Nucleus. To export a copy:

   ```bash
   .build/artifacts/sparkle/Sparkle/bin/generate_keys -x ~/Desktop/nucleus-sparkle-private-key
   ```

   Store that file in your password manager, then delete it from the Desktop.

## Each release

First write what's new in `docs/releases/<version>.md` (e.g. `docs/releases/0.2.0.md`) and commit it. It becomes the release notes on GitHub, which Sparkle's update window shows. Then:

```bash
cd ~/dev/nucleus
scripts/release.sh 0.1.0
```

It takes a few minutes. The script:

1. checks you're on a clean `main`, signed in to GitHub, with the certificate, notarization credentials and Sparkle key in place;
2. builds `Nucleus.app` for Apple silicon and signs it (and the Sparkle framework inside it) with your Developer ID;
3. packages `Nucleus-0.1.0.dmg` and `.zip`, sends the DMG to Apple for notarization, and staples the ticket;
4. signs the DMG for Sparkle and adds a new entry to `appcast.xml`;
5. publishes the **Nucleus 0.1.0** release on GitHub with both files, then commits and pushes `appcast.xml`. Within a day, everyone running Nucleus is offered the update; **Nucleus → Check for Updates…** gets it straight away.

Version numbers follow `major.minor.patch` and must go up with each release; Sparkle compares them to decide what's newer.

## Builds for yourself

`scripts/bundle.sh` without `SIGN_IDENTITY` makes an ad-hoc-signed `dist/Nucleus.app` for your own Mac, the same as before. Once `scripts/sparkle-public-key.txt` exists, those builds also check for updates.
