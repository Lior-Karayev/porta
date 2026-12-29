// Edge Function invitation-status (P-F04.2 #59, CONTRACTS.md section 19): what a guest sees behind a link.
// All logic is in handler.ts; this file only wires the real environment.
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
