# Stills backend: `extract-recipe`

A small Supabase Edge Function (Deno) that holds the Anthropic API key. The app posts what it learned on device (caption, timed transcript, on-screen text, up to 32 small JPEG frames). The function asks Claude for a structured recipe, with a photo choice per step, and returns it.

**Privacy: nothing is stored.** No database, no storage, no request-body logging. Logs contain only body size, frame count, model, latency, token counts and error code. The video itself never leaves the phone; only the frames and text listed above are sent to Anthropic.

## Layout

- `supabase/functions/_shared/schema.ts` zod request schema and limits, plus the model-output schema (snake_case `RecipeDraft` + `is_recipe`).
- `supabase/functions/_shared/prompt.ts` system prompt and user-content builder.
- `supabase/functions/_shared/claude.ts` `extractRecipe(input, deps)`: SDK call, error mapping, output clean-up.
- `supabase/functions/_shared/handler.ts` `handleRequest(req, deps)`: web-standard `Request`/`Response`.
- `supabase/functions/_shared/deps.ts` real dependencies (SDK client, env, logging).
- `supabase/functions/extract-recipe/` Deno entrypoint and import map (`deno.json`; maps `@anthropic-ai/sdk` and `zod` to pinned `npm:` packages).
- `test/` Node tests; no network.

Core code is runtime-agnostic and uses `.ts` relative imports, so Node 22.18+ runs it directly.

## Endpoint

`POST /functions/v1/extract-recipe` (JSON). Other methods get 405; `OPTIONS` answers CORS preflight.

Request (matches `ExtractionRequestBody` in StillsCore):

```json
{
  "version": 1,
  "source": { "platform": "tiktok", "url": "...", "author_name": "...", "author_url": "...", "caption": "...", "thumbnail_url": "..." },
  "duration": 75.0,
  "transcript": [{ "start": 3.2, "end": 6.0, "text": "..." }],
  "overlays": [{ "start": 0, "end": 5, "text": "...", "coverage": 0.12 }],
  "frames": [{ "id": "f00040", "time": 4.0, "jpeg_base64": "..." }],
  "locale_identifier": "en-US"
}
```

Limits: `version` must be 1; at most 32 frames (unique ids), each base64 at most 600 000 chars; at most 400 overlays; transcript text is truncated to 40 000 chars in the prompt; body at most 12 MB (413).

Success (200): `{ "recipe": <RecipeDraft>, "model": "claude-opus-5-5" }`. The recipe uses the snake_case keys of `RecipeDraft`/`IngredientDraft`/`StepDraft`. Null optionals are omitted; `title`, `ingredients`, `steps`, `tags`, `notes` are always present. Step `frame_id`/`hero_frame_id` are only returned if they match a frame you sent; `ingredient_indices` are range-checked; `confidence` is clamped to 0..1.

Errors: `{ "error": { "code", "message" } }`

| code | HTTP | when |
|---|---|---|
| `bad_request` | 400 (413 for oversize, 405 for wrong method) | invalid JSON or schema |
| `unauthorized` | 401 | `STILLS_CLIENT_TOKEN` set and bearer token missing/wrong |
| `no_recipe` | 422 | `is_recipe` false, or no ingredients and no steps |
| `refused` | 422 | model refused (after server-side fallback, if any) |
| `rate_limited` | 429 | Anthropic `RateLimitError` |
| `upstream` | 502 | any other API/connection error, truncated or unreadable output |

## Environment variables

| name | default | notes |
|---|---|---|
| `ANTHROPIC_API_KEY` | required | secret |
| `STILLS_MODEL` | `claude-opus-5-5` | any model ID that supports structured outputs |
| `STILLS_EFFORT` | `medium` | `low`, `medium`, `high`, `xhigh`, `max`; sets `output_config.effort` |
| `STILLS_CLIENT_TOKEN` | unset | when set, requests need `Authorization: Bearer <token>` |

## Claude API choices

- `client.beta.messages.parse` with `output_config.format = betaZodOutputFormat(schema)` (structured outputs; every key present, optionals nullable).
- Thinking is always on for Opus 5.5, so no `thinking` field, no `budget_tokens`, no prefill; depth is set by `effort`.
- Refusal fallbacks: `betas: ["server-side-fallback-2026-07-01"]` and `fallbacks: "default"`. The SDK types accept this together with structured outputs. On a model without fallback support the API runs the requested model alone, so a decline stays a decline and is returned as `refused`. `stop_reason` is checked (`refusal`, `max_tokens`) before the content is read.
- `max_tokens` is 16000, which the docs put at the edge of where streaming becomes necessary ("stream above ~16K"), so the call is not streamed. If you raise `max_tokens`, switch to `client.beta.messages.stream(...).finalMessage()`.
- The SDK client uses `maxRetries: 1` and a 100 s timeout to stay inside the Edge Function wall-clock limit.

## Develop and test

```sh
cd reel-to-recipe/backend
npm install
npm test          # node --test, no network
npm run typecheck
```

## Deploy (not done by this repo)

```sh
supabase login
supabase link --project-ref <project-ref>
supabase secrets set ANTHROPIC_API_KEY=sk-ant-... STILLS_CLIENT_TOKEN=<long random string>
# optional: supabase secrets set STILLS_MODEL=claude-sonnet-5-5 STILLS_EFFORT=medium
cd reel-to-recipe/backend
supabase functions deploy extract-recipe --no-verify-jwt
```

Shared code lives in `supabase/functions/_shared/` (the Supabase convention), so the CLI bundles it with the function. Deno was not available when this was written, so the Deno bundle has not been run; test with `supabase functions serve extract-recipe` first.

**JWT verification and the bearer token.** By default Supabase checks `Authorization: Bearer <JWT>` at the gateway, and the anon key in the app is that JWT; but it is public, so it is not real protection. The function's own check uses the same header, so the two cannot both be used. Recommended: deploy with `--no-verify-jwt` and set `STILLS_CLIENT_TOKEN`; the app then sends that token as its bearer. It is still a shared secret shipped inside the app, so treat it as a speed bump, not as authentication. Real per-device protection (App Attest, per-user rate limits) is a later step. Alternative: leave JWT verification on, leave `STILLS_CLIENT_TOKEN` unset, and send the anon key.

## Cost per import

Rough, at about 10k input and 4k output tokens (price per MTok input/output):

| model | price | per import |
|---|---|---|
| `claude-opus-5-5` (default) | $4 / $20 | about $0.12 |
| `claude-sonnet-5-5` | $2 / $10 | about $0.06 |
| `claude-haiku-5-5` | $0.10 / $0.50 | about $0.003 |

Switch with `supabase secrets set STILLS_MODEL=<id>`; no redeploy needed beyond the next cold start. The choice of model is the owner's. Quality of step-photo choice and ingredients that are shown but never said is best on larger models; check Haiku on real videos before using it.

## Point the app at it

In the app: Settings, Backend URL = `https://<project-ref>.supabase.co/functions/v1`. The app appends `/extract-recipe` and sends the bearer token if one is configured.
