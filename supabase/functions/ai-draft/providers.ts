// The two providers of ai-draft: Gemini (the real one) and a fake for tests and the local demo (CONTRACTS.md section 12).
import { OPEN_MARK } from "./prompt.ts";
import { toGeminiSchema } from "./schema.ts";
import {
  type Deps,
  type Prompt,
  type Provider,
  ProviderError,
} from "./types.ts";

export const DEFAULT_GEMINI_MODEL = "gemini-2.5-flash";
const MODEL_NAME = /^[A-Za-z0-9._-]{1,64}$/;
const ENDPOINT = "https://generativelanguage.googleapis.com/v1beta/models/";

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
    if (res.status === 429) throw new ProviderError("provider_429");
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
 * Local and test use only (AI_DRAFT_PROVIDER=fake; a hosted project never sets it): no network, a fixed valid draft
 * for tomorrow 16:00 to 18:00, or the answers a test needs. It never reads the resident's text beyond two switches.
 */
export function fakeProvider(): Provider {
  return (prompt: Prompt): Promise<string> => {
    if (prompt.user.includes(`${OPEN_MARK}\n!understood`)) {
      return Promise.resolve(JSON.stringify({ understood: false }));
    }
    if (prompt.user.includes(`${OPEN_MARK}\n!invalid`)) {
      return Promise.resolve(JSON.stringify({ type: "ONE_TIME", extra: true }));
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
