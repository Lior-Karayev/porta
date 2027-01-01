### Read the clock after the row lock

| Field | Value |
|---|---|
| File | `supabase/migrations/20270112090000_p_f02_permission_lifecycle.sql`, `supabase/tests/concurrency/permission_lifecycle_concurrency.sh` |
| Class / method | `porta_private.change_lifecycle()` |
| Explanation | `select ... for no key update` can wait for another transaction. A time that was read before the wait is old when the function goes on. Read after the lock, the time and the row belong to the same moment. |
| Why it is used here | Whether a permission may be suspended depends on the time: after its end it is `EXPIRED`, and a suspend is refused (FD-02.10). |
| How it works in Porta | The function locks the caller's permission row, reads `porta_now()` once, decides, writes only a real change, and returns the view for the same instant. A suspend that waited for a cancel sees `CANCELLED`; one that waited past the end sees `EXPIRED`. Both are refused. |
| Possible exam question | Two sessions suspend and cancel the same permission at the same moment. Why is the final state always `CANCELLED`, whichever comes first? |
