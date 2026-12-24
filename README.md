<p align="center">
  <img src="docs/images/skylight-bridge-app-icon.png" width="112" height="112" alt="Skylight Bridge app icon">
</p>

<h1 align="center">Skylight Bridge for macOS</h1>

<p align="center">
  <strong>Keep your Skylight Calendar useful with the Apple Photos, Reminders, and recipes you choose on your Mac.</strong>
</p>

<p align="center">
  <code>macOS 26+</code> &bull; <code>opt-in mappings</code> &bull; <code>Swift 6.2</code>
</p>

<p align="center">
  <a href="https://github.com/oliverames/skylight-bridge/releases/tag/v1.7.3">
    <img src="https://img.shields.io/badge/macOS-v1.7.3-f5a542?style=flat-square&logo=apple&logoColor=white" alt="macOS release 1.7.3">
  </a>
  <a href="#license">
    <img src="https://img.shields.io/badge/license-all%20rights%20reserved-f5a542?style=flat-square" alt="All rights reserved">
  </a>
  <a href="#ios-companion">
    <img src="https://img.shields.io/badge/iOS-companion%20in%20development-f5a542?style=flat-square&logo=apple&logoColor=white" alt="iOS companion in development">
  </a>
  <a href="https://www.buymeacoffee.com/oliverames">
    <img src="https://img.shields.io/badge/Buy_Me_a_Coffee-support-f5a542?style=flat-square&logo=buy-me-a-coffee&logoColor=white" alt="Buy Me a Coffee">
  </a>
</p>

---

Skylight Bridge is a native macOS app for households that use a Skylight Calendar alongside Apple Photos, Apple Reminders, and Apple Notes. It mirrors only the albums, lists, folders, recipes, and individual photos you explicitly select. Photos remain one-way from Apple, while Reminders, recipes, and chores can be linked in both directions.

Skylight Bridge is independently maintained and uses a private Skylight API that can change without notice. The repository includes Developer ID packaging, notarization, and signed-update scripts. See the release assets for a distributable build.

## Why This Exists

Skylight works best when it reflects the household's actual routines. The trouble is that those routines usually already live elsewhere: the family photo library, a Reminders list, a recipe folder, or the chore chart everyone checks on a phone.

Without a bridge, keeping a Skylight Calendar current means maintaining the same information twice. Skylight Bridge handles the repeat work while leaving control with the person who owns the Apple data. A shared screen stays useful, and no one has to upload the same photo or retype the same task again.

This is a practical Mac utility, not a second household database. Every mapping is opt-in, and the Activity screen gives you a clear record of what the bridge changes.

## Quick Start

1. Go to the [latest macOS release](https://github.com/oliverames/skylight-bridge/releases/latest) and download the `.dmg` file.
2. Open the downloaded disk image and drag **Skylight Bridge** into **Applications**.
3. Open Skylight Bridge from Applications.
4. The app checks for signed updates, and **Skylight Bridge > Check for Updates…** is always available when you want to check manually.

The source version is 1.7.3. Its OAuth implementation uses Proof Key for Code Exchange (PKCE), passing a code challenge during authorization and its verifier during token exchange. Current release notes and downloads are on [GitHub Releases](https://github.com/oliverames/skylight-bridge/releases).

<p align="center">
  <img src="docs/images/overview.png" width="820" alt="Skylight Bridge Overview on macOS, showing selected Apple Photos, Reminders, and recipes sources ready to sync">
</p>

<p align="center">
  <sub>One Mac workspace for the selected parts of your Apple life that belong on a shared Skylight Calendar.</sub>
</p>

## First sync

1. Open **Account** and sign in to your Skylight account. If it uses two-step verification, choose **Sign In on Skylight's Page**, available in versions after 1.7.3. The app finds available frames and devices.
2. Add and enable the source you want in Photos, Reminders, Chores, or Recipes. Grant only the Apple permissions that source needs.
3. Select **Sync Now**, then use **Activity** to review the result. The overview always shows which sources are ready to sync.

The menu bar keeps the app close at hand. It shows sync status, runs a sync when the app is ready, and directs you to sign in, configure a mapping, or inspect Activity when that is the next useful step. You can also run sync automatically every 10 to 240 minutes, launch the app at login, or keep it in the menu bar without a Dock icon.

## What Skylight Bridge can map

### Apple Photos to Skylight albums

Map an album, folder, shared album, Favorites, another smart album, or selected individual photos to a Skylight album. You choose exactly what is included, so Skylight Bridge never uploads the whole library.

The app renders edited RAW, ProRAW, HEIC, HDR, and wide-gamut assets as displayable sRGB JPEGs. For individually selected photos, Apple Intelligence can create a concise name on your Mac after the picker closes. That local name becomes the caption on the bridge-linked Skylight copy without renaming or changing the photo in Apple Photos.

Apple Photos remains one-way to Skylight. The bridge never edits or deletes the original photo library. Generated selected-photo names are local bridge labels, not Apple Photos titles, and are published only as captions on bridge-linked Skylight copies. For a selected photo, the bridge can remove only the Skylight copy that it created and recorded as its own.

### Apple Reminders and Skylight lists

Map an entire list or selected reminders in either direction. Two-way mappings preserve additions from both sides, adopt matching items instead of duplicating them, and keep linked list titles and colors in sync after the first baseline. If the same field changes in both places, the mapping follows your selected conflict policy.

Renaming a linked list does not break the mapping. Skylight Bridge retains the relationship and updates the list already connected on the other side.

### Apple Notes and Skylight Recipe Box

Map a recipe folder or selected recipe notes to Skylight's Recipe Box. Skylight Bridge parses each recipe into its title, description, servings, prep and cook times, ingredients, instructions, tags, and source URL.

With the **Automatic** recipe setting, Apple Intelligence runs on your Mac to choose the best existing Skylight category and add a fitting emoji when the title needs one. Recipe content stays on the Mac for this classification. If Apple Intelligence is unavailable, the recipe still syncs without automatic classification.

For two-way recipe sync, Skylight Bridge can create notes from new Skylight recipes and update linked notes after changes. It formats those notes with a title heading, section headings, native ingredient bullets, and numbered instruction lists. Notes with attachments are never rewritten.

### Skylight Chore Chart and Apple Reminders

Connect the Skylight Chore Chart with an Apple Reminders list for each selected household member. The app creates or reuses the list and keeps the mapping two-way.

Recurring chores remain recurring in Reminders. Completing or reopening a chore on either side updates that day's occurrence on the other.

## What stays under your control

| Setting or safeguard | How it works |
| --- | --- |
| Selection | Nothing syncs until you create and enable a mapping. Unselected albums, lists, notes, folders, and photos stay out of scope. |
| Preview mode | The app plans and logs changes without applying them until you explicitly switch to live sync. |
| Deletion | Bridge-managed cleanup is limited to Skylight records the app created or explicitly adopted. It does not delete manual Skylight content. |
| Photos privacy | Exports use the current edited appearance, preserve aspect ratio, convert to sRGB JPEG, and remove GPS and XMP metadata by default. |
| Notes safety | Apple Notes change only when you explicitly enable two-way recipe sync. Notes with attachments are never rewritten. |
| Selected-photo names | On supported Macs, Apple Intelligence generates a name only after you have finished selecting the photo. The name stays with the local mapping, becomes the caption of its bridge-linked Skylight copy, and is never written to Apple Photos. |
| Credentials | Skylight credentials and OAuth tokens stay in the macOS Keychain, not in configuration files or logs. Signing in on Skylight's page saves only the tokens. |
| Crash reports | Release builds send crash reports and sync error codes to the developer through Sentry, without account, household, list, note, photo, or file names. Turn it off in Sync > Privacy. See [PRIVACY.md](PRIVACY.md). |
| iCloud | The private CloudKit database stores shared preferences and individual-photo mapping metadata. It never stores Skylight credentials or Apple Notes content. If iCloud sharing cannot save because its production schema needs deployment, the app keeps the local change and records a clear retry message in Activity. |

There is deliberately no calendar sync interface. Google Calendar already covers that need well. Routines and Task Box are also outside the product interface.

## Free to use, supported when it has earned it

Skylight Bridge is a free Mac app. After it has actually applied 50, 500, 2,000, or 10,000 changes between your selected Apple sources and Skylight, it may offer a Buy Me a Coffee link. The prompt names the number of changes it has completed, appears only while the app is connected and idle, and is spaced at least 30 days apart. **Don't Ask Again** turns it off permanently.

This is a Mac-only, optional support prompt. It uses the local sync total to show the value the bridge has delivered, and it does not use an App Store donation flow.

## iOS companion

The [iOS companion repository](https://github.com/oliverames/skylight-bridge-ios) implements shared preferences and selected individual-photo mappings for iPhone, with private CloudKit reconciliation between the phone and Mac.

The Mac remains the Skylight authentication and synchronization engine. The iOS app does not implement Apple Notes folder access. The companion has its own source and release process.

## Requirements

| Requirement | Notes |
| --- | --- |
| macOS | macOS 26 or later |
| On-device selected-photo names | macOS 27 or later with Apple Intelligence available on the Mac. The rest of the app continues to run on macOS 26 or later. |
| Skylight account | Required to discover frames, devices, and destinations |
| Skylight subscription | Calendar Plus is required for photos and recipes. Basic lists and chores are included without Plus. See the subscription details below. |
| Apple permissions | Photos, Reminders, and Apple Events access are requested only for the sources you configure |
| Network access | Needed to connect to Skylight and download iCloud-only photo originals when selected |

## Questions people ask

### Do I need a Skylight subscription?

Skylight Bridge is free. Skylight's own subscription requirements still apply to the features you use on your Calendar.

| Bridge feature | Skylight Calendar subscription requirement |
| --- | --- |
| Reminders linked to Skylight lists | Lists are a basic feature, included without Plus. |
| Chores linked to Apple Reminders | Basic chores are included without Plus. Chore rewards require Plus. |
| Apple Photos displayed on Skylight Calendar | Calendar Plus is required for the photo screensaver. |
| Apple Notes recipes in Skylight Recipe Box | Calendar Plus is required for meal planning with recipes. |

These requirements come from Skylight's [subscription guide](https://skylight.zendesk.com/hc/en-us/articles/36009559376795-Does-Skylight-Calendar-require-a-subscription) and [Calendar Plus description](https://skylight.zendesk.com/hc/en-us/articles/32171114576283-What-is-Calendar-Plus). The bridge does not unlock paid Skylight features. Private API access on an account without Plus has not been verified, so the table describes Skylight's feature requirements rather than a guarantee of every bridge operation on that account.

### Does it work with Skylight's two-step verification?

Version 1.7.3 does not. Later versions can open Skylight's own sign-in page, where you enter your password and the code Skylight emails you. If that session ends, the app asks you to sign in there again. It can't renew the session with a saved password, because Skylight wants a new code each time.

### Does Skylight Bridge copy my entire photo library or every Reminders list?

No. You choose each mapping. The app does not start with a whole-library import or a blanket list sync.

### Can it delete my original Apple photos?

No. Apple Photos is source-only. Removing a photo mapping can remove a bridge-created Skylight copy, but it does not alter the original photo in Apple Photos.

### Will selected-photo names rename photos in Apple Photos?

No. The name is a local label for a hand-picked photo in Skylight Bridge. It is generated only after selection finishes, becomes the caption of its bridge-linked Skylight copy, and does not change the Apple Photos title, metadata, or library.

### Is Skylight Bridge an official Skylight app?

No. Skylight Bridge is an independent project by Oliver Ames. Skylight does not publish a supported public API, so changes on Skylight's side can affect compatibility.

### Does it work on iPhone?

The native iOS companion has its own source and release process. Check that project for its supported iPhone version.

### Can I sync Google Calendar through Skylight Bridge?

No. The product intentionally does not add a calendar sync layer where Google Calendar already provides one.

## Build and Development

The signing inputs below apply to the local build script:

| Variable | Required | Default | Purpose |
| --- | --- | --- | --- |
| `CODESIGN_IDENTITY` | For Developer ID signing | Oliver's matching installed identity when available | Sign the app bundle |
| `DEVELOPER_ID_PROFILE` | For Developer ID signing with CloudKit | Profile from an existing installed app when available | Authorize the CloudKit container |

The package manifest requires Swift 6.2 or later and macOS 26. Building also requires access to the private `skylight-bridge-ios` package and credentials for a signed local app. Features compiled for newer operating systems require an SDK that provides those APIs.

`SkylightBridge.xcodeproj` builds the same sources in Xcode, signed ad hoc and without the CloudKit entitlement. It is generated from `project.yml`: run `xcodegen generate` after adding or moving files or changing a dependency in `Package.swift`, and commit both. Releases are still built by the scripts from the package.

```bash
git clone https://github.com/oliverames/skylight-bridge.git
cd skylight-bridge
./script/run_tests.sh
./script/build_and_run.sh --verify
```

Local bundles have crash reporting off. `SKYLIGHT_SENTRY=1 ./script/build_and_run.sh` writes the Sentry DSN from 1Password into the bundle, and a Debug build then reports only when launched with `-SkylightCrashReports YES`. `-SkylightSentryTest message` (or `error`, `crash`) sends a fixed check and quits before loading any configuration or Apple data. `script/build_release.sh` writes and verifies the DSN in every release, extracts a dSYM, and uploads it to Sentry with `script/upload_dsyms.sh`; `SKIP_SENTRY=1` skips only the upload.

The test suite covers sync planning, recurrence conversion, parsers, authentication, configuration compatibility, and API request contracts. The local run script builds and verifies the bundle.

For deeper technical detail, read the [product specification](docs/PRODUCT_SPEC.md) and [API evidence and compatibility notes](docs/API_EVIDENCE.md).

## License

All rights reserved. This repository is source available for evaluation and reference only. No license is granted to copy, modify, distribute, or operate the software without permission from Oliver Ames.

---

<p align="center">
  <a href="https://www.buymeacoffee.com/oliverames">
    <img src="https://img.shields.io/badge/Buy_Me_a_Coffee-support-f5a542?style=for-the-badge&logo=buy-me-a-coffee&logoColor=white" alt="Buy Me a Coffee">
  </a>
</p>

<p align="center">
  <sub>
    Built by <a href="https://ames.consulting">Oliver Ames</a> in Vermont
    &bull; <a href="https://github.com/oliverames">GitHub</a>
    &bull; <a href="https://linkedin.com/in/oliverames">LinkedIn</a>
    &bull; <a href="https://bsky.app/profile/oliverames.bsky.social">Bluesky</a>
  </sub>
</p>
