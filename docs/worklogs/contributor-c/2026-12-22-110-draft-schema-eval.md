### 2026-12-22 · P-F06.2: shared draft schema fixture and evaluation set (W2, #110, client side)

| Field | Value |
|---|---|
| Sprint | W2 (27 Dec 2026 – 2 Jan 2027), started early |
| Human contributor | Lior (C) |
| AI agent used | `porta-feature-engineer` (Claude Code, Orca desktop) · contract partner: `porta-supabase-engineer` · review: `porta-project-director` |
| GitHub Issue | #110 |
| Work completed | `test/fixtures/ai_draft_schema.json` (the draft JSON Schema, one shared fixture), `ai_draft_schema_cases.json` (valid and invalid cases that pin both validators), `ai_draft_eval.json` (the 20 G8 sentences, 10 Hebrew and 10 English, with expected drafts, accepted alternatives and hostile answers for the 4 injection sentences); a small JSON Schema validator and the G8 scorer in `test/helpers`; the Dart contract and evaluation tests; CONTRACTS §10 |
| Decisions | none (agreed with the Supabase Engineer: reject, not strip; a malformed request is HTTP 400 with `AI_UNAVAILABLE`) |
| Problems encountered | The Gemini `responseSchema` accepts less than JSON Schema (no `pattern`), so the function derives that subset from the fixture. Deno is not installed on this desktop, so the Deno side of the shared tests cannot run here yet (the Supabase Engineer raises it with the PD) |
| Tests performed | `dart format`, `flutter analyze`, full `flutter test` on the desktop (899 passed, 15 skipped); a mutation of the sanitiser opening limit makes 4 evaluation tests fail; see the PR for CI |
| Commits / PR | branch `feature/110-draft-schema-eval` (PR "Refs #110") |
