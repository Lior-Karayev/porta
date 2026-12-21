### 2026-12-21 · INF: E-08 summary shape agreed, per-IP limit stays off (W1, #108)

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026) |
| Human contributor | Lior Karayev (C) |
| AI agent used | porta-supabase-engineer (Claude Sonnet 5.5, Orca desktop) → implementing · reviewing: porta-project-director |
| GitHub Issue | #108 (parent #42); this PR closes it. The per-IP acceptance criterion is split into #146 |
| Work completed | CONTRACTS.md section 9.6 and row K15: the E-08 RATE_LIMITED summary shape agreed by Avishag (relayed by Lior): the two unique keys with the atomic upsert, `occurredAt` = window start, `attemptCount` stays the only system-only update path, no IP-related column on her read side. Sections 9 and 9.4: the per-IP limit (`ip_invalid_link`) stays off until the hosted probe of the trusted header (#146, owner Lior) |
| Decisions | none new; records the agreement on the E-08 summary shape |
| Problems encountered | none: the helpers (#141) were already on `develop`; the branch only needed `develop` merged after the work-log layout change (D-82) |
| Tests performed | Documentation only: no code, test or migration changed; CI at the PR head |
| Commits / PR | branch `docs/108-close-9-6` (PR "Closes #108") |
