// deno-lint-ignore-file no-explicit-any
// Helpers of the Deno tests only (not imported by the function).
import type { Deps, Provider } from "./types.ts";

export const FIXTURES = new URL("../../../test/fixtures/", import.meta.url);

export function readFixture(name: string): any {
  return JSON.parse(Deno.readTextFileSync(new URL(name, FIXTURES)));
}

export const ENV: Record<string, string> = {
  SUPABASE_URL: "http://127.0.0.1:54321",
  SUPABASE_ANON_KEY: "sb_publishable_test_key",
  GEMINI_API_KEY: "test-gemini-key-0123456789",
};

export interface Call {
  url: string;
  method: string;
  headers: Record<string, string>;
  body: string;
}

export interface Rig {
  deps: Deps;
  calls: Call[];
  logs: string[];
}

/** A fetch that answers the PostgREST calls (and Gemini, when asked); every call is recorded. */
export function rig(opts: {
  env?: Record<string, string | undefined>;
  authorize?: () => Response;
  gates?: () => Response;
  gemini?: () => Response | Promise<Response>;
  report?: (signal?: AbortSignal | null) => Response | Promise<Response>;
  provider?: Provider;
  providerTimeoutMs?: number;
} = {}): Rig {
  const calls: Call[] = [];
  const logs: string[] = [];
  const env = { ...ENV, ...(opts.env ?? {}) };
  const fakeFetch = (
    input: string | URL | Request,
    init?: RequestInit,
  ): Promise<Response> => {
    const url = String(input);
    const headers: Record<string, string> = {};
    new Headers(init?.headers).forEach((v, k) => headers[k] = v);
    calls.push({
      url,
      method: init?.method ?? "GET",
      headers,
      body: String(init?.body ?? ""),
    });
    if (url.endsWith("/rpc/ai_draft_authorize")) {
      return Promise.resolve(
        (opts.authorize ?? (() => new Response(null, { status: 204 })))(),
      );
    }
    if (url.endsWith("/rpc/list_active_gates")) {
      return Promise.resolve(
        (opts.gates ??
          (() =>
            Response.json([{ id: "1", community_id: "c", name: "Main gate" }, {
              id: "2",
              community_id: "c",
              name: "Garage",
            }])))(),
      );
    }
    if (url.endsWith("/rpc/ai_note_provider_exhausted")) {
      return Promise.resolve(
        (opts.report ?? (() => new Response(null, { status: 204 })))(
          init?.signal,
        ),
      );
    }
    if (url.includes("generativelanguage.googleapis.com")) {
      if (!opts.gemini) throw new Error("unexpected Gemini call");
      return Promise.resolve(opts.gemini());
    }
    throw new Error(`unexpected fetch ${url}`);
  };
  let tick = 1000;
  const deps: Deps = {
    env: (n) => env[n],
    fetch: fakeFetch as typeof fetch,
    nowMs: () => (tick += 5),
    requestId: () => "req-test-1",
    log: (l) => logs.push(l),
    provider: opts.provider,
    providerTimeoutMs: opts.providerTimeoutMs,
  };
  return { deps, calls, logs };
}

export const GOOD_BODY = {
  text: "Dana tomorrow 16:00 to 18:00",
  referenceInstant: "2026-12-13T07:00:00Z",
  timeZone: "Asia/Jerusalem",
};

export function post(
  body: unknown,
  headers: Record<string, string> = { authorization: "Bearer user-jwt" },
): Request {
  return new Request("http://localhost/functions/v1/ai-draft", {
    method: "POST",
    headers: { "content-type": "application/json", ...headers },
    body: typeof body === "string" ? body : JSON.stringify(body),
  });
}

/** The answer a RPC refusal has over PostgREST: HTTP 400, code P0001, message = the registry code. */
export function rpcRefusal(code: string): Response {
  return new Response(
    JSON.stringify({ code: "P0001", message: code, details: null, hint: null }),
    { status: 400, headers: { "content-type": "application/json" } },
  );
}

export function geminiOk(draftJson: string): Response {
  return Response.json({
    candidates: [{
      finishReason: "STOP",
      content: { parts: [{ text: draftJson }] },
    }],
  });
}

/**
 * A 429 of the Gemini API that carries a quota violation. ASSUMED shape (google.rpc.QuotaFailure): Google does not
 * document the body of generateContent's 429; confirm it against a real answer with the hosted key (#111).
 */
export function gemini429(
  quotaId = "GenerateRequestsPerDayPerProjectPerModel-FreeTier",
  type = "type.googleapis.com/google.rpc.QuotaFailure",
): Response {
  return Response.json({
    error: {
      code: 429,
      status: "RESOURCE_EXHAUSTED",
      details: [
        { "@type": "type.googleapis.com/google.rpc.Help" },
        { "@type": type, violations: [{ quotaId }] },
      ],
    },
  }, { status: 429 });
}
