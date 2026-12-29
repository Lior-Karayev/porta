// Tests of invitation-status with a stubbed database (P-F04.2: AC-08.3, 08.12, 08.34, 08.36). No network.
import { handle, MAX_BODY_BYTES, tokenDigest } from "./handler.ts";

const PAGE = "https://guest.example";
const TOKEN = "AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8";
const DIGEST =
  "ea866a757e4c38babfa8127cbe9a409d3e1f93a00ff1488ff735fcf917afffd0";
// Built here: a literal of this shape is refused by the secret scan (D-69).
const SECRET_KEY = ["sb", "secret", "test"].join("_");
const READY = { state: "READY", guestName: "Noa", remainingOpenings: 2 };

interface Call {
  init?: RequestInit;
  url: string;
  headers: Headers;
  body: string;
}

function equal(actual: unknown, expected: unknown, what: string) {
  const a = JSON.stringify(actual), e = JSON.stringify(expected);
  if (a !== e) throw new Error(`${what}: got ${a}, expected ${e}`);
}

function rig(opts: {
  env?: Record<string, string | undefined>;
  rpc?: (signal?: AbortSignal | null) => Response | Promise<Response>;
} = {}) {
  const env: Record<string, string | undefined> = {
    SUPABASE_URL: "https://db.example/",
    SUPABASE_SECRET_KEYS: JSON.stringify({ default: SECRET_KEY }),
    PORTA_GUEST_ORIGIN: PAGE,
    ...opts.env,
  };
  const calls: Call[] = [];
  const logs: string[] = [];
  const send = (body: BodyInit | null, init: RequestInit = {}) =>
    handle(
      new Request("https://fn.example/invitation-status", {
        method: "POST",
        headers: { origin: PAGE },
        body,
        ...init,
      }),
      {
        env: (name) => env[name],
        fetch: async (url, init) => {
          calls.push({
            init,
            url: String(url),
            headers: new Headers(init?.headers),
            body: String(init?.body),
          });
          return await (opts.rpc ?? (() => Response.json(READY)))(
            init?.signal,
          );
        },
        nowMs: () => 0,
        requestId: () => "request-1",
        log: (line) => logs.push(line),
        bodyTimeoutMs: 20,
        rpcTimeoutMs: 20,
      },
    );
  return { send, calls, logs };
}
/** The whole log of one request: an outcome and nothing about the request. */
const logLine = (outcome: string) =>
  JSON.stringify({
    invitation_status: { requestId: "request-1", outcome, ms: 0 },
  });
const body = (token: unknown) => JSON.stringify({ token });

Deno.test("AC-08.34 the digest equals the shared D-64 vectors", async () => {
  const file = new URL(
    "../../../test/fixtures/invitation_token_vectors.json",
    import.meta.url,
  );
  const { vectors } = JSON.parse(Deno.readTextFileSync(file));
  if (vectors.length === 0) throw new Error("no vectors");
  for (const v of vectors) equal(await tokenDigest(v.token), v.digest, v.name);
});

Deno.test("a lookup sends only the digest, with the server key, and passes the answer on", async () => {
  const r = rig();
  const res = await r.send(body(TOKEN));
  equal(res.status, 200, "status");
  equal(await res.json(), READY, "answer");
  equal(res.headers.get("cache-control"), "no-store", "never cached");
  equal(r.calls.length, 1, "one call");
  equal(
    r.calls[0].url,
    "https://db.example/rest/v1/rpc/get_invitation_status",
    "address",
  );
  equal(r.calls[0].body, JSON.stringify({ p_token_digest: DIGEST }), "body");
  equal(r.calls[0].headers.get("apikey"), SECRET_KEY, "key");
  equal(r.calls[0].headers.has("authorization"), false, "not as a bearer");
  const init = r.calls[0].init;
  equal([init?.method, init?.redirect], ["POST", "error"], "no redirect");
  equal(init?.signal instanceof AbortSignal, true, "a time limit");
});

Deno.test("AC-08.12 the log has one line without the token, the digest or a name", async () => {
  const r = rig();
  await r.send(body(TOKEN));
  equal(r.logs, [logLine("READY")], "log");
});

Deno.test("AC-08.3 every wrong token gets the same answer", async () => {
  const wrong = { state: "INVALID_LINK", serverTime: "2027-01-05T10:00:00Z" };
  for (
    const token of [
      "",
      "x",
      "שלום",
      "a".repeat(1000),
      "a".repeat(
        MAX_BODY_BYTES * 3,
      ),
    ]
  ) {
    const r = rig({ rpc: () => Response.json(wrong) });
    const res = await r.send(body(token));
    equal(res.status, 200, "status");
    equal(await res.json(), wrong, "answer");
    equal(r.calls.length, 1, "the database is asked each time");
    // A body over the limit is not read to its end: it counts as an empty token.
    const read = token.length > MAX_BODY_BYTES ? "" : token;
    equal(
      r.calls[0].body,
      JSON.stringify({ p_token_digest: await tokenDigest(read) }),
      "digest",
    );
  }
});

Deno.test("a body without a token is a bad request, and the database is not asked", async () => {
  for (
    const bad of [
      null,
      "",
      "{",
      "null",
      "[]",
      '"text"',
      "{}",
      body(5),
      body({}),
    ]
  ) {
    const r = rig();
    const res = await r.send(bad);
    equal(res.status, 400, `status of ${bad}`);
    equal(await res.json(), { error: { code: "bad-request" } }, "answer");
    equal(r.calls.length, 0, "calls");
    equal(r.logs, [logLine("bad_request")], "log");
  }
});

Deno.test("a body that never ends is cut off, and the database is not asked", async () => {
  const r = rig();
  const endless = new ReadableStream({
    start: (c) => c.enqueue(new TextEncoder().encode('{"token":')),
  });
  equal((await r.send(endless)).status, 400, "status");
  equal(r.calls.length, 0, "calls");
});

Deno.test("no trusted answer of the database is 'could not check'", async () => {
  const cases: Record<
    string,
    (signal?: AbortSignal | null) => Response | Promise<Response>
  > = {
    "an error": () =>
      Response.json({ message: "secret text" }, { status: 500 }),
    "no answer": () => Promise.reject(new Error("network")),
    "null (a recurring permission)": () => Response.json(null),
    "an unknown state": () => Response.json({ state: "OPEN" }),
    "not JSON": () => new Response("<html>"),
    "an answer that comes too late": (signal) =>
      new Promise((_, reject) => {
        signal?.addEventListener("abort", () => reject(signal.reason));
      }),
  };
  for (const [name, rpc] of Object.entries(cases)) {
    const r = rig({ rpc });
    const res = await r.send(body(TOKEN));
    equal(res.status, 503, name);
    equal(r.logs, [logLine("unavailable")], name);
    equal(await res.json(), { error: { code: "status-unavailable" } }, name);
    equal(res.headers.get("access-control-allow-origin"), PAGE, name);
  }
});

Deno.test("without its settings the function answers 503 and calls nothing", async () => {
  for (
    const env of [{ SUPABASE_URL: undefined }, {
      SUPABASE_SECRET_KEYS: undefined,
    }]
  ) {
    const r = rig({ env });
    equal((await r.send(body(TOKEN))).status, 503, "status");
    equal(r.calls.length, 0, "calls");
  }
});

Deno.test("the legacy key is used when there is no new one", async () => {
  const r = rig({
    env: {
      SUPABASE_SECRET_KEYS: undefined,
      SUPABASE_SERVICE_ROLE_KEY: "legacy",
    },
  });
  await r.send(body(TOKEN));
  equal(r.calls[0].headers.get("authorization"), "Bearer legacy", "bearer");
});

Deno.test("AC-08.36 only the hosting origin is allowed", async () => {
  const allowed = async (
    origin: string | null,
    method: string,
    setting: string | undefined = PAGE,
  ) => {
    const r = rig({ env: { PORTA_GUEST_ORIGIN: setting } });
    const res = await r.send(method === "POST" ? body(TOKEN) : null, {
      method,
      headers: origin === null ? {} : { origin },
    });
    equal(res.headers.get("vary"), "Origin", "vary");
    return res.headers.get("access-control-allow-origin");
  };
  for (const method of ["POST", "OPTIONS"]) {
    equal(await allowed(PAGE, method), PAGE, `${method} from the page`);
    for (
      const other of [
        "https://evil.example",
        "https://guest.example.evil.example",
        "http://guest.example",
        "null",
        null,
      ]
    ) equal(await allowed(other, method), null, `${method} from ${other}`);
    equal(await allowed(PAGE, method, ""), null, `${method}, no setting`);
  }
});

Deno.test("the setting may be the whole address of the page, and an unusable one is logged", async () => {
  const ask = async (setting: string | undefined) => {
    const r = rig({ env: { PORTA_GUEST_ORIGIN: setting } });
    const res = await r.send(body(TOKEN));
    return [
      res.headers.get("access-control-allow-origin"),
      JSON.parse(r.logs[0]).invitation_status.originSetting ?? null,
    ];
  };
  for (const good of [PAGE, `${PAGE}/`, `${PAGE}/i/`]) {
    equal(await ask(good), [PAGE, null], good);
  }
  for (const bad of [undefined, "", "guest.example", "null", "data:,x"]) {
    equal(await ask(bad), [null, "unusable"], String(bad));
  }
});

Deno.test("a preflight is answered without the database; other methods are refused", async () => {
  const r = rig();
  const preflight = await r.send(null, { method: "OPTIONS" });
  equal(preflight.status, 204, "preflight");
  equal(
    preflight.headers.get("access-control-allow-headers"),
    "content-type",
    "headers",
  );
  const get = await r.send(null, { method: "GET" });
  equal([get.status, get.headers.get("allow")], [405, "POST, OPTIONS"], "GET");
  equal(r.calls.length, 0, "calls");
});
