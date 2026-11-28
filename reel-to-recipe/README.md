# Stills (working name)

An iOS app that turns TikTok, Instagram Reels and YouTube Shorts food videos into recipes. Every step gets a photo taken from the video, and you can tap a step to replay that moment.

- **Design:** `DESIGN.md`. A clickable design canvas is linked from there.
- **Requirements:** iOS 26 or later, and Xcode 26 or later. Xcode 27 is supported.

## How it works

1. **Get the recipe in.** Share a link from TikTok, Instagram or YouTube, paste one, or pick a video you saved to Photos or Files.
   - A link on its own gives the post's public caption and cover image (oEmbed).
   - Step photos need the video itself, saved by you or screen-recorded.
   - Stills never downloads media from other apps. Doing so would break App Store Review Guideline 5.2.3 and the platforms' terms.
2. **Analyse on the iPhone.** These steps run on the phone:
   - SpeechAnalyzer transcribes the audio, with timings.
   - Vision reads on-screen text.
   - A "frame scout" scores sampled frames for sharpness, aesthetics, text overlap and scene changes, and shortlists about 24 candidate photos.
3. **Write the recipe.** A writer turns everything into a structured recipe. Each ingredient says where it came from (caption, speech, on screen, seen only or guessed), every step has timings, and each step is matched to a photo. Writers are tried in this order:
   - **Claude via your own small backend** (`backend/`). Used when a backend URL is set.
   - **Apple's on-device Foundation Models.** Free and private, text only.
   - **A rule-based caption parser,** as the last resort.
4. **Review and cook.** Amounts that were guessed or only seen are flagged, each with a "Watch 0:14" link. Then cook in cook mode: big type, swipe between steps, timers, and the screen stays on.

## Repository layout

```
reel-to-recipe/
  project.yml              XcodeGen spec: app, share extension, UI tests
  App/Stills/              App entry point and assets
  App/StillsShare/         Share extension (thin; hands off through the App Group inbox)
  App/StillsUITests/       XCUITest flows
  Packages/StillsKit/      All app logic, as a local Swift package
    StillsCore             Pure Swift: models, link handling, quantities/units/timers,
                           caption parser, frame selection, backend client, writer chain
                           (builds and tests on Linux too)
    StillsMedia            AVFoundation + Vision + Speech video analysis
    StillsAI               Foundation Models on-device recipe writer
    StillsData             SwiftData models and file storage for photos and videos
    StillsImport           Import pipeline: checkpoints, background task, Photos, notifications
    StillsUI               SwiftUI screens
  backend/                 Supabase Edge Function (TypeScript) that calls Claude
  scripts/ci-ios.sh        Simulator build and UI tests (used by CI)
```

## Run it

1. Generate the Xcode project:
   ```sh
   brew install xcodegen
   cd reel-to-recipe
   xcodegen generate
   open Stills.xcodeproj
   ```
2. In `project.yml`, set `DEVELOPMENT_TEAM`, `STILLS_BUNDLE_ID` and `STILLS_APP_GROUP` to your own team and identifiers, then run `xcodegen generate` again.
   - Turn on the App Group capability for both the app and the share extension in your Apple Developer account.
   - The Simulator builds without signing.
3. Run the **Stills** scheme.

Without a backend URL, recipes are written by the on-device model (on Apple Intelligence devices) or by the caption parser.

### Optional: Claude backend

See `backend/README.md` for deployment. In short:
- Deploy the `extract-recipe` function to Supabase.
- Set `ANTHROPIC_API_KEY` as a secret.
- In the app, open **Settings → Backend URL** and enter `https://<project>.supabase.co/functions/v1`. You can also bake it in with `StillsBackendURL` in `project.yml`.

The backend's default model is `claude-opus-5-5`. You can change it with `STILLS_MODEL`.

## Tests

| What | Command | Where it runs |
|---|---|---|
| Core logic (parsing, units, timers, frame selection, writers, wire format) | `swift test --package-path Packages/StillsKit` | macOS or Linux |
| Backend | `cd backend && npm ci && npm test` | Node 22 |
| App build and UI flows | `scripts/ci-ios.sh build` then `scripts/ci-ios.sh test` | macOS with Xcode 26 or later |

CI (`.github/workflows/stills.yml`) runs all three on every push that touches `reel-to-recipe/`.

## Status and known limits

- Several things need checking on real devices: what each app's share button sends, whether TikTok's oEmbed `title` is the full caption, and which fields Instagram's tokenless oEmbed returns.
- iCloud sync is designed for (the models are CloudKit-safe) but switched off in v1.
- Screen-recording imports are user-initiated. Get legal review before launch.
