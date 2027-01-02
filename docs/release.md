# Building and verifying Odock

The app requires macOS 14 or later. Build on macOS with Swift 6 and a recent SDK that includes the Liquid Glass APIs. The default package targets the build machine’s architecture. Check the architecture printed by the installer verifier before sharing.

## Local testing

Run these commands from the project root. The suites use temporary directories. To check migration compatibility, set ODOCK_TEST_LAYOUT to a directory containing copies of profiles.json and configuration.json. Keep any real user data out of Git.

```sh
bash scripts/check-models.sh
bash scripts/check-tools.sh
bash scripts/build-dmg.sh
bash scripts/verify-release.sh 1.41.0
```

Without a Developer ID identity the build is ad hoc signed. Gatekeeper may prevent it opening. The disk image checksum validates file integrity, but cannot establish publisher identity. Do not disable Gatekeeper.

## Developer ID distribution

Use the signing Mac’s login keychain. Configure a Developer ID Application certificate with its private key and a notarytool keychain profile. Keep credentials outside the repository. The production build sends the signed app archive and installer to Apple for notarization. Only run this path when authorized to submit both artifacts.

```sh
export ODOCK_SIGN_IDENTITY='Developer ID Application: Your Organization (TEAMID)'
export ODOCK_NOTARY_PROFILE='your-keychain-profile'
bash scripts/build-dmg.sh --production
bash scripts/verify-release.sh 1.41.0 --production
```

The production path requires the two variables, signs with hardened runtime and secure timestamping, submits both artifacts, staples the tickets and assesses the app. A missing identity or failed notarization stops packaging. Do not publish an older file left in dist after a failed build.

## Release checklist

1. Match the version in Info.plist, Git tag and release notes. Record architecture, signing and notarization status.
2. Run both suites and check the mounted DMG with the script above. Verify the app in a clean macOS account with default privacy settings.
3. Test an upgrade from the prior release. Confirm profile ID, dock order, edges, enabled states and pinned items. Exercise lock, undo, recovery, secondary displays, reduced motion and login.
4. Test permissions individually on hardware, including Accessibility, Screen Recording, Calendar and Automation. Review network-backed integrations with test accounts.
5. Attach Odock.dmg and Odock.dmg.sha256 to the exact tested commit. Check the published asset digest against the local digest.

## Data and permissions

Website icons contact site origins and linked icon hosts. Enable local placeholders under App settings to skip those requests. Fetches use an ephemeral, cookieless session and bounded responses. Cloud sync remains optional. Changes on both Macs pause synchronization for review, including after restarting the receiving Mac. An existing subscription without a saved comparison baseline may need to be reselected after upgrading.

The updater checks the GitHub repository, tag, expected asset URL, byte count and published SHA-256 digest. It creates a local layout backup before downloading. Updates without a compatible digest require manual review. It never installs automatically.
