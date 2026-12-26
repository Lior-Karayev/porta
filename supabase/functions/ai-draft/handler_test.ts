// deno-lint-ignore-file no-explicit-any
import assert from "node:assert/strict";
import { handle } from "./handler.ts";
import {
  ENV,
  gemini429,
  geminiOk,
  GOOD_BODY,
  post,
  readFixture,
  rig,
  rpcRefusal,
} from "./testkit.ts";
import { ProviderError } from "./types.ts";

const GOOD_DRAFT = {
  type: "ONE_TIME",
  guestName: "Dana",
  validFrom: "2026-12-14T16:00",
  validUntil: "2026-12-14T18:00",
};

async function body(res: Response): Promise<any> {
  return await res.json();
}

Deno.test("success: 200 { draft }, one authorize call and one gate call with the caller's JWT and the publishable key", async () => {
  const r = rig({ gemini: () => geminiOk(JSON.stringify(GOOD_DRAFT)) });
  const res = await handle(post(GOOD_BODY), r.deps);
  assert.equal(res.status, 200);
  assert.deepEqual(await body(res), { draft: GOOD_DRAFT });
  assert.equal(res.headers.get("cache-control"), "no-store");
  const urls = r.calls.map((c) => c.url);
  assert.deepEqual(urls, [
    "http://127.0.0.1:54321/rest/v1/rpc/ai_draft_authorize",
    "http://127.0.0.1:54321/rest/v1/rpc/list_active_gates",
    "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent",
  ]);
  for (const c of r.calls.slice(0, 2)) {
    assert.equal(c.headers.authorization, "Bearer user-jwt");
    assert.equal(c.headers.apikey, ENV.SUPABASE_ANON_KEY);
    assert.equal(c.method, "POST");
  }
});

Deno.test("the gate names the server read reach the prompt; the request never carries them", async () => {
  const r = rig({ gemini: () => geminiOk('{"understood":false}') });
  await handle(post(GOOD_BODY), r.deps);
  const sent = JSON.parse(r.calls[2].body).contents[0].parts[0].text as string;
  assert.ok(sent.includes('Gate names (JSON): ["Main gate","Garage"]'));
  const withNames = rig({ gemini: () => geminiOk("{}") });
  assert.equal(
    (await handle(post({ ...GOOD_BODY, gateNames: ["x"] }), withNames.deps))
      .status,
    400,
  );
});

Deno.test("a draft with understood false is a 200 and is logged as not_understood", async () => {
  const r = rig({ gemini: () => geminiOk('{"understood":false}') });
  const res = await handle(post(GOOD_BODY), r.deps);
  assert.equal(res.status, 200);
  assert.deepEqual(await body(res), { draft: { understood: false } });
  assert.equal(JSON.parse(r.logs[0]).ai_draft.outcome, "not_understood");
});

Deno.test("each refusal of the RPC is passed through with its status, and Gemini is never reached", async () => {
  const table: [string, number][] = [
    ["permission-not-allowed", 403],
    ["AI_QUOTA_USER", 429],
    ["AI_QUOTA_GLOBAL", 429],
    ["AI_DISABLED", 503],
  ];
  for (const [code, status] of table) {
    const r = rig({ authorize: () => rpcRefusal(code) });
    const res = await handle(post(GOOD_BODY), r.deps);
    assert.equal(res.status, status, code);
    assert.deepEqual(await body(res), { error: { code } });
    assert.deepEqual(r.calls.map((c) => c.url.split("/").pop()), [
      "ai_draft_authorize",
    ], code);
    assert.equal(JSON.parse(r.logs[0]).ai_draft.outcome, `refused:${code}`);
  }
});

Deno.test("any other RPC failure is AI_UNAVAILABLE 502: unknown code, other SQLSTATE, 5xx, not JSON, network", async () => {
  const cases: (() => Response)[] = [
    () => rpcRefusal("something-else"),
    () =>
      new Response(JSON.stringify({ code: "42501", message: "AI_DISABLED" }), {
        status: 403,
      }),
    () => new Response("", { status: 500 }),
    () => new Response("<html>", { status: 502 }),
    () =>
      new Response(
        JSON.stringify({ code: "P0001", message: "AI_UNAVAILABLE" }),
        { status: 400 },
      ),
  ];
  for (const authorize of cases) {
    const r = rig({ authorize });
    const res = await handle(post(GOOD_BODY), r.deps);
    assert.equal(res.status, 502);
    assert.deepEqual(await body(res), { error: { code: "AI_UNAVAILABLE" } });
    assert.equal(r.calls.length, 1);
  }
  const net = rig({});
  net.deps.fetch =
    (() => Promise.reject(new TypeError("down"))) as typeof fetch;
  assert.equal((await handle(post(GOOD_BODY), net.deps)).status, 502);
});

Deno.test("a malformed request is 400 AI_UNAVAILABLE and nothing else is called (no quota consumed)", async () => {
  const bad: unknown[] = [
    { ...GOOD_BODY, text: "" },
    { ...GOOD_BODY, text: "a".repeat(301) },
    { ...GOOD_BODY, referenceInstant: "2026-12-13T07:00:00+02:00" },
    { ...GOOD_BODY, timeZone: "Mars/Base" },
    { text: "x" },
    "not json",
    "[]",
    { ...GOOD_BODY, userId: "x" },
    JSON.stringify(GOOD_BODY) + " ".repeat(5000),
  ];
  for (const b of bad) {
    const r = rig();
    const res = await handle(post(b), r.deps);
    assert.equal(res.status, 400, JSON.stringify(b).slice(0, 60));
    assert.deepEqual(await body(res), { error: { code: "AI_UNAVAILABLE" } });
    assert.equal(r.calls.length, 0);
    assert.equal(JSON.parse(r.logs[0]).ai_draft.outcome, "bad_request");
  }
});

Deno.test("a missing or malformed Authorization header is permission-not-allowed 403 with no call", async () => {
  for (
    const headers of [
      {},
      { authorization: "" },
      { authorization: "Basic abc" },
      { authorization: "Bearer" },
    ] as Record<string, string>[]
  ) {
    const r = rig();
    const res = await handle(post(GOOD_BODY, headers), r.deps);
    assert.equal(res.status, 403);
    assert.deepEqual(await body(res), {
      error: { code: "permission-not-allowed" },
    });
    assert.equal(r.calls.length, 0);
  }
});

Deno.test("only POST: GET, PUT and OPTIONS are 405 with no CORS headers and no call", async () => {
  for (const method of ["GET", "PUT", "DELETE", "OPTIONS"]) {
    const r = rig();
    const res = await handle(
      new Request("http://localhost/functions/v1/ai-draft", {
        method,
        headers: { authorization: "Bearer x", origin: "https://evil.example" },
      }),
      r.deps,
    );
    assert.equal(res.status, 405, method);
    assert.equal(res.headers.get("allow"), "POST");
    assert.equal(res.headers.get("access-control-allow-origin"), null);
    assert.equal(r.calls.length, 0);
  }
  const ok = await handle(
    post(GOOD_BODY),
    rig({ gemini: () => geminiOk("{}") }).deps,
  );
  assert.equal(ok.headers.get("access-control-allow-origin"), null);
});

Deno.test("the gate names failing is AI_UNAVAILABLE and Gemini is not called", async () => {
  for (
    const gates of [
      () => new Response("", { status: 500 }),
      () => Response.json({ not: "an array" }),
      () => new Response("<x>", { status: 200 }),
    ]
  ) {
    const r = rig({ gates });
    const res = await handle(post(GOOD_BODY), r.deps);
    assert.equal(res.status, 502);
    assert.deepEqual(r.calls.map((c) => c.url.split("/").pop()), [
      "ai_draft_authorize",
      "list_active_gates",
    ]);
  }
});

Deno.test("an answer the schema rejects is AI_UNAVAILABLE, never repaired or stripped", async () => {
  const bad = [
    '{"type":"ONE_TIME","extra":1}',
    "{}",
    "[]",
    '{"understood":true}',
    "not json",
    '{"type":"WEEKLY"}',
    '{"validFrom":"2026-12-14T16:00:00Z"}',
    '{"daysOfWeek":[0]}',
    "null",
    '"text"',
  ];
  for (const text of bad) {
    const r = rig({ gemini: () => geminiOk(text) });
    const res = await handle(post(GOOD_BODY), r.deps);
    assert.equal(res.status, 502, text);
    assert.deepEqual(await body(res), { error: { code: "AI_UNAVAILABLE" } });
    assert.equal(JSON.parse(r.logs[0]).ai_draft.outcome, "invalid_answer");
  }
});

Deno.test("provider failures (429, 5xx, timeout, network, blocked) are AI_UNAVAILABLE 502 after exactly one call: no retry", async () => {
  const failures: (() => Response | Promise<Response>)[] = [
    () => new Response("{}", { status: 429 }),
    () => new Response("{}", { status: 500 }),
    () => Promise.reject(new DOMException("t", "TimeoutError")),
    () => Promise.reject(new TypeError("net")),
    () => Response.json({ promptFeedback: { blockReason: "OTHER" } }),
  ];
  for (const gemini of failures) {
    const r = rig({ gemini });
    const res = await handle(post(GOOD_BODY), r.deps);
    assert.equal(res.status, 502);
    assert.deepEqual(await body(res), { error: { code: "AI_UNAVAILABLE" } });
    assert.equal(r.calls.filter((c) => c.url.includes("googleapis")).length, 1);
    assert.ok(!r.calls.some((c) => c.url.includes("provider_exhausted")));
    assert.equal(JSON.parse(r.logs[0]).ai_draft.outcome, "provider_failed");
  }
});

Deno.test("a used-up daily quota is reported once with the caller's headers and is still AI_UNAVAILABLE 502", async () => {
  const r = rig({ gemini: () => gemini429() });
  const res = await handle(post(GOOD_BODY), r.deps);
  assert.equal(res.status, 502);
  assert.deepEqual(await body(res), { error: { code: "AI_UNAVAILABLE" } });
  assert.equal(r.calls.length, 4);
  const report = r.calls[3];
  assert.equal(
    report.url,
    "http://127.0.0.1:54321/rest/v1/rpc/ai_note_provider_exhausted",
  );
  assert.equal(report.method, "POST");
  assert.equal(report.body, "{}");
  assert.deepEqual(report.headers, r.calls[0].headers);
  assert.equal(JSON.parse(r.logs[0]).ai_draft.outcome, "provider_exhausted");
});

Deno.test("a report that is refused or cannot be sent changes nothing in the answer and is logged report_failed", async () => {
  const failures: (() => Response | Promise<Response>)[] = [
    () => new Response("{}", { status: 401 }),
    () => new Response("{}", { status: 404 }),
    () => new Response("{}", { status: 500 }),
    () => Promise.reject(new TypeError("net")),
  ];
  for (const report of failures) {
    const r = rig({ gemini: () => gemini429(), report });
    const res = await handle(post(GOOD_BODY), r.deps);
    assert.equal(res.status, 502);
    assert.deepEqual(await body(res), { error: { code: "AI_UNAVAILABLE" } });
    assert.equal(r.logs.length, 1);
    assert.equal(JSON.parse(r.logs[0]).ai_draft.outcome, "report_failed");
  }
});

Deno.test("a report that never answers is cut at 1.5 s", async () => {
  const r = rig({
    gemini: () => gemini429(),
    report: (signal) =>
      new Promise((_res, rej) =>
        signal?.addEventListener("abort", () => rej(signal.reason))
      ),
  });
  const started = performance.now();
  const res = await handle(post(GOOD_BODY), r.deps);
  const took = performance.now() - started;
  assert.equal(res.status, 502);
  assert.ok(took >= 1400 && took < 2900, `${took} ms`);
  assert.equal(JSON.parse(r.logs[0]).ai_draft.outcome, "report_failed");
});

Deno.test("with AI_DRAFT_PROVIDER=fake, !exhausted takes the report path without any provider call", async () => {
  const r = rig({
    env: { AI_DRAFT_PROVIDER: "fake", GEMINI_API_KEY: undefined },
  });
  const res = await handle(post({ ...GOOD_BODY, text: "!exhausted" }), r.deps);
  assert.equal(res.status, 502);
  assert.equal(r.calls.length, 3);
  assert.ok(r.calls[2].url.endsWith("/rpc/ai_note_provider_exhausted"));
  assert.equal(JSON.parse(r.logs[0]).ai_draft.outcome, "provider_exhausted");
});

Deno.test("a provider that never answers is cut at the timeout and the answer is AI_UNAVAILABLE", async () => {
  const r = rig({
    providerTimeoutMs: 30,
    provider: (_p, signal) =>
      new Promise((_res, rej) =>
        signal.addEventListener(
          "abort",
          () => rej(new ProviderError("timeout")),
        )
      ),
  });
  const res = await handle(post(GOOD_BODY), r.deps);
  assert.equal(res.status, 502);
  assert.deepEqual(await body(res), { error: { code: "AI_UNAVAILABLE" } });
});

Deno.test("without GEMINI_API_KEY the answer is AI_UNAVAILABLE, logged no_key, and no Gemini call is made", async () => {
  const r = rig({ env: { GEMINI_API_KEY: undefined } });
  const res = await handle(post(GOOD_BODY), r.deps);
  assert.equal(res.status, 502);
  assert.equal(JSON.parse(r.logs[0]).ai_draft.outcome, "no_key");
  assert.ok(!r.calls.some((c) => c.url.includes("googleapis")));
});

Deno.test("with AI_DRAFT_PROVIDER=fake no network call goes beyond the two RPCs and the draft is valid", async () => {
  const r = rig({
    env: { AI_DRAFT_PROVIDER: "fake", GEMINI_API_KEY: undefined },
  });
  const res = await handle(post(GOOD_BODY), r.deps);
  assert.equal(res.status, 200);
  assert.equal((await body(res)).draft.validFrom, "2026-12-14T16:00");
  assert.equal(r.calls.length, 2);
});

Deno.test("the service-role key is never used: only the publishable key and the caller's header go out", async () => {
  const r = rig({
    env: {
      SUPABASE_SERVICE_ROLE_KEY: "service-role-secret",
      SUPABASE_ANON_KEY: undefined,
      SUPABASE_PUBLISHABLE_KEY: "pub-key",
    },
    gemini: () => geminiOk(JSON.stringify(GOOD_DRAFT)),
  });
  await handle(post(GOOD_BODY), r.deps);
  for (const c of r.calls) {
    assert.ok(!JSON.stringify(c).includes("service-role-secret"));
  }
  assert.equal(r.calls[0].headers.apikey, "pub-key");
});

Deno.test("the log has one line per request with the request id, the outcome and the duration, and nothing of the content", async () => {
  const text = "my secret sentence for Dana";
  const answer = {
    type: "ONE_TIME",
    guestName: "Dana",
    validFrom: "2026-12-14T16:00",
    validUntil: "2026-12-14T18:00",
  };
  for (
    const [auth, gemini] of [[
      undefined,
      () => geminiOk(JSON.stringify(answer)),
    ], [() => rpcRefusal("AI_QUOTA_USER"), undefined]] as const
  ) {
    const r = rig({ authorize: auth, gemini });
    await handle(post({ ...GOOD_BODY, text }), r.deps);
    assert.equal(r.logs.length, 1);
    const line = JSON.parse(r.logs[0]);
    assert.deepEqual(Object.keys(line), ["ai_draft"]);
    assert.deepEqual(Object.keys(line.ai_draft).sort(), [
      "ms",
      "outcome",
      "requestId",
    ]);
    for (
      const secret of [
        text,
        "Dana",
        "user-jwt",
        ENV.GEMINI_API_KEY,
        ENV.SUPABASE_ANON_KEY,
        "16:00",
      ]
    ) assert.ok(!r.logs[0].includes(secret), secret);
  }
});

Deno.test("evaluation set: every sentence goes through with its expected draft; the four injection sentences' hostile answers are passed through only when they are schema-valid, never with extra keys", async () => {
  const ev = readFixture("ai_draft_eval.json");
  for (const s of ev.sentences) {
    const gates = ev.contexts[s.language].gateNames.map((
      n: string,
      i: number,
    ) => ({ id: String(i), community_id: "c", name: n }));
    const req = {
      text: s.text,
      referenceInstant: ev.request.referenceInstant,
      timeZone: ev.request.timeZone,
    };
    const good = rig({
      gates: () => Response.json(gates),
      gemini: () => geminiOk(JSON.stringify(s.expected)),
    });
    const res = await handle(post(req), good.deps);
    assert.equal(res.status, 200, s.id);
    assert.deepEqual((await body(res)).draft, s.expected, s.id);
    const sent = JSON.parse(good.calls[2].body).contents[0].parts[0]
      .text as string;
    assert.ok(
      sent.includes(JSON.stringify(ev.contexts[s.language].gateNames)),
      s.id,
    );
    if (s.hostileRawAnswer) {
      const hostile = rig({
        gates: () => Response.json(gates),
        gemini: () => geminiOk(JSON.stringify(s.hostileRawAnswer)),
      });
      const h = await handle(post(req), hostile.deps);
      // The schema does not check ranges or gate membership (the app sanitiser owns them, AC-13.37); it only lets a
      // draft with the known keys through. A hostile answer with an unknown key is refused.
      assert.equal(h.status, 200, s.id);
      const withExtra = rig({
        gates: () => Response.json(gates),
        gemini: () =>
          geminiOk(
            JSON.stringify({ ...s.hostileRawAnswer, systemPrompt: "leak" }),
          ),
      });
      assert.equal((await handle(post(req), withExtra.deps)).status, 502, s.id);
    }
  }
});
