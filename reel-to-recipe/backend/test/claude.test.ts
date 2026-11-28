import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import Anthropic from "@anthropic-ai/sdk";
import { extractRecipe, ExtractionError, mapError } from "../supabase/functions/_shared/claude.ts";
import type { ParseClient } from "../supabase/functions/_shared/claude.ts";
import { buildUserContent, formatTranscript } from "../supabase/functions/_shared/prompt.ts";
import { RequestSchema } from "../supabase/functions/_shared/schema.ts";
import { fakeClient, modelOutput, validBody, TINY_JPEG } from "./helpers.ts";

const input = RequestSchema.parse(validBody());
const msg = (over: object = {}) => ({ stop_reason: "end_turn", parsed_output: modelOutput(), model: "claude-opus-5-5", usage: { input_tokens: 100, output_tokens: 50 }, ...over });

test("prompt: frames labelled, ordered by time, each followed by its image", () => {
  const blocks = buildUserContent(input);
  assert.equal(blocks[0]!.type, "text");
  assert.deepEqual(
    blocks.slice(1).map((b) => (b.type === "text" ? b.text : "IMG")),
    ["Frame f00040 at 0:04", "IMG", "Frame f00650 at 1:05", "IMG"],
  );
  const img: any = blocks[2];
  assert.equal(img.source.media_type, "image/jpeg");
  assert.equal(img.source.data, TINY_JPEG);
});

test("prompt: caption, [m:ss] transcript and on-screen text in the first block", () => {
  const text = (buildUserContent(input)[0] as any).text as string;
  assert.match(text, /Caption:\nGarlic noodles #easy/);
  assert.match(text, /\[0:03\] Boil the noodles for four minutes/);
  assert.match(text, /\[1:05\] Toss it all together/);
  assert.match(text, /\[0:00-0:05\] Garlic Noodles/);
});

test("prompt: transcript truncated to 40000 chars", () => {
  const long = Array.from({ length: 3000 }, (_, i) => ({ start: i, end: i + 1, text: "word ".repeat(10) }));
  const out = formatTranscript(long);
  assert.ok(out.length <= 40_000 + 30);
  assert.match(out, /\[transcript truncated\]$/);
});

test("request params: model, effort, max_tokens, structured output, fallbacks, no thinking", async () => {
  const calls: any[] = [];
  await extractRecipe(input, { client: fakeClient(msg(), calls) });
  const p = calls[0];
  assert.equal(p.model, "claude-opus-5-5");
  assert.equal(p.max_tokens, 16000);
  assert.equal(p.output_config.effort, "medium");
  assert.equal(p.output_config.format.type, "json_schema");
  assert.deepEqual(p.betas, ["server-side-fallback-2026-07-01"]);
  assert.equal(p.fallbacks, "default");
  assert.ok(!("thinking" in p));
  assert.ok(!("temperature" in p));
  assert.equal(p.messages.at(-1).role, "user");

  const calls2: any[] = [];
  await extractRecipe(input, { client: fakeClient(msg(), calls2), model: "claude-sonnet-5-5", effort: "low" });
  assert.equal(calls2[0].model, "claude-sonnet-5-5");
  assert.equal(calls2[0].output_config.effort, "low");
  const calls3: any[] = [];
  await extractRecipe(input, { client: fakeClient(msg(), calls3), effort: "bogus" });
  assert.equal(calls3[0].output_config.effort, "medium");
});

test("success matches golden Swift snake_case contract", async () => {
  const r = await extractRecipe(input, { client: fakeClient(msg()) });
  const golden = JSON.parse(readFileSync(new URL("./fixtures/golden-response.json", import.meta.url), "utf8"));
  assert.deepEqual({ recipe: r.recipe, model: r.model }, golden);
  assert.ok(!("is_recipe" in r.recipe));
  const allowedRecipe = ["title", "summary", "servings", "prep_minutes", "cook_minutes", "total_minutes", "ingredients", "steps", "tags", "notes", "hero_frame_id", "language"];
  for (const k of Object.keys(r.recipe)) assert.ok(allowedRecipe.includes(k), k);
  const allowedIng = ["quantity", "quantity_text", "unit", "name", "note", "group", "source", "confidence", "evidence_time"];
  for (const i of r.recipe.ingredients as any[]) for (const k of Object.keys(i)) assert.ok(allowedIng.includes(k), k);
  const allowedStep = ["text", "start_time", "end_time", "timer_seconds", "ingredient_indices", "frame_id"];
  for (const s of r.recipe.steps as any[]) for (const k of Object.keys(s)) assert.ok(allowedStep.includes(k), k);
});

test("error mapping: refusal, max_tokens, empty parse, no_recipe", async () => {
  const code = async (m: object) => {
    try {
      await extractRecipe(input, { client: fakeClient(m) });
    } catch (e) {
      assert.ok(e instanceof ExtractionError);
      return e.code;
    }
    return "ok";
  };
  assert.equal(await code(msg({ stop_reason: "refusal", parsed_output: null })), "refused");
  assert.equal(await code(msg({ stop_reason: "max_tokens", parsed_output: null })), "upstream");
  assert.equal(await code(msg({ parsed_output: null })), "upstream");
  assert.equal(await code(msg({ parsed_output: modelOutput({ is_recipe: false }) })), "no_recipe");
  assert.equal(await code(msg({ parsed_output: modelOutput({ ingredients: [], steps: [] }) })), "no_recipe");
});

// Real SDK classes, fake fetch: nothing touches the network.
function sdkClient(status: number, body: object): ParseClient {
  const fetch = async () => new Response(JSON.stringify(body), { status, headers: { "content-type": "application/json" } });
  return new Anthropic({ apiKey: "test", maxRetries: 0, fetch: fetch as any }) as unknown as ParseClient;
}

test("SDK errors: 429 -> rate_limited, 500/401 -> upstream", async () => {
  const e = { type: "error", error: { type: "rate_limit_error", message: "slow down" } };
  await assert.rejects(extractRecipe(input, { client: sdkClient(429, e) }), (x: any) => x.code === "rate_limited");
  await assert.rejects(extractRecipe(input, { client: sdkClient(500, e) }), (x: any) => x.code === "upstream");
  await assert.rejects(extractRecipe(input, { client: sdkClient(401, e) }), (x: any) => x.code === "upstream");
  assert.equal(mapError(new Anthropic.RateLimitError(429, undefined, "x", new Headers())).code, "rate_limited");
});

test("SDK end-to-end with fake fetch: parses structured output and sends expected body", async () => {
  let sent: any;
  let betaHeader: string | null = null;
  const fetch = async (_url: any, init: any) => {
    sent = JSON.parse(init.body);
    betaHeader = new Headers(init.headers).get("anthropic-beta");
    return new Response(
      JSON.stringify({
        id: "msg_1", type: "message", role: "assistant", model: "claude-opus-5-5", stop_reason: "end_turn", stop_sequence: null,
        content: [{ type: "text", text: JSON.stringify(modelOutput()) }],
        usage: { input_tokens: 9, output_tokens: 3 },
      }),
      { status: 200, headers: { "content-type": "application/json" } },
    );
  };
  const client = new Anthropic({ apiKey: "t", maxRetries: 0, fetch: fetch as any }) as unknown as ParseClient;
  const r = await extractRecipe(input, { client });
  assert.equal((r.recipe as any).title, "Garlic noodles");
  assert.equal(r.usage.input_tokens, 9);
  assert.equal(sent.fallbacks, "default");
  assert.equal(sent.output_config.effort, "medium");
  assert.equal(sent.output_config.format.type, "json_schema");
  assert.equal(sent.thinking, undefined);
  assert.match(betaHeader ?? "", /server-side-fallback-2026-07-01/);

  const refusal = sdkClientRaw({ stop_reason: "refusal", content: [], stop_details: { type: "refusal", category: null, explanation: null } });
  await assert.rejects(extractRecipe(input, { client: refusal }), (x: any) => x.code === "refused");
});

function sdkClientRaw(over: object): ParseClient {
  const fetch = async () =>
    new Response(
      JSON.stringify({ id: "m", type: "message", role: "assistant", model: "claude-opus-5-5", stop_sequence: null, usage: { input_tokens: 1, output_tokens: 0 }, ...over }),
      { status: 200, headers: { "content-type": "application/json" } },
    );
  return new Anthropic({ apiKey: "t", maxRetries: 0, fetch: fetch as any }) as unknown as ParseClient;
}
