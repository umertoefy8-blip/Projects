// Supabase Edge Function entrypoint (Deno). All logic lives in ../_shared.
import { handleRequest } from "../_shared/handler.ts";
import { createRealDeps } from "../_shared/deps.ts";

declare const Deno: {
  serve(handler: (req: Request) => Response | Promise<Response>): unknown;
  env: { get(name: string): string | undefined };
};

const deps = createRealDeps((name) => Deno.env.get(name));

Deno.serve((req) => handleRequest(req, deps));
