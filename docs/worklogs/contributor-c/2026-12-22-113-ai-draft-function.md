### 2026-12-22 · Edge Function ai-draft (W1, #113)

| Field | Value |
|---|---|
| Sprint | W1 (weekly package, 20–26 Dec 2026) |
| Human contributor | Lior Karayev (C) |
| AI agent used | porta-supabase-engineer (Claude Sonnet 5.5, Orca desktop) → implementing · reviewing: porta-project-director |
| GitHub Issue | #113 (parent #57) |
| Work completed | CONTRACTS.md section 11 (K14 wire details, FE `AGREE d5a0ae6`); `supabase/functions/ai-draft/` (handler, request checks, prompt with delimiters, Gemini REST provider with a 6 s timeout and no retry, fake provider for tests and the local demo, PostgREST calls with the caller's JWT, the shared draft schema validator and its Gemini subset); `[functions.ai-draft] verify_jwt = true`; 43 Deno unit tests; a local end-to-end script `supabase/tests/functions/ai_draft_local_e2e.py` |
| Decisions | none new |
| Problems encountered | CI has no Deno job, so the tests are not in CI until #116 (a workflow change is reserved). The edge runtime image the CLI wanted was not cached and was pulled once during the local run. `deno fmt` also reformats the JSON copy of the schema; a test compares it to the fixture by content |
| Tests performed | `deno test` 43 passed with a pinned Deno 2.9.9 downloaded to a temporary folder; local end-to-end through `supabase functions serve` with the fake provider (see the PR); CI at the PR head (see the PR) |
| Commits / PR | PR into `develop` (link in the PR itself) |
