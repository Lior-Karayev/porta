// AC-13.38: a caller who is not signed in gets no draft. The gateway verifies the JWT (`verify_jwt = true`); these
// tests cover the layer behind it: the database refuses the authorization call and Gemini is never reached.
import assert from "node:assert/strict";
import { handle } from "./handler.ts";
import { ENV, GOOD_BODY, post, rig } from "./testkit.ts";

async function assertRefused(bearer: string, refusal: Response) {
  const r = rig({ authorize: () => refusal });
  const res = await handle(
    post(GOOD_BODY, { authorization: `Bearer ${bearer}` }),
    r.deps,
  );

  assert.equal(res.status, 502);
  assert.deepEqual(await res.json(), { error: { code: "AI_UNAVAILABLE" } });
  // The one call is the authorization, with the caller's own token: no gate read, no Gemini.
  assert.deepEqual(r.calls.map((c) => c.url), [
    `${ENV.SUPABASE_URL}/rest/v1/rpc/ai_draft_authorize`,
  ]);
  assert.equal(r.calls[0].headers.authorization, `Bearer ${bearer}`);
}

Deno.test("AC-13.38: the publishable key alone is refused and Gemini is never called", async () => {
  // PostgREST runs it as `anon`, which may not execute ai_draft_authorize().
  await assertRefused(
    ENV.SUPABASE_ANON_KEY,
    Response.json({
      code: "42501",
      message: "permission denied for function ai_draft_authorize",
    }, { status: 401 }),
  );
});

Deno.test("AC-13.38: an expired JWT is refused and Gemini is never called", async () => {
  await assertRefused(
    "expired-user-jwt",
    Response.json({ code: "PGRST303", message: "JWT expired" }, {
      status: 401,
    }),
  );
});
