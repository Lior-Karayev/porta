### Composite foreign key that limits a child row to one kind of parent

| Field | Value |
|---|---|
| File | `supabase/migrations/20261227090000_p_f02_permissions.sql`, `supabase/tests/database/35_permissions_schema_test.sql` |
| Class / method | table `public.recurrence_rules`, constraint `recurrence_rules_permission_fk` |
| Explanation | A foreign key can use two columns together. Here the child holds the parent's id and its type, and a CHECK fixes the type to one value, so the database accepts the child only when the parent has that type. |
| Why it is used here | Only a recurring permission has weekdays and hours. A CHECK cannot look into another table, and a trigger would be more code to test. |
| How it works in Porta | `permissions` has a unique constraint on (`id`, `type`). `recurrence_rules.permission_type` can only be `RECURRING`, and (`permission_id`, `permission_type`) references that pair. A rule for a one-time permission finds no matching pair and is refused with a foreign-key error. |
| Possible exam question | Why does `permissions` need a unique constraint on (`id`, `type`) although `id` is already unique? |
