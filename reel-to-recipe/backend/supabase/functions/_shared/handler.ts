import { ExtractionError } from "./claude.ts";
import type { ExtractResult } from "./claude.ts";
import { LIMITS, RequestSchema } from "./schema.ts";
import type { ErrorCode, ExtractionRequest } from "./schema.ts";

export interface HandlerDeps {
  extract(input: ExtractionRequest): Promise<ExtractResult>;
  getEnv(name: string): string | undefined;
  /** Never receives request content: only sizes, model, latency and token usage. */
  log(event: Record<string, unknown>): void;
}

const STATUS: Record<ErrorCode, number> = {
  bad_request: 400,
  unauthorized: 401,
  no_recipe: 422,
  refused: 422,
  rate_limited: 429,
  upstream: 502,
};

const CORS = {
  "access-control-allow-origin": "*",
  "access-control-allow-methods": "POST, OPTIONS",
  "access-control-allow-headers": "authorization, content-type, apikey, x-client-info",
};

function json(status: number, body: unknown, extra: Record<string, string> = {}): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json", "cache-control": "no-store", ...CORS, ...extra },
  });
}

function fail(code: ErrorCode | "method_not_allowed" | "too_large", message: string): Response {
  if (code === "method_not_allowed") return json(405, { error: { code: "bad_request", message } }, { allow: "POST, OPTIONS" });
  if (code === "too_large") return json(413, { error: { code: "bad_request", message } });
  return json(STATUS[code], { error: { code, message } });
}

/** Constant-time-ish string compare. */
function safeEqual(a: string, b: string): boolean {
  let diff = a.length ^ b.length;
  for (let i = 0; i < Math.max(a.length, b.length); i++) diff |= (a.charCodeAt(i) || 0) ^ (b.charCodeAt(i) || 0);
  return diff === 0;
}

async function readCapped(req: Request, limit: number): Promise<Uint8Array | null> {
  const declared = Number(req.headers.get("content-length"));
  if (Number.isFinite(declared) && declared > limit) return null;
  if (!req.body) return new Uint8Array();
  const reader = req.body.getReader();
  const chunks: Uint8Array[] = [];
  let total = 0;
  for (;;) {
    const { done, value } = await reader.read();
    if (done) break;
    total += value.byteLength;
    if (total > limit) {
      await reader.cancel().catch(() => {});
      return null;
    }
    chunks.push(value);
  }
  const out = new Uint8Array(total);
  let off = 0;
  for (const c of chunks) {
    out.set(c, off);
    off += c.byteLength;
  }
  return out;
}

export async function handleRequest(req: Request, deps: HandlerDeps): Promise<Response> {
  const started = Date.now();
  if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: CORS });
  if (req.method !== "POST") return fail("method_not_allowed", "Use POST.");

  const token = deps.getEnv("STILLS_CLIENT_TOKEN");
  if (token) {
    const m = /^Bearer (.+)$/.exec(req.headers.get("authorization") ?? "");
    if (!m || !safeEqual(m[1]!, token)) return fail("unauthorized", "Missing or invalid token.");
  }

  const bytes = await readCapped(req, LIMITS.maxBodyBytes);
  if (!bytes) return fail("too_large", "Request body is too large.");

  let parsed: unknown;
  try {
    parsed = JSON.parse(new TextDecoder().decode(bytes));
  } catch {
    return fail("bad_request", "Body must be valid JSON.");
  }
  const check = RequestSchema.safeParse(parsed);
  if (!check.success) {
    const issue = check.error.issues[0];
    const where = issue?.path.join(".") || "body";
    return fail("bad_request", `Invalid request at ${where}: ${issue?.message ?? "invalid"}`);
  }
  const input = check.data;

  try {
    const result = await deps.extract(input);
    deps.log({
      status: 200,
      body_bytes: bytes.byteLength,
      frames: input.frames.length,
      model: result.model,
      latency_ms: Date.now() - started,
      input_tokens: result.usage.input_tokens,
      output_tokens: result.usage.output_tokens,
    });
    return json(200, { recipe: result.recipe, model: result.model });
  } catch (err) {
    const e =
      err instanceof ExtractionError ? err : new ExtractionError("upstream", "The recipe service failed. Try again.");
    deps.log({
      status: STATUS[e.code],
      error: e.code,
      body_bytes: bytes.byteLength,
      frames: input.frames.length,
      latency_ms: Date.now() - started,
    });
    return fail(e.code, e.message);
  }
}
