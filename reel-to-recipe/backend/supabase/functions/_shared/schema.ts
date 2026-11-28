import { z } from "zod";

export const LIMITS = {
  maxFrames: 32,
  maxFrameBase64Chars: 600_000,
  maxTranscriptChars: 40_000,
  maxOverlays: 400,
  maxBodyBytes: 12 * 1024 * 1024,
} as const;

const num = z.number().finite();
const opt = <T extends z.ZodType>(t: T) => t.nullish();

export const PlatformSchema = z.enum(["tiktok", "instagram", "youtube", "facebook", "pinterest", "other"]);

export const RequestSchema = z.object({
  version: z.literal(1),
  source: z.object({
    platform: PlatformSchema,
    url: opt(z.string()),
    author_name: opt(z.string()),
    author_url: opt(z.string()),
    caption: opt(z.string()),
    thumbnail_url: opt(z.string()),
  }),
  duration: opt(num),
  transcript: z.array(z.object({ start: num, end: num, text: z.string() })),
  overlays: z.array(z.object({ start: num, end: num, text: z.string(), coverage: num })).max(LIMITS.maxOverlays),
  frames: z
    .array(
      z.object({
        id: z.string().min(1).max(64),
        time: num,
        jpeg_base64: z
          .string()
          .min(1)
          .max(LIMITS.maxFrameBase64Chars)
          .regex(/^[A-Za-z0-9+/]+={0,2}$/, "must be base64"),
      }),
    )
    .max(LIMITS.maxFrames)
    .refine((f) => new Set(f.map((x) => x.id)).size === f.length, "frame ids must be unique"),
  locale_identifier: opt(z.string()),
});

export type ExtractionRequest = z.infer<typeof RequestSchema>;

export const INGREDIENT_SOURCES = ["caption", "speech", "on_screen", "seen", "inferred"] as const;

/** Model output (structured outputs need every key present; optionals are nullable). */
export const ModelOutputSchema = z.object({
  is_recipe: z.boolean(),
  title: z.string(),
  summary: z.string().nullable(),
  servings: z.number().int().nullable(),
  prep_minutes: z.number().int().nullable(),
  cook_minutes: z.number().int().nullable(),
  total_minutes: z.number().int().nullable(),
  ingredients: z.array(
    z.object({
      quantity: z.number().nullable(),
      quantity_text: z.string().nullable(),
      unit: z.string().nullable(),
      name: z.string(),
      note: z.string().nullable(),
      group: z.string().nullable(),
      source: z.enum(INGREDIENT_SOURCES),
      confidence: z.number(),
      evidence_time: z.number().nullable(),
    }),
  ),
  steps: z.array(
    z.object({
      text: z.string(),
      start_time: z.number().nullable(),
      end_time: z.number().nullable(),
      timer_seconds: z.number().int().nullable(),
      ingredient_indices: z.array(z.number().int()),
      frame_id: z.string().nullable(),
    }),
  ),
  tags: z.array(z.string()),
  notes: z.array(z.string()),
  hero_frame_id: z.string().nullable(),
  language: z.string().nullable(),
});

export type ModelOutput = z.infer<typeof ModelOutputSchema>;

export type ErrorCode = "bad_request" | "no_recipe" | "refused" | "rate_limited" | "upstream" | "unauthorized";
