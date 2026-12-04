# Releasing Nucleus

Releases are built by GitHub Actions (`.github/workflows/release.yml`) and published on the repository's **Releases** page as a DMG and a ZIP. People install Nucleus from there without compiling anything.

## Cut a release

1. Make sure `main` builds and passes CI.
2. Tag the commit with a version number and push the tag:

   ```bash
   git tag v0.1.0
   git push origin v0.1.0
   ```

3. Wait about 10 minutes. The **Release** workflow tests the code, builds `Nucleus.app` for Apple silicon, packages `Nucleus-0.1.0.dmg` and `Nucleus-0.1.0.zip`, and publishes them as the **Nucleus 0.1.0** release with install instructions and a list of changes.

Version numbers follow `major.minor.patch`. The number after the `v` becomes the app's version (shown in Finder's Get Info).

To try the packaging on your own Mac without publishing anything:

```bash
scripts/bundle.sh 0.1.0 && scripts/package.sh 0.1.0   # → dist/Nucleus-0.1.0.dmg and .zip
```

## Signed and notarized vs. not

macOS checks apps downloaded from the internet.

| | Without an Apple Developer account | With one ($99/year) |
| --- | --- | --- |
| Signature | Ad-hoc | Developer ID |
| First launch | macOS blocks it; the user clicks **Open Anyway** once in System Settings → Privacy & Security | Opens normally |
| What you set up | Nothing | The four secrets below |

The release workflow uses whichever applies: as soon as the secrets exist, new releases are signed and notarized automatically.

### Setting up signing and notarization

The Team ID (`TJTJGTN329`) is already in the workflow, and it finds the Developer ID certificate by itself, so four secrets are all it needs.

1. **Create a Developer ID Application certificate** (only the team's Account Holder can): Xcode → Settings → Accounts → select the team → **Manage Certificates…** → **+** → **Developer ID Application**.
2. **Export it:** Keychain Access → login → My Certificates → right-click **Developer ID Application: … (TJTJGTN329)** → **Export…** → save as `DeveloperID.p12` with a password.
3. **Create an app-specific password** for your Apple ID at [account.apple.com](https://account.apple.com) → Sign-In and Security → App-Specific Passwords. Name it "Nucleus notarization".
4. **Add the secrets** to the repository. With the GitHub CLI (it asks for each value, so nothing lands in your shell history):

   ```bash
   cd ~/dev/nucleus
   base64 -i ~/Desktop/DeveloperID.p12 | gh secret set MACOS_CERTIFICATE_P12
   gh secret set MACOS_CERTIFICATE_PASSWORD   # the .p12 export password
   gh secret set NOTARY_APPLE_ID              # your Apple ID email
   gh secret set NOTARY_PASSWORD              # the app-specific password
   ```

   Or on github.com: repository → Settings → Secrets and variables → Actions → **New repository secret**, once for each:

   | Secret | Value |
   | --- | --- |
   | `MACOS_CERTIFICATE_P12` | The `.p12` file, base64-encoded (`base64 -i DeveloperID.p12 \| pbcopy`, then paste) |
   | `MACOS_CERTIFICATE_PASSWORD` | The `.p12` export password |
   | `NOTARY_APPLE_ID` | Your Apple ID email |
   | `NOTARY_PASSWORD` | The app-specific password |

5. **Delete the exported `.p12`** from your Desktop once it's stored as a secret.
6. Push a new tag. The release notes will say the build is signed and notarized.

Optional overrides: `MACOS_SIGN_IDENTITY` (the full certificate name, if the keychain ever holds more than one) and `NOTARY_TEAM_ID`.
