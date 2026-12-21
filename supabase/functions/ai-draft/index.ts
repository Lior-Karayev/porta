// Edge Function ai-draft (INF #113, D-75, CONTRACTS.md section 11): the trusted intermediary between the app and Gemini.
// All logic is in handler.ts; this file only wires the real environment. Secrets are read by name only
// (GEMINI_API_KEY is Lior's, set in the hosted project; never in the repository, a log or an answer).
import { handle } from "./handler.ts";

Deno.serve((req) =>
  handle(req, {
    env: (name) => Deno.env.get(name),
    fetch: (...args) => fetch(...args),
    nowMs: () => Date.now(),
    requestId: () => crypto.randomUUID(),
    log: (line) => console.log(line),
  })
);
