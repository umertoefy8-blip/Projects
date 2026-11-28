import { test } from "node:test";
import assert from "node:assert/strict";
import { handleRequest } from "../supabase/functions/_shared/handler.ts";
import { ExtractionError } from "../supabase/functions/_shared/claude.ts";
import { deps, post, validBody, TINY_JPEG } from "./helpers.ts";

async function err(res: Response) {
  return ((await res.json()) as any).error;
}

test("valid request returns {recipe, model}", async () => {
  const res = await handleRequest(post(validBody()), deps());
  assert.equal(res.status, 200);
  const body: any = await res.json();
  assert.equal(body.model, "claude-opus-5-5");
  assert.ok(body.recipe);
});

test("accepts null optionals as the Swift client may send", async () => {
  const body = validBody({ duration: null, locale_identifier: null, source: { platform: "other", url: null, caption: null } });
  assert.equal((await handleRequest(post(body), deps())).status, 200);
});

test("method handling: GET 405, OPTIONS 204", async () => {
  const get = await handleRequest(new Request("https://x.test/", { method: "GET" }), deps());
  assert.equal(get.status, 405);
  const opt = await handleRequest(new Request("https://x.test/", { method: "OPTIONS" }), deps());
  assert.equal(opt.status, 204);
  assert.ok(opt.headers.get("access-control-allow-methods"));
});

test("validation: bad version, missing fields, bad platform, bad JSON", async () => {
  for (const body of [
    validBody({ version: 2 }),
    validBody({ source: undefined }),
    validBody({ transcript: undefined }),
    validBody({ source: { platform: "myspace" } }),
    validBody({ frames: [{ id: "a", time: 1 }] }),
    "not json",
  ]) {
    const res = await handleRequest(post(body), deps());
    assert.equal(res.status, 400);
    assert.equal((await err(res)).code, "bad_request");
  }
});

test("validation: limits", async () => {
  const frame = (i: number) => ({ id: `f${i}`, time: i, jpeg_base64: TINY_JPEG });
  const tooMany = validBody({ frames: Array.from({ length: 33 }, (_, i) => frame(i)) });
  assert.equal((await handleRequest(post(tooMany), deps())).status, 400);
  const ok32 = validBody({ frames: Array.from({ length: 32 }, (_, i) => frame(i)) });
  assert.equal((await handleRequest(post(ok32), deps())).status, 200);
  const bigFrame = validBody({ frames: [{ id: "a", time: 1, jpeg_base64: "A".repeat(600_001) }] });
  assert.equal((await handleRequest(post(bigFrame), deps())).status, 400);
  const overlays = validBody({ overlays: Array.from({ length: 401 }, () => ({ start: 0, end: 1, text: "x", coverage: 0.1 })) });
  assert.equal((await handleRequest(post(overlays), deps())).status, 400);
  const dup = validBody({ frames: [frame(1), frame(1)] });
  assert.equal((await handleRequest(post(dup), deps())).status, 400);
});

test("body over 12 MB gives 413", async () => {
  const res = await handleRequest(post("x".repeat(12 * 1024 * 1024 + 1)), deps());
  assert.equal(res.status, 413);
});

test("auth off: no header needed", async () => {
  assert.equal((await handleRequest(post(validBody()), deps())).status, 200);
});

test("auth on: requires exact bearer token", async () => {
  const env = { STILLS_CLIENT_TOKEN: "s3cret" };
  const none = await handleRequest(post(validBody()), deps({}, env));
  assert.equal(none.status, 401);
  assert.equal((await err(none)).code, "unauthorized");
  const wrong = await handleRequest(post(validBody(), { authorization: "Bearer nope" }), deps({}, env));
  assert.equal(wrong.status, 401);
  const good = await handleRequest(post(validBody(), { authorization: "Bearer s3cret" }), deps({}, env));
  assert.equal(good.status, 200);
});

test("extractor errors map to status codes", async () => {
  const cases: [any, number][] = [
    ["no_recipe", 422],
    ["refused", 422],
    ["rate_limited", 429],
    ["upstream", 502],
  ];
  for (const [code, status] of cases) {
    const d = deps({ extract: async () => { throw new ExtractionError(code, "m"); } });
    const res = await handleRequest(post(validBody()), d);
    assert.equal(res.status, status);
    assert.equal((await err(res)).code, code);
  }
  const boom = deps({ extract: async () => { throw new Error("secret caption text"); } });
  const res = await handleRequest(post(validBody()), boom);
  assert.equal(res.status, 502);
  assert.ok(!JSON.stringify(await res.json()).includes("secret"));
});

test("logs carry sizes and usage but never request content", async () => {
  const d = deps();
  await handleRequest(post(validBody()), d);
  const log = JSON.stringify(d.logs);
  assert.ok(d.logs[0]!.body_bytes);
  assert.equal(d.logs[0]!.input_tokens, 10);
  assert.ok(!log.includes("Garlic"));
  assert.ok(!log.includes(TINY_JPEG));
});
