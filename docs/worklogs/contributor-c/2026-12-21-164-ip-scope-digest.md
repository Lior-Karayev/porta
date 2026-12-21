### 2026-12-21 · INF: per-IP rate-limit scope bound to the digest constructor (W1, #164)

| Field | Value |
|---|---|
| Sprint | W1 (20–26 Dec 2026) |
| Human contributor | Lior Karayev (C) |
| AI agent used | porta-supabase-engineer (Claude Sonnet 5.5, Orca desktop) → implementing · reviewing: porta-project-director |
| GitHub Issue | #164 (findings RQA-A-02 and RQA-A-05 of the pre-release security review; follows #108) |
| Work completed | Forward migration `20261221090000_rate_limit_ip_scope_digest.sql`: every scope named `ip_*` accepts only 64 lower-case hex characters (the output of `rate_limit_ip_subject`), in `rate_limit_validate` (so in every helper) and in a CHECK on `rate_limit_buckets`; `rate_limit_check` purges up to 25 expired buckets on the deny path; the wrong comment of the #108 migration is corrected by a column comment and the retention is documented in the table comment. pgTAP `92_rate_limiting_test.sql` (+21 cases): raw IPv4, raw IPv6, IPv6 prefixes, upper case, 63 and 65 characters and the table CHECK are refused for the IP scope; a constructor digest still works; the deny-path purge removes 25 rows and the denial counts nothing. CONTRACTS.md §9.2 and the purge row of §9.3 |
| Decisions | none. The rule is by scope prefix (`ip_`), so a future IP scope is covered without a new migration |
| Problems encountered | A digest of 64 hex characters cannot be proved to come from the constructor (the secret is outside SQL), so "constructor only" is enforced as "exactly the constructor's output format"; nothing in SQL can tell a keyed digest from any other 64-hex string |
| Tests performed | `supabase db reset` + `supabase test db` locally (9 files, 372 tests, PASS); `destructive-scan.py` on the migration (exit 0); CI at the PR head (see the PR) |
| Commits / PR | branch `feature/164-ip-scope-digest` (PR "Closes #164") |
