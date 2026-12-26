### Append-only table with a guard trigger

- **Concept:** A log is only worth trusting when nobody can rewrite it. Privileges stop the clients, but not the server's own code, which runs as the owner of the table. A trigger runs for the owner too.
- **File path:** `supabase/migrations/20270104090000_p_f05_access_events.sql`
- **Class / method:** `porta_private.access_events_guard()`, triggers `access_events_guard_rows` and `access_events_guard_table`
- **Explanation:** For an update, the function builds the one row that the change is allowed to produce (the old row with the count + 1, or with the name `deleted`) and compares the whole new row with it. Any other difference is refused, also in a column that is added later. A row trigger does not fire for `TRUNCATE`, so a second, statement-level trigger covers it.
- **Why it is used:** A list of forbidden columns would silently allow a new one. Comparing with the only allowed result is refused by default (AC-06.21, AC-06.61).
- **How it works in Porta:** Every gate request is saved once in `access_events`. A resident's history can therefore not be changed by a mistake in another function.
- **Possible exam question:** Why is `revoke update` not enough to make this table append-only, and why does the guard compare the whole row instead of checking single columns?
