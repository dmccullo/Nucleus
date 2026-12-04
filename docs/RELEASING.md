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
| What you set up | Nothing | The five secrets below |

The release workflow uses whichever applies: as soon as the secrets exist, new releases are signed and notarized automatically.

### Setting up signing and notarization

1. Join the [Apple Developer Program](https://developer.apple.com/programs/).
2. In Xcode → Settings → Accounts → Manage Certificates, create a **Developer ID Application** certificate. In Keychain Access, export it (with its private key) as a `.p12` file with a password.
3. Create an [app-specific password](https://account.apple.com) for your Apple ID (Sign-In and Security → App-Specific Passwords).
4. In the GitHub repository: Settings → Secrets and variables → Actions → **New repository secret**, add:

   | Secret | Value |
   | --- | --- |
   | `MACOS_CERTIFICATE_P12` | The `.p12` file, base64-encoded: `base64 -i cert.p12 \| pbcopy` |
   | `MACOS_CERTIFICATE_PASSWORD` | The `.p12` export password |
   | `MACOS_SIGN_IDENTITY` | The certificate name, e.g. `Developer ID Application: Your Name (TEAMID1234)` |
   | `NOTARY_APPLE_ID` | Your Apple ID email |
   | `NOTARY_TEAM_ID` | Your 10-character Team ID (developer.apple.com → Membership) |
   | `NOTARY_PASSWORD` | The app-specific password |

5. Push a new tag. The release notes will say the build is signed and notarized.
