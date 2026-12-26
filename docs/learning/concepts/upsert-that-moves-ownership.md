### One row per phone: an upsert that moves the owner

| Field | Value |
|---|---|
| File | `supabase/migrations/20270125100000_p_f05_push_devices.sql` |
| Class / method | `public.register_device(text, text)` |
| Explanation | `insert … on conflict (push_token) do update` writes a new row, or changes the existing one, in one atomic statement. A separate "look, then insert" leaves a gap in which another request can insert the same key. |
| Why it is used here | A phone must belong to exactly one account. When another resident signs in on it, the old account must stop getting its pushes. A failed insert would also write the phone ID into the database log. |
| How it works in Porta | The unique column is `push_token`. On a conflict the row gets the new `user_id`. Before that, the function locks the caller's profile row, so two registrations of one resident cannot pass the limit of 10 phones together. |
| Possible exam question | Why does the function need both the unique constraint and the lock on the profile row? |
