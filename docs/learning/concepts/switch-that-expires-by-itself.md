### A switch that expires by itself (store the end instant, not a flag)

| Field | Value |
|---|---|
| File | `supabase/migrations/20261224110000_ai_provider_pause.sql`, `supabase/tests/database/98_ai_provider_pause_test.sql` |
| Class / method | `public.ai_note_provider_exhausted()`, `porta_private.consume_ai_quota()` |
| Explanation | Instead of a boolean "off" that someone must remember to turn back on, the row holds the instant the switch ends. Every request compares it with the server clock, so it ends with no scheduled job. |
| Why it is used here | When Gemini's daily quota is used up, AI drafts must stop until the provider resets it, and start again without anyone acting. |
| How it works in Porta | The end is the first midnight in the provider's time zone after the failed request used its unit: `((used_at at time zone zone)::date + 1)::timestamp at time zone zone`. Using the named zone, not a fixed offset, keeps it right when the clocks change and a day has 23 or 25 hours. A report cannot extend a switch that is in force, and it is accepted only from a member whose own request just consumed a unit. |
| Possible exam question | Why is the end computed from the time the unit was consumed rather than from the time the report arrives? |
