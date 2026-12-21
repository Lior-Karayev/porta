### Row locks for an atomic daily quota (select for update, both counters or none)

| Field | Value |
|---|---|
| File | `supabase/migrations/20261221063000_ai_draft_quota.sql`, `supabase/tests/concurrency/ai_quota_concurrency.sh` |
| Class / method | `porta_private.consume_ai_quota()` |
| Explanation | `select ... for update` locks a row until the transaction ends, so a second caller waits and then reads the committed value. Checking a counter and increasing it in the same locked step makes "at most 20" true even when many calls arrive together. |
| Why it is used here | NFR-21 limits AI drafts to 20 per user and 200 per day. Without the lock, 40 simultaneous calls could all read "19" and all pass. |
| How it works in Porta | The global counter row is locked first, then the user's row, always in that order, so two callers cannot wait for each other. If a cap is reached the function returns a code and changes nothing; otherwise both counters go up in the same transaction. The day is the Asia/Jerusalem calendar day. |
| Possible exam question | Why must every caller lock the two rows in the same order, and why can a single-session pgTAP test not prove the cap holds under concurrency? |
