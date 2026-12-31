// The push about a granted entry (P-F05.3 #65; CONTRACTS.md section 18.7). An Edge Function calls
// sendEntryPush(eventId) after its transaction has committed, only for a receipt that this call created as granted.
// The database decides who gets one (entry_push_targets); this module only delivers. It never throws, never repeats a
// send, and writes one log line without a name, a phone ID, a key or an address.

/** How many phones got the message, had a dead registration that was deleted, or could not be reached. */
export interface PushCounts {
  sent: number;
  dropped: number;
  failed: number;
}

/** Everything outside the module, so that the tests need no network, Supabase or Firebase. */
export interface PushDeps {
  env: (name: string) => string | undefined;
  fetch: typeof fetch;
  nowMs: () => number;
  log: (line: string) => void;
}

/** The app contains the text under this key in each language: a general text without arguments, so it names nobody. */
export const BODY_KEY = "entry_push_body";
/** The Android notification channel that the app creates. */
export const CHANNEL_ID = "entries";

const TOKEN_URL = "https://oauth2.googleapis.com/token";
const SCOPE = "https://www.googleapis.com/auth/firebase.messaging";
const TIMEOUT_MS = 3000;
/** After this time an undelivered push is old news, and the phone may have signed out: Firebase drops it. */
const TTL = "600s";
/** A Google access token is replaced one minute before it ends. */
const TOKEN_MARGIN_MS = 60_000;

interface Target {
  push_token: string;
  permission_id: string;
}

interface Account {
  projectId: string;
  email: string;
  privateKey: string;
}

/** Why something failed: a fixed word for the log, never a text from outside. */
class PushError extends Error {}

/** A sender with its own cached Google access token. */
export function createEntryPush(
  deps: PushDeps,
): (eventId: string) => Promise<PushCounts> {
  let cached: { value: string; endsMs: number } | null = null;

  async function accessToken(account: Account): Promise<string> {
    if (cached && deps.nowMs() < cached.endsMs) return cached.value;
    const res = await request(deps, "auth", TOKEN_URL, {
      headers: { "content-type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({
        grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
        assertion: await signedAssertion(account, deps.nowMs()),
      }).toString(),
    });
    const body = await json(res) as
      | { access_token?: unknown; expires_in?: unknown }
      | null;
    if (
      !res.ok || typeof body?.access_token !== "string" ||
      typeof body.expires_in !== "number"
    ) throw new PushError(res.ok ? "auth_answer" : `auth_${res.status}`);
    cached = {
      value: body.access_token,
      endsMs: deps.nowMs() + body.expires_in * 1000 - TOKEN_MARGIN_MS,
    };
    return cached.value;
  }

  async function sendOne(
    account: Account,
    token: string,
    target: Target,
  ): Promise<"sent" | "dropped"> {
    const res = await request(
      deps,
      "fcm",
      `https://fcm.googleapis.com/v1/projects/${account.projectId}/messages:send`,
      {
        headers: {
          "content-type": "application/json",
          authorization: `Bearer ${token}`,
        },
        body: JSON.stringify(message(target)),
      },
    );
    if (res.ok) {
      await discard(res);
      return "sent";
    }
    if (res.status === 404 && isUnregistered(await json(res))) {
      const dropped = await rpc(deps, "drop_device", {
        p_push_token: target.push_token,
      });
      await discard(dropped);
      if (!dropped.ok) throw new PushError(`drop_${dropped.status}`);
      return "dropped";
    }
    await discard(res);
    if (res.status === 401) cached = null;
    throw new PushError(`fcm_${res.status}`);
  }

  return async (eventId) => {
    const started = deps.nowMs();
    const counts: PushCounts = { sent: 0, dropped: 0, failed: 0 };
    const reasons = new Set<string>();
    const reason = (e: unknown) =>
      reasons.add(e instanceof PushError ? e.message : "unexpected");
    let targets: Target[] = [];
    try {
      const account = readAccount(deps.env("FCM_SERVICE_ACCOUNT_JSON"));
      targets = await readTargets(deps, eventId);
      if (targets.length > 0) {
        const token = await accessToken(account);
        const results = await Promise.allSettled(
          targets.map((t) => sendOne(account, token, t)),
        );
        for (const r of results) {
          if (r.status === "fulfilled") {
            counts[r.value]++;
          } else {
            counts.failed++;
            reason(r.reason);
          }
        }
      }
    } catch (e) {
      counts.failed = targets.length;
      reason(e);
    }
    try {
      deps.log(JSON.stringify({
        entry_push: {
          ...counts,
          reasons: [...reasons],
          ms: deps.nowMs() - started,
        },
      }));
    } catch {
      // A failing log changes nothing for the caller.
    }
    return counts;
  };
}

/** Sends the push of one granted receipt. Never throws; the caller does not wait for it before it answers. */
export const sendEntryPush: (eventId: string) => Promise<PushCounts> =
  createEntryPush({
    env: (name) => Deno.env.get(name),
    fetch: (...args) => fetch(...args),
    nowMs: () => Date.now(),
    log: (line) => console.log(line),
  });

/**
 * The whole message: the phone, the app's own general text, and the permission to open. It names nobody, because it
 * passes through Google, shows on a locked screen and can reach a phone whose resident has signed out.
 */
function message(target: Target): unknown {
  return {
    message: {
      fid: target.push_token,
      data: { permissionId: target.permission_id },
      android: {
        priority: "HIGH",
        ttl: TTL,
        notification: {
          title: "Porta",
          body_loc_key: BODY_KEY,
          channel_id: CHANNEL_ID,
        },
      },
    },
  };
}

/** Only this answer means that the registration is gone; another 404 can be a wrong project ID. */
function isUnregistered(body: unknown): boolean {
  const details = (body as { error?: { details?: unknown } } | null)?.error
    ?.details;
  return Array.isArray(details) &&
    details.some((d) =>
      (d as { errorCode?: unknown } | null)?.errorCode === "UNREGISTERED"
    );
}

async function readTargets(
  deps: PushDeps,
  eventId: string,
): Promise<Target[]> {
  const res = await rpc(deps, "entry_push_targets", { p_event_id: eventId });
  if (!res.ok) {
    await discard(res);
    throw new PushError(`targets_${res.status}`);
  }
  const rows = await json(res);
  if (!Array.isArray(rows)) throw new PushError("targets_answer");
  return rows as Target[];
}

function rpc(deps: PushDeps, name: string, args: unknown): Promise<Response> {
  const url = deps.env("SUPABASE_URL");
  const headers = serverKey(deps);
  if (!url || !headers) throw new PushError("supabase_not_configured");
  return request(
    deps,
    "rpc",
    `${url.replace(/\/+$/, "")}/rest/v1/rpc/${name}`,
    {
      headers: { "content-type": "application/json", ...headers },
      body: JSON.stringify(args),
    },
  );
}

/** The new secret key goes in `apikey` only, because it is not a JWT; the legacy key also as the bearer (D-69). */
function serverKey(deps: PushDeps): Record<string, string> | null {
  try {
    const key = JSON.parse(deps.env("SUPABASE_SECRET_KEYS") ?? "{}")?.default;
    if (typeof key === "string" && key !== "") return { apikey: key };
  } catch {
    // Not JSON: the legacy key is tried.
  }
  const legacy = deps.env("SUPABASE_SERVICE_ROLE_KEY");
  return legacy ? { apikey: legacy, authorization: `Bearer ${legacy}` } : null;
}

async function request(
  deps: PushDeps,
  step: string,
  url: string,
  init: { headers: Record<string, string>; body: string },
): Promise<Response> {
  try {
    return await deps.fetch(url, {
      method: "POST",
      ...init,
      redirect: "error", // A redirect must not carry a key to another address.
      signal: AbortSignal.timeout(TIMEOUT_MS),
    });
  } catch (e) {
    const timeout = e instanceof DOMException && e.name === "TimeoutError";
    throw new PushError(`${step}_${timeout ? "timeout" : "network"}`);
  }
}

/** Ends an answer that nobody reads. A failure here changes nothing. */
async function discard(res: Response): Promise<void> {
  try {
    await res.body?.cancel();
  } catch {
    // The connection is already gone.
  }
}

async function json(res: Response): Promise<unknown> {
  try {
    return await res.json();
  } catch {
    return null;
  }
}

function readAccount(secret: string | undefined): Account {
  if (!secret) throw new PushError("fcm_not_configured");
  let a: Record<string, unknown> | null = null;
  try {
    a = JSON.parse(secret);
  } catch {
    // Reported below, without the text of the secret.
  }
  const { project_id, client_email, private_key } = a ?? {};
  if (
    typeof project_id !== "string" || !/^[a-z0-9-]+$/.test(project_id) ||
    typeof client_email !== "string" || typeof private_key !== "string"
  ) throw new PushError("fcm_bad_credential");
  return {
    projectId: project_id,
    email: client_email,
    privateKey: private_key,
  };
}

/** The signed statement that Google exchanges for an access token (RFC 7523, RS256). */
async function signedAssertion(
  account: Account,
  nowMs: number,
): Promise<string> {
  const iat = Math.floor(nowMs / 1000);
  const encode = (value: unknown) =>
    base64Url(new TextEncoder().encode(JSON.stringify(value)));
  const content = `${encode({ alg: "RS256", typ: "JWT" })}.${
    encode({
      iss: account.email,
      scope: SCOPE,
      aud: TOKEN_URL,
      iat,
      exp: iat + 3600,
    })
  }`;
  try {
    const der = Uint8Array.from(
      atob(account.privateKey.replace(/-----[^-]+-----|\s/g, "")),
      (c) => c.charCodeAt(0),
    );
    const algorithm = { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" };
    const key = await crypto.subtle.importKey("pkcs8", der, algorithm, false, [
      "sign",
    ]);
    const signature = await crypto.subtle.sign(
      algorithm.name,
      key,
      new TextEncoder().encode(content),
    );
    return `${content}.${base64Url(new Uint8Array(signature))}`;
  } catch {
    throw new PushError("fcm_bad_credential");
  }
}

function base64Url(bytes: Uint8Array): string {
  return btoa(String.fromCharCode(...bytes))
    .replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}
