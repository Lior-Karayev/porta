// Shared types of the ai-draft Edge Function (CONTRACTS.md section 12, K14). Pure: no I/O here.

/** The registry codes the function answers with (CONTRACTS.md 7.1 and 10; D-75). */
export type Code =
  | "permission-not-allowed"
  | "AI_QUOTA_USER"
  | "AI_QUOTA_GLOBAL"
  | "AI_DISABLED"
  | "AI_UNAVAILABLE";

/** HTTP status per code (CONTRACTS.md section 12). The app reads error.code, never the status. */
export const STATUS: Record<Code, number> = {
  "permission-not-allowed": 403,
  AI_QUOTA_USER: 429,
  AI_QUOTA_GLOBAL: 429,
  AI_DISABLED: 503,
  AI_UNAVAILABLE: 502,
};

/** The refusals the RPC ai_draft_authorize() can raise (P0001, message = code). */
export const RPC_CODES: ReadonlySet<string> = new Set([
  "permission-not-allowed",
  "AI_DISABLED",
  "AI_QUOTA_USER",
  "AI_QUOTA_GLOBAL",
]);

/** A checked request body. */
export interface DraftRequest {
  text: string;
  referenceInstant: string;
  timeZone: string;
}

/** The local reference of a request: the community's wall clock at referenceInstant. */
export interface LocalContext {
  /** YYYY-MM-DD in the community time zone. */
  date: string;
  /** HH:mm in the community time zone. */
  time: string;
  /** English weekday name of that date. */
  weekday: string;
}

export interface Prompt {
  system: string;
  user: string;
  context: LocalContext;
  gateNames: string[];
}

/** Returns the raw text of the model's answer (a JSON document), or throws a ProviderError. */
export type Provider = (prompt: Prompt, signal: AbortSignal) => Promise<string>;

/** Why a provider call failed. The caller maps every kind to AI_UNAVAILABLE; only DAILY_QUOTA is also reported. */
export class ProviderError extends Error {
  constructor(public readonly kind: string) {
    super(kind);
    this.name = "ProviderError";
  }
}

/** Everything the handler touches outside itself, so tests can replace it. */
export interface Deps {
  env: (name: string) => string | undefined;
  fetch: typeof fetch;
  nowMs: () => number;
  requestId: () => string;
  log: (line: string) => void;
  /** Overrides the provider chosen from the settings (tests). */
  provider?: Provider;
  /** Gemini timeout; 6000 in production (D-75). */
  providerTimeoutMs?: number;
}

export const PROVIDER_TIMEOUT_MS = 6000;
export const RPC_TIMEOUT_MS = 3000;
/** The limit of the report of a used-up daily quota, so it cannot delay the answer for long. */
export const REPORT_TIMEOUT_MS = 1500;
/** The one ProviderError kind the handler acts on: Gemini said that a daily quota is used up. */
export const DAILY_QUOTA = "provider_daily_quota";
