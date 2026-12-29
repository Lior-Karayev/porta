// The request handler of invitation-status (P-F04.2, PRD sections 8 and 11; CONTRACTS.md section 19).
// Anybody can call it without signing in. It takes the token from the POST body (D-63), reduces it to its digest
// (D-64) and asks get_invitation_status(). The database decides; this file adds nothing to the answer. The token never
// reaches the database, a log or an address. Everything outside is in Deps, so the tests need no network.

/** Everything outside the function. */
export interface Deps {
  env: (name: string) => string | undefined;
  fetch: typeof fetch;
  nowMs: () => number;
  requestId: () => string;
  log: (line: string) => void;
  /** Only a test sets it. */
  bodyTimeoutMs?: number;
  /** Only a test sets it. */
  rpcTimeoutMs?: number;
}

/** The setting with the one origin whose pages may read an answer: the address of the page. */
export const ORIGIN_SETTING = "PORTA_GUEST_ORIGIN";
/** Far more than a body with a real token needs (43 characters). */
export const MAX_BODY_BYTES = 2048;
/** Together less than the 10 seconds after which the page gives up (PRD section 8, rule 8). */
const BODY_TIMEOUT_MS = 3000;
const RPC_TIMEOUT_MS = 5000;

const STATES = new Set([
  "READY",
  "NOT_STARTED",
  "OUTSIDE_HOURS",
  "SUSPENDED",
  "GATE_INACTIVE",
  "CANCELLED",
  "EXPIRED",
  "EXHAUSTED",
  "INVALID_LINK",
]);

/** Answers one request. */
export async function handle(req: Request, deps: Deps): Promise<Response> {
  const started = deps.nowMs();
  const id = deps.requestId();
  const allowed = pageOrigin(deps.env(ORIGIN_SETTING));
  const cors = corsHeaders(req, allowed);
  const answer = (outcome: string, status: number, body?: unknown) => {
    // The only log line: a random ID, the outcome and the duration, and a mark when no page can read the answer.
    // Never the token, its digest or an address.
    deps.log(JSON.stringify({
      invitation_status: {
        requestId: id,
        outcome,
        ms: deps.nowMs() - started,
        ...(allowed === null ? { originSetting: "unusable" } : {}),
      },
    }));
    const headers = new Headers(cors);
    headers.set("cache-control", "no-store");
    if (status === 405) headers.set("allow", "POST, OPTIONS");
    if (body === undefined) return new Response(null, { status, headers });
    headers.set("content-type", "application/json; charset=utf-8");
    return new Response(JSON.stringify(body), { status, headers });
  };

  if (req.method === "OPTIONS") return answer("preflight", 204);
  if (req.method !== "POST") return answer("bad_method", 405);

  const token = await readToken(
    req,
    deps.bodyTimeoutMs ?? BODY_TIMEOUT_MS,
  );
  if (token === null) {
    return answer("bad_request", 400, { error: { code: "bad-request" } });
  }
  const status = await lookUp(deps, await tokenDigest(token));
  if (status === null) {
    return answer("unavailable", 503, {
      error: { code: "status-unavailable" },
    });
  }
  return answer(status.state, 200, status);
}

/** SHA-256 of the token's text in lower-case hex (D-64), as porta_private.invitation_token_digest() computes it. */
export async function tokenDigest(token: string): Promise<string> {
  const hash = await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(token),
  );
  return Array.from(
    new Uint8Array(hash),
    (byte) => byte.toString(16).padStart(2, "0"),
  ).join("");
}

/** The origin in the setting, also when an address with a path was given; null when there is none. */
function pageOrigin(setting: string | undefined): string | null {
  try {
    const url = new URL(setting ?? "");
    return /^https?:$/.test(url.protocol) ? url.origin : null;
  } catch {
    return null;
  }
}

/** Only the page's own origin may read an answer (D-68). Any other request gets no header that allows it. */
function corsHeaders(
  req: Request,
  allowed: string | null,
): Record<string, string> {
  const headers: Record<string, string> = { vary: "Origin" };
  if (allowed && req.headers.get("origin") === allowed) {
    headers["access-control-allow-origin"] = allowed;
    headers["access-control-allow-methods"] = "POST";
    headers["access-control-allow-headers"] = "content-type";
    headers["access-control-max-age"] = "3600";
  }
  return headers;
}

/**
 * The token of a body `{ "token": "…" }`, or null when the body is something else.
 *
 * A body that is too long is read as an empty token: it gets the same answer as every other wrong link (FD-04.17).
 * A body that does not arrive in time is cut off and is not such an object.
 */
async function readToken(
  req: Request,
  timeoutMs: number,
): Promise<string | null> {
  const chunks: Uint8Array[] = [];
  let size = 0;
  let late = false;
  const reader = req.body?.getReader();
  const timer = setTimeout(() => {
    late = true;
    reader?.cancel().catch(() => {});
  }, timeoutMs);
  try {
    while (reader) {
      const { done, value } = await reader.read();
      if (late) return null;
      if (done) break;
      size += value.length;
      if (size > MAX_BODY_BYTES) {
        reader.cancel().catch(() => {});
        return "";
      }
      chunks.push(value);
    }
    const text = await new Blob(chunks as BlobPart[]).text();
    const token = (JSON.parse(text) as { token?: unknown } | null)?.token;
    return typeof token === "string" ? token : null;
  } catch {
    return null;
  } finally {
    clearTimeout(timer);
  }
}

/** The answer of get_invitation_status(), or null when there is none that can be trusted. */
async function lookUp(
  deps: Deps,
  digest: string,
): Promise<{ state: string } | null> {
  const url = deps.env("SUPABASE_URL");
  const key = serverKey(deps);
  if (!url || !key) return null;
  try {
    const res = await deps.fetch(
      `${url.replace(/\/+$/, "")}/rest/v1/rpc/get_invitation_status`,
      {
        method: "POST",
        headers: { "content-type": "application/json", ...key },
        body: JSON.stringify({ p_token_digest: digest }),
        redirect: "error", // A redirect must not carry the key to another address.
        signal: AbortSignal.timeout(deps.rpcTimeoutMs ?? RPC_TIMEOUT_MS),
      },
    );
    if (!res.ok) {
      await res.body?.cancel();
      return null;
    }
    const status = await res.json() as { state?: unknown } | null;
    return typeof status?.state === "string" && STATES.has(status.state)
      ? status as { state: string }
      : null;
  } catch {
    return null;
  }
}

/** The new secret key goes in `apikey` only, because it is not a JWT; the legacy key also as the bearer (D-69). */
function serverKey(deps: Deps): Record<string, string> | null {
  try {
    const key = JSON.parse(deps.env("SUPABASE_SECRET_KEYS") ?? "{}")?.default;
    if (typeof key === "string" && key !== "") return { apikey: key };
  } catch {
    // Not JSON: the legacy key is tried.
  }
  const legacy = deps.env("SUPABASE_SERVICE_ROLE_KEY");
  return legacy ? { apikey: legacy, authorization: `Bearer ${legacy}` } : null;
}
