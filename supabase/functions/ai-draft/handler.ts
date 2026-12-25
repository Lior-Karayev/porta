// The request handler of ai-draft (CONTRACTS.md section 12, K14; D-75; P-F06.2 F062-1 to F062-7).
// Order: check the request, ai_draft_authorize() with the caller's JWT, the caller's gate names, the provider
// (6 s, no retry), the shared schema, the answer. A used-up daily quota of the provider is also reported to the
// database (1.5 s, section 11.5). Everything outside is in Deps, so the tests need no network.
import {
  authorize,
  listGateNames,
  reportProviderExhausted,
} from "./postgrest.ts";
import { buildPrompt } from "./prompt.ts";
import { chooseProvider } from "./providers.ts";
import { MAX_BODY_BYTES, parseRequest } from "./request.ts";
import { isValidDraft } from "./schema.ts";
import {
  type Code,
  DAILY_QUOTA,
  type Deps,
  PROVIDER_TIMEOUT_MS,
  ProviderError,
  STATUS,
} from "./types.ts";

const HEADERS = {
  "content-type": "application/json; charset=utf-8",
  "cache-control": "no-store",
};

function json(status: number, body: unknown): Response {
  return new Response(JSON.stringify(body), { status, headers: HEADERS });
}

function refusal(code: Code): Response {
  return json(STATUS[code], { error: { code } });
}

export async function handle(req: Request, deps: Deps): Promise<Response> {
  const started = deps.nowMs();
  const id = deps.requestId();
  const done = (outcome: string, res: Response): Response => {
    // The only log line: a request id, the outcome and the duration. No text, answer, user, token, IP or key.
    deps.log(
      JSON.stringify({
        ai_draft: { requestId: id, outcome, ms: deps.nowMs() - started },
      }),
    );
    return res;
  };

  if (req.method !== "POST") {
    return done(
      "bad_method",
      new Response(null, { status: 405, headers: { allow: "POST" } }),
    );
  }

  const authorization = req.headers.get("authorization");
  if (!authorization || !/^Bearer\s+\S+$/i.test(authorization)) {
    return done(
      "refused:permission-not-allowed",
      refusal("permission-not-allowed"),
    );
  }

  // Read at most MAX_BODY_BYTES (+1 to see an overflow) before anything else happens.
  const raw = await readCapped(req);
  const request = raw === null ? null : parseRequest(raw);
  if (!request) {
    return done(
      "bad_request",
      json(400, { error: { code: "AI_UNAVAILABLE" } }),
    );
  }

  const refused = await authorize(deps, authorization);
  if (refused) return done(`refused:${refused}`, refusal(refused));

  let gateNames: string[];
  try {
    gateNames = await listGateNames(deps, authorization);
  } catch {
    return done("gates_failed", refusal("AI_UNAVAILABLE"));
  }

  const prompt = buildPrompt(request, gateNames);
  const timeoutMs = deps.providerTimeoutMs ?? PROVIDER_TIMEOUT_MS;
  let answer: string;
  try {
    answer = await chooseProvider(deps)(prompt, AbortSignal.timeout(timeoutMs));
  } catch (e) {
    const kind = e instanceof ProviderError ? e.kind : "";
    let outcome = kind === "no_key" ? "no_key" : "provider_failed";
    if (kind === DAILY_QUOTA) {
      outcome = await reportProviderExhausted(deps, authorization)
        ? "provider_exhausted"
        : "report_failed";
    }
    return done(outcome, refusal("AI_UNAVAILABLE"));
  }

  let draft: unknown;
  try {
    draft = JSON.parse(answer);
  } catch {
    return done("invalid_answer", refusal("AI_UNAVAILABLE"));
  }
  if (!isValidDraft(draft)) {
    return done("invalid_answer", refusal("AI_UNAVAILABLE"));
  }

  const understood = (draft as { understood?: unknown }).understood !== false;
  return done(understood ? "ok" : "not_understood", json(200, { draft }));
}

async function readCapped(req: Request): Promise<string | null> {
  if (!req.body) return null;
  const reader = req.body.getReader();
  const chunks: Uint8Array[] = [];
  let size = 0;
  for (;;) {
    const { done, value } = await reader.read();
    if (done) break;
    size += value.length;
    if (size > MAX_BODY_BYTES) {
      await reader.cancel();
      return null;
    }
    chunks.push(value);
  }
  const all = new Uint8Array(size);
  let at = 0;
  for (const c of chunks) {
    all.set(c, at);
    at += c.length;
  }
  try {
    return new TextDecoder("utf-8", { fatal: true }).decode(all);
  } catch {
    return null;
  }
}
