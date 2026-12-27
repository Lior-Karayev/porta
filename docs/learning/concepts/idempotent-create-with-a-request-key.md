### Idempotent create with a request key (a lost answer must not create a second permission)

| Field | Value |
|---|---|
| File | `supabase/migrations/20261229090000_p_f02_one_time_permission_rpcs.sql`, `supabase/tests/concurrency/create_permission_concurrency.sh` |
| Class / method | `public.create_one_time_permission()` |
| Explanation | An operation is idempotent when doing it twice has the same effect as doing it once. The app chooses a random key before it sends the request and sends the same key when it tries again. The database allows each key once, so a repeat finds the first result instead of creating another one. |
| Why it is used here | On a phone the answer can get lost after the server already saved the permission. Without the key, pressing Save again would give the guest two permissions and two links (FR-16, AC-01.5). |
| How it works in Porta | The function first looks for a permission with the caller's key. If there is none, it inserts with `on conflict (resident_id, create_request_id) do nothing`. When two identical requests arrive together, the unique constraint makes the second one wait for the first; it then inserts nothing and reads the row of the first. A repeat with other values is refused, so an edit is never dropped silently. The invitation is created in the same transaction, so both rows exist or neither does. |
| Possible exam question | Why is "check whether the key exists, then insert" not enough without the unique constraint? |
