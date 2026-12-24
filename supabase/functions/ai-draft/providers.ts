// The two providers of ai-draft: Gemini (the real one) and a fake for tests and the local demo (CONTRACTS.md section 12).
import { OPEN_MARK } from "./prompt.ts";
import { toGeminiSchema } from "./schema.ts";
import {
  DAILY_QUOTA,
  type Deps,
  type Prompt,
  type Provider,
  ProviderError,
} from "./types.ts";

export const DEFAULT_GEMINI_MODEL = "gemini-2.5-flash";
const MODEL_NAME = /^[A-Za-z0-9._-]{1,64}$/;
const ENDPOINT = "https://generativelanguage.googleapis.com/v1beta/models/";
const MAX_ERROR_BYTES = 16 * 1024;

/**
 * The Gemini Developer API through REST. The key travels in the x-goog-api-key header, never in a URL, and is never
 * logged. No retry: a retry could not give the unit back (D-75). Every failure is a ProviderError.
 */
export function geminiProvider(deps: Pick<Deps, "env" | "fetch">): Provider {
  return async (prompt: Prompt, signal: AbortSignal): Promise<string> => {
    const key = deps.env("GEMINI_API_KEY");
    if (!key) throw new ProviderError("no_key");
    const model = deps.env("GEMINI_MODEL") || DEFAULT_GEMINI_MODEL;
    if (!MODEL_NAME.test(model)) throw new ProviderError("bad_model");
    let res: Response;
    try {
      res = await deps.fetch(`${ENDPOINT}${model}:generateContent`, {
        method: "POST",
        headers: { "content-type": "application/json", "x-goog-api-key": key },
        body: JSON.stringify({
          systemInstruction: { parts: [{ text: prompt.system }] },
          contents: [{ role: "user", parts: [{ text: prompt.user }] }],
          generationConfig: {
            temperature: 0,
            maxOutputTokens: 600,
            responseMimeType: "application/json",
            responseSchema: toGeminiSchema(),
          },
        }),
        signal,
      });
    } catch (e) {
      throw new ProviderError(
        e instanceof DOMException &&
          (e.name === "TimeoutError" || e.name === "AbortError")
          ? "timeout"
          : "network",
      );
    }
    if (res.status === 429) {
      throw new ProviderError(
        await isDailyQuota(res) ? DAILY_QUOTA : "provider_429",
      );
    }
    if (!res.ok) {
      throw new ProviderError(
        res.status >= 500 ? "provider_5xx" : "provider_4xx",
      );
    }
    let body: unknown;
    try {
      body = await res.json();
    } catch {
      throw new ProviderError("bad_response");
    }
    const b = body as {
      promptFeedback?: { blockReason?: unknown };
      candidates?: {
        finishReason?: string;
        content?: { parts?: { text?: unknown }[] };
      }[];
    };
    if (b?.promptFeedback?.blockReason) throw new ProviderError("blocked");
    const cand = b?.candidates?.[0];
    if (!cand || (cand.finishReason && cand.finishReason !== "STOP")) {
      throw new ProviderError("blocked_or_cut");
    }
    const text = cand.content?.parts?.[0]?.text;
    if (typeof text !== "string" || text.trim() === "") {
      throw new ProviderError("empty");
    }
    return text;
  };
}

/**
 * True only for the 429 that says a daily quota is used up: error.details[] holds a google.rpc.QuotaFailure with a
 * violation whose quotaId contains PerDay (CONTRACTS.md section 12). A body that is unreadable, longer than 16 KB or
 * of another shape is false. The shape is not confirmed against a real answer (#111).
 */
async function isDailyQuota(res: Response): Promise<boolean> {
  try {
    const raw = await readUpTo(res, MAX_ERROR_BYTES);
    if (raw === null) return false;
    const body = JSON.parse(raw) as { error?: { details?: unknown } };
    const details = body?.error?.details;
    return Array.isArray(details) && details.some((d) => {
      const entry = d as { "@type"?: unknown; violations?: unknown };
      const type = entry?.["@type"];
      return typeof type === "string" &&
        type.endsWith("google.rpc.QuotaFailure") &&
        Array.isArray(entry.violations) &&
        entry.violations.some((v) => {
          const id = (v as { quotaId?: unknown })?.quotaId;
          return typeof id === "string" && id.includes("PerDay");
        });
    });
  } catch {
    return false;
  }
}

/** The body as text, or null when there is none or it is longer than max bytes (the rest is not read). */
async function readUpTo(res: Response, max: number): Promise<string | null> {
  if (!res.body) return null;
  const reader = res.body.getReader();
  const decoder = new TextDecoder();
  let text = "";
  let size = 0;
  for (;;) {
    const { done, value } = await reader.read();
    if (done) return text + decoder.decode();
    size += value.length;
    if (size > max) {
      await reader.cancel();
      return null;
    }
    text += decoder.decode(value, { stream: true });
  }
}

/**
 * Local and test use only (AI_DRAFT_PROVIDER=fake; a hosted project never sets it): no network, a fixed valid draft
 * for tomorrow 16:00 to 18:00, or the answers a test needs. It never reads the resident's text beyond three switches.
 */
export function fakeProvider(): Provider {
  return (prompt: Prompt): Promise<string> => {
    if (prompt.user.includes(`${OPEN_MARK}\n!understood`)) {
      return Promise.resolve(JSON.stringify({ understood: false }));
    }
    if (prompt.user.includes(`${OPEN_MARK}\n!invalid`)) {
      return Promise.resolve(JSON.stringify({ type: "ONE_TIME", extra: true }));
    }
    if (prompt.user.includes(`${OPEN_MARK}\n!exhausted`)) {
      return Promise.reject(new ProviderError(DAILY_QUOTA));
    }
    const [y, m, d] = prompt.context.date.split("-").map(Number);
    const next = new Date(Date.UTC(y, m - 1, d + 1)).toISOString().slice(0, 10);
    return Promise.resolve(
      JSON.stringify({
        type: "ONE_TIME",
        guestName: "Guest",
        validFrom: `${next}T16:00`,
        validUntil: `${next}T18:00`,
      }),
    );
  };
}

/** AI_DRAFT_PROVIDER: gemini (default) or fake. Anything else is the real provider. */
export function chooseProvider(deps: Deps): Provider {
  if (deps.provider) return deps.provider;
  return deps.env("AI_DRAFT_PROVIDER") === "fake"
    ? fakeProvider()
    : geminiProvider(deps);
}
