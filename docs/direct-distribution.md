# Direct distribution (Homebrew)

Besides the Mac App Store, Link Stripper ships as a Developer ID–signed, notarized app for
people who install with Homebrew or download it directly. Same code, same bundle ID
(`com.silkyapps.linkstripper`), so settings carry over between the two.

The direct build differs in one way: it's compiled with `DIRECT_DISTRIBUTION`, which adds
a **Leave a Tip…** menu item and an About-box link to <https://ko-fi.com/silkyapps>. App
Store builds can only take tips through In-App Purchase (App Review Guideline 3.1.1), so
they never include that link.

## Building a release

```bash
Tools/Release/release-direct.sh                 # archive, sign, notarize, staple, zip
Tools/Release/release-direct.sh --no-notarize   # stop after signing, for testing
```

The script archives a universal (Apple chip and Intel) Release build, exports it with
`Tools/Release/ExportOptions-direct.plist` (Developer ID), and checks the result: universal
binary, Developer ID signature, hardened runtime, App Sandbox, no debug entitlement. It
then notarizes and staples the app and runs the checks Homebrew's cask audit runs
(`codesign --check-notarization`, `spctl --assess`, `gktool scan`), and writes
`build/direct/LinkStripper-<version>.zip` with its SHA-256 for the cask.

## One-time setup

- **Developer ID certificate.** Xcode manages it in the cloud for team `9UYBB522EV`
  ("Developer ID Application: Silky Apps, LLC"), so there's nothing to install.
- **Notary credentials.** Create an app-specific password at account.apple.com, then:

  ```bash
  xcrun notarytool store-credentials silkyapps-notary \
    --apple-id <Apple ID> --team-id 9UYBB522EV --password <app-specific password>
  ```

  Set `NOTARY_PROFILE` to use a different profile name.

## Publishing a release

Releases are automated by `.github/workflows/release.yml`:

1. `Tools/Release/bump-version.sh 1.2` sets the version, bumps the build number,
   regenerates the Xcode project and creates `docs/releases/1.2.md`.
2. Write the release notes in that file (the install section is added for you), then
   commit and merge to `main`.
3. Tag and push: `git tag -s v1.2 -m "Link Stripper 1.2" && git push origin v1.2`.

The workflow then checks the tag matches the app version, runs the tests, checks the Xcode
project matches `project.yml`, builds, signs, notarizes and staples the app, publishes the
GitHub Release (and re-downloads the zip to verify its checksum), updates the cask in
[silkyapps/homebrew-tap](https://github.com/silkyapps/homebrew-tap), and runs
`brew audit` on it.

### Secrets the workflow needs

Set these once under the repo's **Settings › Secrets and variables › Actions**:

| Secret | What it is |
|---|---|
| `ASC_KEY_ID`, `ASC_ISSUER_ID` | From App Store Connect › Users and Access › Integrations › App Store Connect API |
| `ASC_KEY_P8` | The contents of that key's `AuthKey_<id>.p8` file. The key needs the **Admin** role, which cloud-managed Developer ID signing requires; it's also used to notarize |
| `TAP_TOKEN` | A fine-grained GitHub token with **Contents: read and write** on `silkyapps/homebrew-tap` only |

### By hand

The same steps work locally, using the keychain's notary profile instead of the API key:

```bash
Tools/Release/release-direct.sh
git tag -s v1.2 -m "Link Stripper 1.2" && git push origin v1.2
gh release create v1.2 build/direct/LinkStripper-1.2.zip --title "Link Stripper 1.2" \
  --notes-file <(Tools/Release/release-notes.sh 1.2 <sha256>)
Tools/Release/update-cask.sh ../homebrew-tap 1.2 <sha256>   # then commit and push the tap
```

The tag is `v` plus the app's version string (`v1.2`), so the cask's download URL can be
built from its `version`.
