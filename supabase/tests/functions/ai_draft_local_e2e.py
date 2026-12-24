#!/usr/bin/env python3
"""Local end-to-end check of the Edge Function ai-draft (INF #113; CONTRACTS.md section 12) against a running local stack.

Needs: `supabase start` (API + Auth + Postgres, seed applied, migrations of #112) and
`supabase functions serve ai-draft --env-file <file with AI_DRAFT_PROVIDER=fake>` already running. Standard library
only, plus the `psql` binary for the kill-switch and quota switches. LOCAL STACK ONLY: it refuses any other host.

usage: ai_draft_local_e2e.py --api http://127.0.0.1:54321 --key <publishable key> [--db <postgres url>] [--serve-log <file>]
exit:  0 every check passed, 1 a check failed, 2 cannot run.
"""
import argparse
import json
import subprocess
import sys
import urllib.error
import urllib.request

PASSWORD = "Porta-Demo-2026!"  # the test-only password of the local seed (supabase/README.md)
failures = 0


def ok(name):
    print("ok   " + name)


def bad(name, detail=""):
    global failures
    failures += 1
    print("FAIL " + name + (" " + detail if detail else ""))


def check(name, cond, detail=""):
    ok(name) if cond else bad(name, detail)


def http(method, url, headers=None, body=None):
    data = None if body is None else (body if isinstance(body, bytes) else json.dumps(body).encode())
    req = urllib.request.Request(url, data=data, method=method, headers=headers or {})
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return r.status, dict(r.headers), r.read().decode("utf-8", "replace")
    except urllib.error.HTTPError as e:
        return e.code, dict(e.headers), e.read().decode("utf-8", "replace")


def parse(text):
    try:
        return json.loads(text)
    except ValueError:
        return None


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--api", required=True)
    p.add_argument("--key", required=True)
    p.add_argument("--db", default="postgresql://postgres:postgres@127.0.0.1:54322/postgres")
    p.add_argument("--serve-log", action="append", default=[], help="a file with the output of `supabase functions serve` (repeatable)")
    a = p.parse_args()
    if not (a.api.startswith("http://127.0.0.1") or a.api.startswith("http://localhost")) or "127.0.0.1" not in a.db and "localhost" not in a.db:
        print("refused: local stack only", file=sys.stderr)
        return 2

    def sql(statement):
        subprocess.run(["psql", a.db, "-Atq", "-v", "ON_ERROR_STOP=1", "-c", statement], check=True, capture_output=True)

    def token(email):
        s, _, b = http("POST", a.api + "/auth/v1/token?grant_type=password", {"apikey": a.key, "content-type": "application/json"},
                       {"email": email, "password": PASSWORD})
        if s != 200:
            print("cannot sign in " + email + ": " + str(s), file=sys.stderr)
            sys.exit(2)
        return json.loads(b)["access_token"]

    def call(jwt, body, extra=None):
        headers = {"content-type": "application/json", "apikey": a.key}
        if jwt:
            headers["authorization"] = "Bearer " + jwt
        headers.update(extra or {})
        return http("POST", a.api + "/functions/v1/ai-draft", headers, body)

    ref = {"referenceInstant": "2026-12-13T07:00:00Z", "timeZone": "Asia/Jerusalem"}
    sentence = "Grant Dana access tomorrow from 16:00 to 18:00"
    resident = token("resident@demo.porta.test")
    pending = token("pending@demo.porta.test")
    nobody = token("none@demo.porta.test")
    sql("update porta_private.ai_settings set ai_enabled = true, user_daily_limit = 20, global_daily_limit = 200, "
        "provider_paused_until = null; delete from porta_private.ai_usage_daily; delete from porta_private.ai_usage_global")

    s, h, b = call(resident, {"text": sentence, **ref})
    d = parse(b)
    check("approved resident: 200 and a draft from the fake provider", s == 200 and d and d["draft"].get("type") == "ONE_TIME", f"{s} {b[:120]}")
    cors = {k: v for k, v in h.items() if k.lower().startswith("access-control")}
    # The local Kong gateway adds its own CORS headers to every route, so this cannot be asserted here; the function sets none (Deno unit test).
    print("info CORS headers on the local answer (added by the local gateway, not the function): " + str(cors))
    s, _, b = call(resident, {"text": "!understood", **ref})
    check("not understood is a 200 { draft: { understood: false } }", s == 200 and parse(b) == {"draft": {"understood": False}}, f"{s} {b[:120]}")
    s, _, b = call(resident, {"text": "!invalid", **ref})
    check("a provider answer the schema rejects is 502 AI_UNAVAILABLE", s == 502 and parse(b) == {"error": {"code": "AI_UNAVAILABLE"}}, f"{s} {b[:120]}")
    s, _, b = call(resident, {"text": "!exhausted", **ref})
    check("a used-up daily quota is still 502 AI_UNAVAILABLE", s == 502 and parse(b) == {"error": {"code": "AI_UNAVAILABLE"}}, f"{s} {b[:120]}")
    s, _, b = call(resident, {"text": sentence, **ref})
    check("after it: 503 AI_DISABLED until the provider's reset", s == 503 and parse(b) == {"error": {"code": "AI_DISABLED"}}, f"{s} {b[:120]}")
    sql("update porta_private.ai_settings set provider_paused_until = null, updated_at = porta_private.porta_now()")
    s, _, b = call(None, {"text": sentence, **ref})
    check("no Authorization header: never a draft (401 from a gateway that checks the JWT, else 403 permission-not-allowed from the function)", s in (401, 403) and not (parse(b) or {}).get("draft"), f"{s} {b[:120]}")
    s, _, b = call(pending, {"text": sentence, **ref})
    check("a PENDING member: 403 permission-not-allowed", s == 403 and parse(b) == {"error": {"code": "permission-not-allowed"}}, f"{s} {b[:120]}")
    s, _, b = call(nobody, {"text": sentence, **ref})
    check("a user with no membership: 403 permission-not-allowed", s == 403 and parse(b) == {"error": {"code": "permission-not-allowed"}}, f"{s} {b[:120]}")
    for name, body in [("empty text", {"text": "  ", **ref}), ("over 300", {"text": "a" * 301, **ref}), ("extra key", {"text": sentence, "x": 1, **ref}),
                       ("offset instant", {"text": sentence, "referenceInstant": "2026-12-13T09:00:00+02:00", "timeZone": "Asia/Jerusalem"})]:
        s, _, b = call(resident, body)
        check("malformed request (" + name + "): 400 AI_UNAVAILABLE", s == 400 and parse(b) == {"error": {"code": "AI_UNAVAILABLE"}}, f"{s} {b[:120]}")
    s, _, b = http("GET", a.api + "/functions/v1/ai-draft", {"apikey": a.key, "authorization": "Bearer " + resident})
    check("GET is 405", s == 405, str(s))

    sql("update porta_private.ai_settings set ai_enabled = false")
    s, _, b = call(resident, {"text": sentence, **ref})
    check("kill switch off: 503 AI_DISABLED", s == 503 and parse(b) == {"error": {"code": "AI_DISABLED"}}, f"{s} {b[:120]}")
    sql("update porta_private.ai_settings set ai_enabled = true; delete from porta_private.ai_usage_daily; delete from porta_private.ai_usage_global")

    results = [call(resident, {"text": sentence, **ref})[0] for _ in range(21)]
    check("20 calls pass and the 21st is 429", results[:20] == [200] * 20 and results[20] == 429, str(results))
    s, _, b = call(resident, {"text": sentence, **ref})
    check("the refusal is AI_QUOTA_USER", s == 429 and parse(b) == {"error": {"code": "AI_QUOTA_USER"}}, f"{s} {b[:120]}")
    sql("update porta_private.ai_settings set global_daily_limit = 1; delete from porta_private.ai_usage_daily; delete from porta_private.ai_usage_global")
    admin = token("admin@demo.porta.test")
    fs, _, fb = call(admin, {"text": sentence, **ref})
    first = fs
    s, _, b = call(resident, {"text": sentence, **ref})
    check("global cap: the call over it is 429 AI_QUOTA_GLOBAL", first == 200 and s == 429 and parse(b) == {"error": {"code": "AI_QUOTA_GLOBAL"}}, f"{fs} {fb[:160]} | {s} {b[:120]}")
    sql("update porta_private.ai_settings set ai_enabled = true, user_daily_limit = 20, global_daily_limit = 200; "
        "delete from porta_private.ai_usage_daily; delete from porta_private.ai_usage_global")

    if a.serve_log:
        log = chr(10).join(open(path, encoding="utf-8", errors="replace").read() for path in a.serve_log)
        lines = [l for l in log.splitlines() if '"ai_draft"' in l]
        check("the function logged one line per call that reached it", len(lines) >= 20, str(len(lines)))
        check("no log line holds the resident's text, a token or the answer", sentence not in log and resident not in log and "Guest" not in "".join(lines))
    print()
    print("All end-to-end checks passed." if failures == 0 else f"{failures} end-to-end check(s) failed.")
    return 0 if failures == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
