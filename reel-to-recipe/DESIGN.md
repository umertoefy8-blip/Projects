# Stills (working name): food videos to step-by-step recipes

An iOS app that turns a TikTok, Instagram Reel or YouTube Short into a saved recipe. Each step gets a photo taken from the video, linked back to its moment in the clip.

**Status:** v1 implemented in this folder (see README.md). Device testing, backend deployment and signing are still to do.

**Visual design:** the clickable design canvas (9 artboards: 8 screens plus the architecture diagram) is at
https://claude.ai/artifact/8sWcNvnRk83ZmrqdSX1vHY. It is private to the owner.

---

## 1. Product

### Why this app
- Caption-only import is the old baseline. Audio transcription plus on-screen text (OCR) is now expected.
- The most common complaints about existing apps are:
  - wrong or missing quantities, worst when the recipe is only in the video;
  - the core import feature locked behind a paywall.
- None of the apps surveyed attach a **photo per step taken from the video**, or let you **tap a step to replay that moment**. That is the differentiator.
- It also builds trust. When an amount looks wrong, the user can watch the moment it came from.

### v1 scope

| Must have | Later |
|---|---|
| Share-sheet import from TikTok, Reels and Shorts; paste a link; pick a saved video | Grocery list with aggregation |
| Recipe built from caption + audio + on-screen text | Meal planner |
| Low-confidence amounts flagged for review, each with a "watch the moment" link | Nutrition estimates |
| A photo per step from the video, swappable with a frame picker | Voice control; timers as Live Activities |
| Tap a step to replay its clip | Import from recipe websites |
| Fast editing of ingredients and steps | Family sharing |
| Cook mode: screen stays awake, big type, swipe between steps, timers | Android and web |
| Servings scaler, unit conversion, ingredient checklist | |
| Collections, tags and search | |
| Background processing with progress and a notification when done | |

### Screens (see canvas)
1. **Library.** A grid of recipes. An importing placeholder card appears instantly; search and filter chips.
2. **Share extension.** A thin sheet with:
   - the caption preview;
   - "Attach the next video I save";
   - a collection picker.
3. **Add a recipe.** Options:
   - a link detected on the clipboard;
   - a paste field;
   - the latest video in Photos;
   - Photos or Files pickers;
   - a screen-recording tip.

   It also explains that a link alone gives the caption and cover, while adding the video gives the full result.
4. **Building the recipe.** Staged progress: video, caption, audio, on-screen text, step photos, writing. You can leave the screen while it runs.
5. **Check the recipe.** Shows where each ingredient came from (caption, said, on screen, seen only, or guessed). Guessed and seen-only amounts are highlighted with "Watch 0:14", "Edit amount" and "Looks right" actions.
6. **Recipe.** In order down the page:
   - the hero frame with a play button;
   - the creator credit and a link to the original;
   - "Start cooking";
   - ingredients with a servings stepper and checkboxes;
   - steps with frame photos, timestamps, ingredients used and timers.
7. **Cook mode.** Dark theme, one step per screen, a large photo, and "Watch this step 0:21–0:32". Shows the ingredients for that step and its timers. Timers keep running across steps.
8. **Swap a step photo.** A filmstrip around the step's time window. The suggested frame is marked, and the reasons other frames lost are explained (blurry, covered by text, hand in the way).

---

## 2. Architecture

```
Share sheet / paste link ─► Link resolver ─(caption + cover)──────────────► Recipe writer ─► Library ─► Recipe / Cook mode
                                   ┆ (video saved later)                       ▲   ┆ fallback
Saved video (Photos/Files) ─► Video file ─► Speech (timed transcript) ─┐     │   ┆
                                            OCR (timed on-screen text) ─┼─────┘   Apple on-device model
                                            Frame scout (~24 candidates)┘
```

### 2.1 Ingestion
- **Share extension.**
  - It accepts a web URL or text and pulls the first URL out of either payload.
  - The activation rule is a dictionary: `NSExtensionActivationSupportsWebURLWithMaxCount`, `…TextWithMaxCount`, plus matching type identifiers. The `TRUEPREDICATE` shortcut is rejected at TestFlight.
  - The extension stays thin, because of the roughly 120 MB memory limit. It only writes an `ImportRequest` JSON to the App Group container.
  - The main app picks the request up when it next comes to the foreground. A share extension cannot reliably open its host app.
- **Link resolver.**
  - Follows redirects (for example `vm.tiktok.com` short links).
  - Detects the platform.
  - Fetches public metadata only: TikTok oEmbed (title/caption, author, thumbnail) and YouTube oEmbed.
  - Instagram uses Meta's tokenless oEmbed, best effort: the caption and thumbnail may be missing.
- **Video.** The user supplies the video: a file they saved to Photos (for example TikTok's own "Save video"), a screen recording, or a file from Files.
  - "Attach the next video I save" matches the first video added to Photos after the share time. This needs Photos access; limited access works.
  - We keep a reference to the Photos asset rather than a copy. Files imports are copied into the app container.
- **We never download media from other apps' servers.** That would break App Store Review Guidelines 5.2.2/5.2.3 and the platforms' terms.

### 2.2 On-device analysis (the `MediaAnalysis` module)
| Stage | API | Output |
|---|---|---|
| Audio → text | `SpeechAnalyzer` + `SpeechTranscriber(.offlineTranscription)`, `attributeOptions: [.audioTimeRange]`. Model download via `AssetInventory`. Locale taken from the caption's language via `NLLanguageRecognizer`, falling back to the device locale. | `[TranscriptSegment(start, end, text)]` |
| Frame sampling | `AVAssetImageGenerator.images(for:)` at 2 fps, `maximumSize` 720 px, tolerance ±0.25 s | frames + timestamps |
| On-screen text | `RecognizeTextRequest` at 1 fps; identical consecutive overlays are merged | `[TextOverlay(start, end, text, boxes)]` |
| Frame scout | Sharpness: Laplacian variance (vImage). Aesthetics: `CalculateImageAestheticsScoresRequest`. Penalty for text covering the frame (OCR boxes). Scene segmentation: `GenerateImageFeaturePrintRequest` distance. | ~24 candidate frames (512 px) with scores |

Each stage writes a checkpoint to disk, so a long import can resume after interruption. The whole job runs as a `BGContinuedProcessingTask`, which is started by the user's tap and reports real `Progress` to the system's progress UI.

### 2.3 Recipe writer (the `RecipeWriter` module)
- **Input:**
  - the caption;
  - the timed transcript;
  - the timed on-screen text;
  - candidate frames with IDs and timestamps.
- **Output:** a structured `RecipeDraft`:
  - title, servings and times;
  - ingredients, each with quantity, unit, name, note, `source` (caption, said, on screen, seen, inferred), `confidence` and `evidenceTime`;
  - steps, each with text, `start`/`end`, timer seconds, the ingredients used and the chosen frame ID;
  - tags and notes.
- **Engines,** all behind one `RecipeWriting` protocol:
  1. **Claude via a small backend** (recommended).
     - The backend holds the API key, checks App Attest, applies rate limits and stores nothing.
     - It uses structured outputs (`output_config.format` with a JSON schema).
     - Because it can see the frames, it catches ingredients that are shown but never said, and it chooses step photos.
  2. **Apple Foundation Models on device.**
     - Free, private and offline, but text-only on iOS 26 and a 4096-token context there.
     - The inputs are chunked to fit `contextSize`.
     - iOS 27 adds image attachments.
     - Needs an Apple Intelligence-capable device. Guardrail false positives must be handled.
  3. **Heuristic caption parser.** The last resort: regex over the ingredient lines in the caption.
- **Post-processing:**
  - parse quantities into fractions and normalise units;
  - map each step to a photo (the LLM's choice, or else the best-scored frame inside the step's time window);
  - re-extract the chosen frames at 1080 px;
  - detect timers in the step text.

### 2.4 Data model (SwiftData; CloudKit-safe: every property optional or defaulted, no unique constraints)
- `Recipe`
  - Fields: title, servings, minutes, tags, notes, createdAt, status (`importing`, `ready`, `failed`).
  - Links: `source` (platform, url, author, caption, thumbnail), `heroPhoto`, `ingredients[]`, `steps[]`, `videoRef` (Photos `localIdentifier` or file bookmark), `collections[]`.
- `Ingredient`: order, group, quantity, quantityText, unit, name, note, source, confidence, needsReview, evidenceTime.
- `Step`: order, text, start, end, timerSeconds, ingredientIndices, `photo`.
- `Photo`: file name (`@Attribute(.externalStorage)` or a file in the app container), timestamp, size, scores.
- `Collection`: name, `recipes[]`.
- `ImportJob`: input, stage, progress, checkpoint paths, error, createdAt. This is local only and never synced.

### 2.5 Tech stack
- Swift 6 / SwiftUI, Xcode 27 (Swift 6.4).
- **Deployment target iOS 26.** iOS 27 extras sit behind `#available`.
- The project is generated with XcodeGen (`project.yml`).
- Logic lives in a local Swift package, `StillsKit`, with modules `Models`, `Ingestion`, `MediaAnalysis`, `RecipeWriter`, `Persistence` and `DesignSystem`. App UI targets sit on top.
- Backend: one small HTTPS function (TypeScript, official Anthropic SDK). The host is still to be decided; see the decisions below.

---

## 3. Build plan (sub-agents run on Sonnet)

**Phase 0 — foundation (lead).** Repository layout, `project.yml` (app, share extension, unit and UI tests) and the `StillsKit` package. Shared DTOs and protocols are frozen first so the agents can work in parallel without conflicts.

**Phase 1 — five Sonnet agents in parallel, each in its own git worktree, each owning one module plus its tests:**

| Agent | Owns |
|---|---|
| A · Ingestion | URL extraction/resolution, oEmbed clients, share extension, App Group handoff, "next saved video" matcher |
| B · Media analysis | Frame sampler, OCR merge, speech transcription, frame scoring and selection |
| C · Recipe writer | Prompt and JSON schema, backend client, Foundation Models adapter, heuristic parser, quantity/unit/timer post-processing |
| D · Backend | Extraction function (Anthropic SDK, structured outputs, refusal fallback), App Attest check, rate limit, tests with a mocked API |
| E · UI | All 8 screens from the canvas, design tokens, cook mode, frame picker, accessibility |

**Phase 2 — integration (lead plus one agent).**
- Import orchestration: the job state machine, checkpoints, `BGContinuedProcessingTask` and the completion notification.
- Wiring the persistence layer to the UI.
- A Sonnet review agent checks correctness and accessibility, then fixes are applied.

**Phase 3 — device testing and TestFlight** on your Mac and iPhone.

### Testing
- Unit tests (Swift Testing) for:
  - URL extraction and resolution;
  - oEmbed decoding;
  - quantity parsing, scaling and unit conversion;
  - timer detection;
  - transcript/OCR alignment;
  - frame scoring on fixture images;
  - `RecipeDraft` JSON decoding.
- Pipeline tests on a few sample cooking videos you supply (your own saved videos).
- UI tests (XCUITest) for the import → review → cook flow; snapshot tests for each screen.
- Backend tests against a mocked Claude API.
- Optionally, a small paid evaluation: about 20 videos scored for ingredient recall and precision. This runs only with your approval of the spend.

---

## 4. Decisions needed

| # | Decision | Recommendation |
|---|---|---|
| 1 | Approve the screens, or say what to change. Confirm or replace the working name "Stills". | — |
| 2 | Recipe-writing engine | Claude via a backend, with the on-device model as offline fallback |
| 3 | Claude model (rough cost per import, about 10k tokens in / 4k out) | Default Opus 5.5 (≈ $0.12). Alternatives: Sonnet 5.5 (≈ $0.06), Haiku 5.5 (≈ $0.003) |
| 4 | Backend host and API key | Your choice: Supabase Edge Function (you have it connected), Cloudflare Worker, or other. It needs your Anthropic API key. |
| 5 | Getting video from links | Stay compliant: user-saved videos only, no server-side downloading |
| 6 | Where builds run (this cloud container cannot compile iOS apps) | Connect your Mac (Xcode 27) via Remote Control. Alternatives: a GitHub Actions macOS runner, or you build locally. |
| 7 | Apple Developer team, for signing, App Groups, iCloud and TestFlight | Needed before testing on a device |
| 8 | Minimum iOS | iOS 26 |

---

## 5. Research notes and sources
- App Store Review Guidelines 5.2.2 and 5.2.3 (no downloading third-party media without authorisation): https://developer.apple.com/app-store/review/guidelines/
- Meta tokenless oEmbed (June 2026): https://developers.facebook.com/blog/post/2026/06/15/tokenless-access-to-meta-oembed-apis/
- TikTok embed/oEmbed: https://developers.tiktok.com/docs/en/embed-videos
- YouTube `captions.download` requires owner OAuth, so it can't be used for transcripts: https://developers.google.com/youtube/v3/docs/captions/download
- SpeechAnalyzer (WWDC25 session 277): https://developer.apple.com/videos/play/wwdc2025/277/
- Foundation Models (WWDC25 session 301; WWDC26 session 241, which adds image input in iOS 27): https://developer.apple.com/videos/play/wwdc2026/241
- Vision updates (WWDC25 session 272): https://developer.apple.com/videos/play/wwdc2025/272/
- BGContinuedProcessingTask (WWDC25 session 227): https://developer.apple.com/videos/play/wwdc2025/227/
- Competitor accuracy and paywall complaints: https://www.whistleout.com/CellPhones/Apps/recime-app-review
- How ReciMe imports (caption first, then audio): https://recime.app/help/en/articles/11661452-import-from-tiktok

### Unverified items to check before or during the build
- Exact share-sheet payloads from each app on iOS 26/27.
- Whether TikTok's oEmbed `title` is the full caption.
- Which fields Instagram's tokenless oEmbed returns.
- Exact property names on the iOS 27 Vision and SwiftData APIs.
- The legal position on screen recording. It is user-initiated, but have counsel review it before launch.
