import Anthropic from "@anthropic-ai/sdk";
import { betaZodOutputFormat } from "@anthropic-ai/sdk/helpers/beta/zod";
import { buildUserContent, SYSTEM_PROMPT } from "./prompt.ts";
import { ModelOutputSchema } from "./schema.ts";
import type { ErrorCode, ExtractionRequest, ModelOutput } from "./schema.ts";

export const DEFAULT_MODEL = "claude-opus-5-5";
export const DEFAULT_EFFORT = "medium";
export const MAX_TOKENS = 16000;
const EFFORTS = ["low", "medium", "high", "xhigh", "max"] as const;
export type Effort = (typeof EFFORTS)[number];

export class ExtractionError extends Error {
  code: ErrorCode;
  constructor(code: ErrorCode, message: string) {
    super(message);
    this.name = "ExtractionError";
    this.code = code;
  }
}

export interface Usage {
  input_tokens?: number;
  output_tokens?: number;
}

/** The slice of the SDK we use, so tests can inject a fake. */
export interface ParseClient {
  beta: {
    messages: {
      parse(params: any): Promise<{
        stop_reason: string | null;
        parsed_output: ModelOutput | null;
        model?: string;
        usage?: Usage;
      }>;
    };
  };
}

export interface ExtractDeps {
  client: ParseClient;
  model?: string;
  effort?: string;
}

export interface ExtractResult {
  /** Recipe in the Swift RecipeDraft wire shape (snake_case, nulls dropped). */
  recipe: Record<string, unknown>;
  model: string;
  usage: Usage;
}

export function resolveEffort(v: string | undefined): Effort {
  return (EFFORTS as readonly string[]).includes(v ?? "") ? (v as Effort) : DEFAULT_EFFORT;
}

export async function extractRecipe(input: ExtractionRequest, deps: ExtractDeps): Promise<ExtractResult> {
  const model = deps.model || DEFAULT_MODEL;
  let response;
  try {
    response = await deps.client.beta.messages.parse({
      model,
      max_tokens: MAX_TOKENS,
      // Thinking is always on for Opus 5.5: never send `thinking: disabled` or a budget.
      output_config: { effort: resolveEffort(deps.effort), format: betaZodOutputFormat(ModelOutputSchema) },
      // Server-side refusal fallback; "default" lets the API pick the substitute by refusal category.
      betas: ["server-side-fallback-2026-07-01"],
      fallbacks: "default",
      system: SYSTEM_PROMPT,
      messages: [{ role: "user", content: buildUserContent(input) }],
    });
  } catch (err) {
    throw mapError(err);
  }

  if (response.stop_reason === "refusal") {
    throw new ExtractionError("refused", "The model declined to process this video.");
  }
  if (response.stop_reason === "max_tokens") {
    throw new ExtractionError("upstream", "The model's answer was cut off. Try again.");
  }
  const out = response.parsed_output;
  if (!out) throw new ExtractionError("upstream", "The model returned no usable recipe.");
  if (!out.is_recipe || (out.ingredients.length === 0 && out.steps.length === 0)) {
    throw new ExtractionError("no_recipe", "No recipe was found in this video.");
  }
  return {
    recipe: toWireRecipe(out, new Set(input.frames.map((f) => f.id))),
    model: response.model || model,
    usage: response.usage ?? {},
  };
}

export function mapError(err: unknown): ExtractionError {
  if (err instanceof ExtractionError) return err;
  if (err instanceof Anthropic.RateLimitError) {
    return new ExtractionError("rate_limited", "The recipe service is busy. Try again shortly.");
  }
  if (err instanceof Anthropic.APIError) {
    return new ExtractionError("upstream", "The recipe service failed. Try again.");
  }
  return new ExtractionError("upstream", "The model returned an unreadable answer.");
}

function dropNulls<T extends Record<string, unknown>>(o: T): Record<string, unknown> {
  return Object.fromEntries(Object.entries(o).filter(([, v]) => v !== null && v !== undefined));
}

/** Strip is_recipe, sanitize ids/indices/confidence, drop nulls. */
export function toWireRecipe(out: ModelOutput, frameIds: Set<string>): Record<string, unknown> {
  const { is_recipe: _drop, ...rest } = out;
  const nIng = out.ingredients.length;
  const frame = (id: string | null) => (id && frameIds.has(id) ? id : null);
  return dropNulls({
    ...rest,
    ingredients: out.ingredients.map((i) =>
      dropNulls({ ...i, confidence: Math.min(1, Math.max(0, i.confidence)) }),
    ),
    steps: out.steps.map((s) =>
      dropNulls({
        ...s,
        frame_id: frame(s.frame_id),
        ingredient_indices: [...new Set(s.ingredient_indices)].filter((n) => n >= 0 && n < nIng),
      }),
    ),
    tags: out.tags.slice(0, 6),
    hero_frame_id: frame(out.hero_frame_id),
  });
}
