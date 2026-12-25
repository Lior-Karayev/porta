// The database calls of ai-draft, over PostgREST with the CALLER's JWT and the project's publishable key
// (CONTRACTS.md section 12). Never the service-role key, never a porta_private object.
import {
  type Code,
  type Deps,
  REPORT_TIMEOUT_MS,
  RPC_CODES,
  RPC_TIMEOUT_MS,
} from "./types.ts";

export class RpcFailure extends Error {}

async function rpc(
  deps: Pick<Deps, "env" | "fetch">,
  name: string,
  authorization: string,
  timeoutMs = RPC_TIMEOUT_MS,
): Promise<Response> {
  const url = deps.env("SUPABASE_URL");
  const key = deps.env("SUPABASE_ANON_KEY") ??
    deps.env("SUPABASE_PUBLISHABLE_KEY");
  if (!url || !key) throw new RpcFailure("not configured");
  try {
    return await deps.fetch(`${url.replace(/\/+$/, "")}/rest/v1/rpc/${name}`, {
      method: "POST",
      headers: {
        "content-type": "application/json",
        apikey: key,
        authorization,
      },
      body: "{}",
      signal: AbortSignal.timeout(timeoutMs),
    });
  } catch {
    throw new RpcFailure("network");
  }
}

/**
 * ai_draft_authorize(): null when one unit was consumed; a registry code when the RPC refused (P0001, message = code);
 * "AI_UNAVAILABLE" for every other failure (no unit is assumed consumed, none is refunded).
 */
export async function authorize(
  deps: Pick<Deps, "env" | "fetch">,
  authorization: string,
): Promise<Code | null> {
  let res: Response;
  try {
    res = await rpc(deps, "ai_draft_authorize", authorization);
  } catch {
    return "AI_UNAVAILABLE";
  }
  if (res.ok) {
    await res.body?.cancel();
    return null;
  }
  try {
    const body = await res.json() as { code?: unknown; message?: unknown };
    if (
      body.code === "P0001" && typeof body.message === "string" &&
      RPC_CODES.has(body.message)
    ) return body.message as Code;
  } catch {
    // not JSON: falls through
  }
  return "AI_UNAVAILABLE";
}

/** The active gate names of the caller's own community (list_active_gates()); throws RpcFailure on any failure. */
export async function listGateNames(
  deps: Pick<Deps, "env" | "fetch">,
  authorization: string,
): Promise<string[]> {
  const res = await rpc(deps, "list_active_gates", authorization);
  if (!res.ok) {
    await res.body?.cancel();
    throw new RpcFailure("status");
  }
  let rows: unknown;
  try {
    rows = await res.json();
  } catch {
    throw new RpcFailure("body");
  }
  if (!Array.isArray(rows)) throw new RpcFailure("shape");
  const names: string[] = [];
  for (const r of rows) {
    const n = (r as { name?: unknown })?.name;
    if (
      typeof n === "string" && n.trim() !== "" && [...n].length <= 100 &&
      !names.includes(n.trim())
    ) names.push(n.trim());
  }
  return names.slice(0, 50);
}

/**
 * ai_note_provider_exhausted() (CONTRACTS.md section 11.5): tells the database that the provider's daily quota is used
 * up. True when the call was answered 2xx. It never throws: the resident's answer does not depend on it.
 */
export async function reportProviderExhausted(
  deps: Pick<Deps, "env" | "fetch">,
  authorization: string,
): Promise<boolean> {
  try {
    const res = await rpc(
      deps,
      "ai_note_provider_exhausted",
      authorization,
      REPORT_TIMEOUT_MS,
    );
    await res.body?.cancel();
    return res.ok;
  } catch {
    return false;
  }
}
