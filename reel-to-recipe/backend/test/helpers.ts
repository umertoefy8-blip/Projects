import type { HandlerDeps } from "../supabase/functions/_shared/handler.ts";
import type { ExtractResult, ParseClient } from "../supabase/functions/_shared/claude.ts";
import type { ModelOutput } from "../supabase/functions/_shared/schema.ts";

export const TINY_JPEG = "/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAMCAgMCAgMDAwMEAwMEBQgFBQQEBQoHBwYIDAoMDAsKCwsNDhIQDQ4RDgsLEBYQERMUFRUVDA8XGBYUGBIUFRT/";

export function validBody(over: Record<string, unknown> = {}) {
  return {
    version: 1,
    source: { platform: "tiktok", caption: "Garlic noodles #easy", author_name: "chef" },
    duration: 75,
    transcript: [
      { start: 3.2, end: 6, text: "Boil the noodles for four minutes" },
      { start: 65, end: 70, text: "Toss it all together" },
    ],
    overlays: [{ start: 0, end: 5, text: "Garlic Noodles", coverage: 0.12 }],
    frames: [
      { id: "f00650", time: 65, jpeg_base64: TINY_JPEG },
      { id: "f00040", time: 4, jpeg_base64: TINY_JPEG },
    ],
    locale_identifier: "en-US",
    ...over,
  };
}

export function post(body: unknown, headers: Record<string, string> = {}): Request {
  return new Request("https://x.test/extract-recipe", {
    method: "POST",
    headers: { "content-type": "application/json", ...headers },
    body: typeof body === "string" ? body : JSON.stringify(body),
  });
}

export function modelOutput(over: Partial<ModelOutput> = {}): ModelOutput {
  return {
    is_recipe: true,
    title: "Garlic noodles",
    summary: null,
    servings: 2,
    prep_minutes: null,
    cook_minutes: 10,
    total_minutes: null,
    ingredients: [
      {
        quantity: 200, quantity_text: null, unit: "g", name: "wheat noodles", note: null, group: null,
        source: "speech", confidence: 0.9, evidence_time: 3.2,
      },
      {
        quantity: null, quantity_text: "a big spoonful", unit: null, name: "chili crisp", note: null, group: "Sauce",
        source: "seen", confidence: 0.4, evidence_time: 40,
      },
    ],
    steps: [
      { text: "Boil the noodles.", start_time: 3.2, end_time: 6, timer_seconds: 240, ingredient_indices: [0, 7], frame_id: "f00040" },
      { text: "Toss with the sauce.", start_time: 65, end_time: 70, timer_seconds: null, ingredient_indices: [0, 1], frame_id: "nope" },
    ],
    tags: ["noodles"],
    notes: [],
    hero_frame_id: "f00650",
    language: "en",
    ...over,
  };
}

export function fakeClient(response: object | (() => Promise<object>), calls: any[] = []): ParseClient {
  return {
    beta: {
      messages: {
        parse: async (params: any) => {
          calls.push(params);
          return typeof response === "function" ? await response() : (response as any);
        },
      },
    },
  };
}

export function okResult(): ExtractResult {
  return { recipe: { title: "x", ingredients: [], steps: [], tags: [], notes: [] }, model: "claude-opus-5-5", usage: { input_tokens: 10, output_tokens: 5 } };
}

export function deps(over: Partial<HandlerDeps> = {}, env: Record<string, string> = {}): HandlerDeps & { logs: Record<string, unknown>[] } {
  const logs: Record<string, unknown>[] = [];
  return {
    extract: async () => okResult(),
    getEnv: (n) => env[n],
    log: (e) => logs.push(e),
    ...over,
    logs,
  };
}
