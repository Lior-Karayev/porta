### A tripwire that reads the database catalog instead of a hand-written list

| Field | Value |
|---|---|
| File | `supabase/tests/database/97_role_matrix_contract_test.sql` |
| Class / method | the temporary views `app_functions` (reads `pg_proc`) and `unlisted` (uses `has_function_privilege`) |
| Explanation | PostgreSQL describes its own functions in system tables, the catalog. A test can ask the catalog which functions a role can execute and compare the answer with the list of functions that somebody described and tested. |
| Why it is used here | A list of known functions cannot notice a function that nobody added to it. Starting from the catalog, a new function, or a new overload of an old name, fails the test until it has a row with its allowed caller states. |
| How it works in Porta | `app_functions` lists the functions of `public`, `porta_private` and `porta_setup` that do not belong to an extension. `unlisted` keeps those that `anon`, `authenticated` or `service_role` can execute and that have no row in the `matrix` table. The test expects it to be empty, then creates an unlisted function inside its transaction to show that the check really finds one. |
| Possible exam question | Why is a test that only checks the functions it names not enough to protect a database API? |
