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

1. Bump `MARKETING_VERSION` (and `CURRENT_PROJECT_VERSION`) in `project.yml`, run
   `xcodegen generate`, and merge to `main`.
2. Run `Tools/Release/release-direct.sh`.
3. Tag and release: `git tag -s v<version> -m "Link Stripper <version>"`, push the tag, and
   `gh release create v<version> build/direct/LinkStripper-<version>.zip`.
4. In [silkyapps/homebrew-tap](https://github.com/silkyapps/homebrew-tap), set `version`
   and `sha256` in `Casks/link-stripper.rb`, check with `brew style` and
   `brew audit --cask --strict --online silkyapps/tap/link-stripper`, and push.

The tag is `v` plus the app's version string (`v1.0`), so the cask's download URL can be
built from its `version`.
