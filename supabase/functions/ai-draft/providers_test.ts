import assert from "node:assert/strict";
import { buildPrompt } from "./prompt.ts";
import {
  chooseProvider,
  DEFAULT_GEMINI_MODEL,
  fakeProvider,
  geminiProvider,
} from "./providers.ts";
import { isValidDraft } from "./schema.ts";
import { ENV, gemini429, geminiOk, rig } from "./testkit.ts";
import { ProviderError } from "./types.ts";

const prompt = buildPrompt({
  text: "Dana tomorrow",
  referenceInstant: "2026-12-13T07:00:00Z",
  timeZone: "Asia/Jerusalem",
}, ["Main gate"]);
const signal = () => AbortSignal.timeout(6000);

async function kind(p: Promise<unknown>): Promise<string> {
  try {
    await p;
  } catch (e) {
    if (e instanceof ProviderError) return e.kind;
    throw e;
  }
  return "no error";
}

Deno.test("Gemini: the request goes to the model endpoint with the key in a header, never in the URL, temperature 0 and a response schema", async () => {
  const r = rig({ gemini: () => geminiOk('{"understood":false}') });
  const out = await geminiProvider(r.deps)(prompt, signal());
  assert.equal(out, '{"understood":false}');
  const c = r.calls[0];
  assert.equal(
    c.url,
    `https://generativelanguage.googleapis.com/v1beta/models/${DEFAULT_GEMINI_MODEL}:generateContent`,
  );
  assert.equal(c.headers["x-goog-api-key"], ENV.GEMINI_API_KEY);
  assert.ok(!c.url.includes(ENV.GEMINI_API_KEY));
  const body = JSON.parse(c.body);
  assert.equal(body.generationConfig.temperature, 0);
  assert.equal(body.generationConfig.maxOutputTokens, 600);
  assert.equal(body.generationConfig.responseMimeType, "application/json");
  assert.equal(body.generationConfig.responseSchema.type, "OBJECT");
  assert.equal(body.contents[0].parts[0].text, prompt.user);
  assert.equal(body.systemInstruction.parts[0].text, prompt.system);
  assert.ok(!c.body.includes(ENV.GEMINI_API_KEY));
});

Deno.test("Gemini: GEMINI_MODEL is used when it is a plain model name and refused otherwise", async () => {
  const good = rig({
    env: { GEMINI_MODEL: "gemini-2.5-flash-lite" },
    gemini: () => geminiOk("{}"),
  });
  await geminiProvider(good.deps)(prompt, signal());
  assert.ok(
    good.calls[0].url.includes("/models/gemini-2.5-flash-lite:generateContent"),
  );
  const bad = rig({
    env: { GEMINI_MODEL: "x/../../y?key=1" },
    gemini: () => geminiOk("{}"),
  });
  assert.equal(
    await kind(geminiProvider(bad.deps)(prompt, signal())),
    "bad_model",
  );
  assert.equal(bad.calls.length, 0);
});

Deno.test("Gemini: no key means no network call", async () => {
  const r = rig({ env: { GEMINI_API_KEY: undefined } });
  assert.equal(await kind(geminiProvider(r.deps)(prompt, signal())), "no_key");
  assert.equal(r.calls.length, 0);
});

Deno.test("Gemini: 429, 5xx and 4xx, a network error, a timeout, a blocked, cut, empty or non-JSON answer all fail", async () => {
  const cases: [string, () => Response | Promise<Response>][] = [
    ["provider_429", () => new Response("{}", { status: 429 })],
    ["provider_5xx", () => new Response("{}", { status: 503 })],
    ["provider_4xx", () => new Response("{}", { status: 400 })],
    ["bad_response", () => new Response("<html>", { status: 200 })],
    [
      "blocked",
      () => Response.json({ promptFeedback: { blockReason: "SAFETY" } }),
    ],
    [
      "blocked_or_cut",
      () =>
        Response.json({
          candidates: [{
            finishReason: "MAX_TOKENS",
            content: { parts: [{ text: "{" }] },
          }],
        }),
    ],
    ["blocked_or_cut", () => Response.json({ candidates: [] })],
    [
      "empty",
      () =>
        Response.json({
          candidates: [{
            finishReason: "STOP",
            content: { parts: [{ text: "  " }] },
          }],
        }),
    ],
    [
      "empty",
      () =>
        Response.json({
          candidates: [{ finishReason: "STOP", content: { parts: [] } }],
        }),
    ],
  ];
  for (const [want, gemini] of cases) {
    assert.equal(
      await kind(geminiProvider(rig({ gemini }).deps)(prompt, signal())),
      want,
    );
  }
  const net = rig({
    gemini: () => Promise.reject(new TypeError("fetch failed")),
  });
  assert.equal(
    await kind(geminiProvider(net.deps)(prompt, signal())),
    "network",
  );
  const slow = rig({
    gemini: () => Promise.reject(new DOMException("timed out", "TimeoutError")),
  });
  assert.equal(
    await kind(geminiProvider(slow.deps)(prompt, signal())),
    "timeout",
  );
});

Deno.test("Gemini: only a 429 with a PerDay quota violation is a used-up daily quota", async () => {
  const kindOf = (gemini: () => Response) =>
    kind(geminiProvider(rig({ gemini }).deps)(prompt, signal()));
  assert.equal(await kindOf(() => gemini429()), "provider_daily_quota");
  const status = { status: 429 };
  const others: (() => Response)[] = [
    () => gemini429("GenerateRequestsPerMinutePerProjectPerModel-FreeTier"),
    () => gemini429(undefined, "type.googleapis.com/google.rpc.ErrorInfo"),
    () => new Response(null, status),
    () => new Response("<html>PerDay</html>", status),
    () => Response.json(null, status),
    () => Response.json({ error: { details: "PerDay" } }, status),
    () => Response.json({ error: { details: [null] } }, status),
    () =>
      Response.json({
        error: {
          details: [{
            "@type": "type.googleapis.com/google.rpc.QuotaFailure",
          }],
        },
      }, status),
    // longer than 16 KB: not read to the end, so not believed
    () => gemini429("PerDay" + "x".repeat(17 * 1024)),
  ];
  for (const gemini of others) {
    assert.equal(await kindOf(gemini), "provider_429");
  }
});

Deno.test("Gemini: a 429 whose body stalls ends with the request's timeout and is not a daily quota", async () => {
  const r = rig();
  // As the real fetch does: aborting the request's signal errors the body stream that is still open.
  r.deps.fetch = (_url, init) =>
    Promise.resolve(
      new Response(
        new ReadableStream({
          start(controller) {
            const abort = init?.signal;
            abort?.addEventListener("abort", () => {
              controller.error(abort.reason);
            });
          },
        }),
        { status: 429 },
      ),
    );
  const out = geminiProvider(r.deps)(prompt, AbortSignal.timeout(50));
  assert.equal(await kind(out), "provider_429");
});

Deno.test("the fake provider answers a valid draft for the day after the local date, with no network", async () => {
  const out = JSON.parse(await fakeProvider()(prompt, signal()));
  assert.equal(isValidDraft(out), true);
  assert.equal(out.validFrom, "2026-12-14T16:00");
  assert.equal(out.validUntil, "2026-12-14T18:00");
});

Deno.test("the fake provider has three switches for the tests of the caller: !understood, !invalid and !exhausted", async () => {
  const p = (text: string) =>
    buildPrompt({
      text,
      referenceInstant: "2026-12-13T07:00:00Z",
      timeZone: "UTC",
    }, []);
  assert.deepEqual(
    JSON.parse(await fakeProvider()(p("!understood"), signal())),
    { understood: false },
  );
  assert.equal(
    isValidDraft(JSON.parse(await fakeProvider()(p("!invalid"), signal()))),
    false,
  );
  assert.equal(
    await kind(fakeProvider()(p("!exhausted"), signal())),
    "provider_daily_quota",
  );
});

Deno.test("the provider is Gemini unless AI_DRAFT_PROVIDER is exactly fake", async () => {
  const hosted = rig({ gemini: () => geminiOk('{"understood":false}') });
  await chooseProvider(hosted.deps)(prompt, signal());
  assert.equal(hosted.calls.length, 1);
  for (const v of [undefined, "", "gemini", "FAKE", "fake "]) {
    const r = rig({
      env: { AI_DRAFT_PROVIDER: v },
      gemini: () => geminiOk("{}"),
    });
    await chooseProvider(r.deps)(prompt, signal());
    assert.equal(r.calls.length, 1, String(v));
  }
  const fake = rig({ env: { AI_DRAFT_PROVIDER: "fake" } });
  await chooseProvider(fake.deps)(prompt, signal());
  assert.equal(fake.calls.length, 0);
});
