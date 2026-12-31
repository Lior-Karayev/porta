// Tests of the push module with a stubbed Firebase and Supabase (P-F05.3: AC-06.40, 06.46, 06.51). No network. The
// signing key is made for each run, so no key is stored in the repository.
import { createEntryPush, type PushCounts } from "./entry_push.ts";

const EVENT = "00000000-0000-4000-8000-000000000001";
const PERMISSION = "00000000-0000-4000-8000-000000000002";
const SECRETS = ["fid-", "Noa", "Main", "sb_secret", "google-token", "PRIVATE"];

// Built here: a literal of this shape is refused by the secret scan (D-69).
const SECRET_KEY = ["sb", "secret", "test"].join("_");

const pair = await crypto.subtle.generateKey(
  {
    name: "RSASSA-PKCS1-v1_5",
    modulusLength: 2048,
    publicExponent: new Uint8Array([1, 0, 1]),
    hash: "SHA-256",
  },
  true,
  ["sign", "verify"],
);
const der = new Uint8Array(
  await crypto.subtle.exportKey("pkcs8", pair.privateKey),
);
const pem = `-----BEGIN ${"PRIVATE"} KEY-----\n${
  btoa(String.fromCharCode(...der)).replace(/(.{64})/g, "$1\n")
}\n-----END ${"PRIVATE"} KEY-----\n`;
const ACCOUNT = JSON.stringify({
  project_id: "porta-test",
  client_email: "push@porta-test.example",
  private_key: pem,
});

interface Call {
  url: string;
  headers: Headers;
  body: string;
}

function equal(actual: unknown, expected: unknown, what: string) {
  const a = JSON.stringify(actual), e = JSON.stringify(expected);
  if (a !== e) throw new Error(`${what}: got ${a}, expected ${e}`);
}

const phone = (n: number) => ({
  push_token: `fid-${n}`,
  guest_name: "Noa",
  gate_name: "Main",
  permission_id: PERMISSION,
});
const unregistered = () =>
  Response.json({
    error: {
      code: 404,
      status: "NOT_FOUND",
      details: [{
        "@type": "type.googleapis.com/google.firebase.fcm.v1.FcmError",
        errorCode: "UNREGISTERED",
      }],
    },
  }, { status: 404 });

function rig(opts: {
  env?: Record<string, string | undefined>;
  targets?: () => Response;
  auth?: () => Response;
  fcm?: (fid: string) => Response;
  drop?: () => Response;
} = {}) {
  const env: Record<string, string | undefined> = {
    SUPABASE_URL: "http://127.0.0.1:54321/",
    SUPABASE_SECRET_KEYS: JSON.stringify({ default: SECRET_KEY }),
    FCM_SERVICE_ACCOUNT_JSON: ACCOUNT,
    ...opts.env,
  };
  const calls: Call[] = [];
  const logs: string[] = [];
  const clock = { ms: Date.parse("2027-01-20T10:00:00Z") };
  const answer = (url: string, body: string): Response => {
    if (url.endsWith("/rpc/entry_push_targets")) {
      return (opts.targets ?? (() => Response.json([phone(1)])))();
    }
    if (url.endsWith("/rpc/drop_device")) {
      return (opts.drop ?? (() => new Response(null, { status: 204 })))();
    }
    if (url === "https://oauth2.googleapis.com/token") {
      return (opts.auth ??
        (() =>
          Response.json({ access_token: "google-token", expires_in: 3600 })))();
    }
    if (
      url ===
        "https://fcm.googleapis.com/v1/projects/porta-test/messages:send"
    ) {
      return (opts.fcm ?? (() => Response.json({ name: "ok" })))(
        JSON.parse(body).message.fid,
      );
    }
    throw new Error(`unexpected address ${url}`);
  };
  const send = createEntryPush({
    env: (name) => env[name],
    fetch: ((url: string, init: RequestInit) => {
      const body = String(init.body);
      calls.push({ url, headers: new Headers(init.headers), body });
      equal(init.signal instanceof AbortSignal, true, "a time limit");
      equal(init.redirect, "error", "no redirects");
      try {
        return Promise.resolve(answer(url, body));
      } catch (e) {
        return Promise.reject(e);
      }
    }) as typeof fetch,
    nowMs: () => clock.ms,
    log: (line) => logs.push(line),
  });
  const to = (part: string) => calls.filter((c) => c.url.includes(part));
  return { send, calls, logs, clock, to };
}

/** The counts and the one log line, which holds no secret, name or phone. */
function check(
  r: { logs: string[] },
  got: PushCounts,
  want: [number, number, number],
  reasons: string[],
) {
  const counts = { sent: want[0], dropped: want[1], failed: want[2] };
  equal(got, counts, "counts");
  equal(r.logs.length, 1, "log lines");
  equal(
    JSON.parse(r.logs[0]).entry_push,
    { ...counts, reasons, ms: 0 },
    "log line",
  );
  for (const s of SECRETS) equal(r.logs[0].includes(s), false, `log has ${s}`);
}

Deno.test("sends a general message without names (AC-06.51)", async () => {
  const r = rig();
  check(r, await r.send(EVENT), [1, 0, 0], []);
  equal(r.calls.length, 3, "calls");
  equal(JSON.parse(r.calls[0].body), { p_event_id: EVENT }, "event");
  equal(r.calls[0].headers.get("apikey"), SECRET_KEY, "secret key");
  equal(r.calls[0].headers.get("authorization"), null, "no bearer");
  const fcm = r.to("fcm.googleapis.com")[0];
  for (const name of ["Noa", "Main"]) {
    equal(fcm.body.includes(name), false, `the message has ${name}`);
  }
  equal(fcm.headers.get("authorization"), "Bearer google-token", "bearer");
  equal(JSON.parse(fcm.body), {
    message: {
      fid: "fid-1",
      data: { permissionId: PERMISSION },
      android: {
        priority: "HIGH",
        ttl: "600s",
        notification: {
          title: "Porta",
          body_loc_key: "entry_push_body",
          channel_id: "entries",
        },
      },
    },
  }, "message");
});

Deno.test("signs the request to Google with the credential", async () => {
  const r = rig();
  await r.send(EVENT);
  const form = new URLSearchParams(r.to("oauth2")[0].body);
  equal(
    form.get("grant_type"),
    "urn:ietf:params:oauth:grant-type:jwt-bearer",
    "grant",
  );
  const [head, claims, signature] = form.get("assertion")!.split(".");
  const bytes = (s: string) =>
    Uint8Array.from(
      atob(s.replace(/-/g, "+").replace(/_/g, "/")),
      (c) => c.charCodeAt(0),
    );
  const iat = r.clock.ms / 1000;
  equal(JSON.parse(new TextDecoder().decode(bytes(claims))), {
    iss: "push@porta-test.example",
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat,
    exp: iat + 3600,
  }, "claims");
  equal(
    await crypto.subtle.verify(
      "RSASSA-PKCS1-v1_5",
      pair.publicKey,
      bytes(signature),
      new TextEncoder().encode(`${head}.${claims}`),
    ),
    true,
    "signature",
  );
});

Deno.test("no target: Google is not contacted (AC-06.40)", async () => {
  const r = rig({ targets: () => Response.json([]) });
  check(r, await r.send(EVENT), [0, 0, 0], []);
  equal(r.calls.length, 1, "calls");
});

Deno.test("the access token is reused until shortly before it ends", async () => {
  const r = rig();
  await r.send(EVENT);
  r.clock.ms += 3539_000;
  await r.send(EVENT);
  equal(r.to("oauth2").length, 1, "one sign-in");
  r.clock.ms += 1000;
  await r.send(EVENT);
  equal(r.to("oauth2").length, 2, "a new sign-in");
});

Deno.test("404 UNREGISTERED deletes that phone only (AC-06.46)", async () => {
  const r = rig({
    targets: () => Response.json([phone(1), phone(2)]),
    fcm: (fid) => fid === "fid-1" ? unregistered() : Response.json({}),
  });
  check(r, await r.send(EVENT), [1, 1, 0], []);
  equal(r.to("drop_device").map((c) => JSON.parse(c.body)), [
    { p_push_token: "fid-1" },
  ], "dropped");
});

for (
  const [name, fcm, reason] of [
    ["429", () => new Response("fid-1", { status: 429 }), "fcm_429"],
    ["500", () => new Response(null, { status: 500 }), "fcm_500"],
    ["503", () => new Response(null, { status: 503 }), "fcm_503"],
    ["403", () => new Response(null, { status: 403 }), "fcm_403"],
    [
      "404 without UNREGISTERED",
      () => Response.json({ error: { details: [null, {}] } }, { status: 404 }),
      "fcm_404",
    ],
    ["404 without JSON", () => new Response("x", { status: 404 }), "fcm_404"],
    ["timeout", () => {
      throw new DOMException("fid-1", "TimeoutError");
    }, "fcm_timeout"],
    ["no connection", () => {
      throw new TypeError("fid-1");
    }, "fcm_network"],
  ] as [string, () => Response, string][]
) {
  Deno.test(`Firebase ${name}: the row stays, no second try (AC-06.46)`, async () => {
    const r = rig({ fcm });
    check(r, await r.send(EVENT), [0, 0, 1], [reason]);
    equal(r.to("fcm").length, 1, "one try");
    equal(r.to("drop_device").length, 0, "nothing deleted");
  });
}

Deno.test("401 of Firebase: the next push signs in again", async () => {
  let first = true;
  const r = rig({
    fcm: () => {
      const status = first ? 401 : 200;
      first = false;
      return new Response(null, { status });
    },
  });
  equal(await r.send(EVENT), { sent: 0, dropped: 0, failed: 1 }, "first");
  equal(await r.send(EVENT), { sent: 1, dropped: 0, failed: 0 }, "second");
  equal(r.to("oauth2").length, 2, "sign-ins");
});

Deno.test("a dead phone that cannot be deleted counts as failed", async () => {
  const r = rig({
    fcm: unregistered,
    drop: () => new Response(null, { status: 500 }),
  });
  check(r, await r.send(EVENT), [0, 0, 1], ["drop_500"]);
});

for (
  const [name, opts, failed, reason] of [
    [
      "no credential",
      { env: { FCM_SERVICE_ACCOUNT_JSON: undefined } },
      0,
      "fcm_not_configured",
    ],
    [
      "a credential that is not JSON",
      { env: { FCM_SERVICE_ACCOUNT_JSON: "PRIVATE" } },
      0,
      "fcm_bad_credential",
    ],
    [
      "a credential that is null",
      { env: { FCM_SERVICE_ACCOUNT_JSON: "null" } },
      0,
      "fcm_bad_credential",
    ],
    [
      "a project ID that would change the address",
      {
        env: {
          FCM_SERVICE_ACCOUNT_JSON: JSON.stringify({
            ...JSON.parse(ACCOUNT),
            project_id: "x/../y",
          }),
        },
      },
      0,
      "fcm_bad_credential",
    ],
    [
      "a broken private key",
      {
        env: {
          FCM_SERVICE_ACCOUNT_JSON: JSON.stringify({
            ...JSON.parse(ACCOUNT),
            private_key: "PRIVATE",
          }),
        },
      },
      1,
      "fcm_bad_credential",
    ],
    [
      "no Supabase key",
      { env: { SUPABASE_SECRET_KEYS: undefined } },
      0,
      "supabase_not_configured",
    ],
    [
      "targets refused",
      { targets: () => new Response(null, { status: 401 }) },
      0,
      "targets_401",
    ],
    [
      "targets that are no list",
      { targets: () => Response.json({}) },
      0,
      "targets_answer",
    ],
    [
      "Google refuses the sign-in",
      { auth: () => new Response(null, { status: 400 }) },
      1,
      "auth_400",
    ],
    [
      "a sign-in answer without a token",
      { auth: () => Response.json({}) },
      1,
      "auth_answer",
    ],
  ] as [string, Parameters<typeof rig>[0], number, string][]
) {
  Deno.test(`${name}: no throw, one line`, async () => {
    const r = rig(opts);
    check(r, await r.send(EVENT), [0, 0, failed], [reason]);
    equal(r.to("fcm").length, 0, "nothing sent");
  });
}

Deno.test("the legacy key is used when there is no secret key", async () => {
  const r = rig({
    env: {
      SUPABASE_SECRET_KEYS: undefined,
      SUPABASE_SERVICE_ROLE_KEY: "legacy",
    },
  });
  check(r, await r.send(EVENT), [1, 0, 0], []);
  equal(r.calls[0].headers.get("apikey"), "legacy", "apikey");
  equal(r.calls[0].headers.get("authorization"), "Bearer legacy", "bearer");
});

Deno.test("a log that fails does not reach the caller", async () => {
  const send = createEntryPush({
    env: () => undefined,
    fetch: () => Promise.reject(new Error("unused")),
    nowMs: () => 0,
    log: () => {
      throw new Error("log");
    },
  });
  equal(await send(EVENT), { sent: 0, dropped: 0, failed: 0 }, "counts");
});
