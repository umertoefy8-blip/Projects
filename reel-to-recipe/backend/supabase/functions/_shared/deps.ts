import Anthropic from "@anthropic-ai/sdk";
import { extractRecipe } from "./claude.ts";
import type { ParseClient } from "./claude.ts";
import type { HandlerDeps } from "./handler.ts";

export function createRealDeps(getEnv: (name: string) => string | undefined): HandlerDeps {
  let client: Anthropic | undefined;
  return {
    getEnv,
    log: (event) => console.log(JSON.stringify(event)),
    extract: (input) => {
      // Reads ANTHROPIC_API_KEY lazily so a missing key fails per request, not at boot.
      client ??= new Anthropic({ apiKey: getEnv("ANTHROPIC_API_KEY"), maxRetries: 1, timeout: 100_000 });
      return extractRecipe(input, {
        client: client as unknown as ParseClient,
        model: getEnv("STILLS_MODEL"),
        effort: getEnv("STILLS_EFFORT"),
      });
    },
  };
}
