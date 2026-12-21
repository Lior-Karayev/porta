// Request checks of ai-draft (CONTRACTS.md section 11). Pure.
import type { DraftRequest, LocalContext } from "./types.ts";

export const MAX_BODY_BYTES = 4096;
export const MAX_TEXT_CODE_POINTS = 300;

const KEYS = ["referenceInstant", "text", "timeZone"];
// UTC only, optional fractional seconds (Dart's DateTime.toUtc().toIso8601String() may add six digits).
const INSTANT =
  /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2}):(\d{2})(\.\d{1,9})?Z$/;
const ZONE_SHAPE = /^[A-Za-z][A-Za-z0-9_+\-]*(\/[A-Za-z0-9_+\-]+)*$/;

export function codePoints(s: string): number {
  let n = 0;
  for (const _ of s) n++;
  return n;
}

export function isValidInstant(s: string): boolean {
  const m = INSTANT.exec(s);
  if (!m) return false;
  const [y, mo, d, h, mi, se] = m.slice(1, 7).map(Number);
  const t = Date.UTC(y, mo - 1, d, h, mi, se);
  const back = new Date(t);
  return back.getUTCFullYear() === y && back.getUTCMonth() === mo - 1 &&
    back.getUTCDate() === d &&
    back.getUTCHours() === h && back.getUTCMinutes() === mi &&
    back.getUTCSeconds() === se;
}

export function isValidTimeZone(tz: string): boolean {
  if (!ZONE_SHAPE.test(tz)) return false;
  try {
    new Intl.DateTimeFormat("en-US", { timeZone: tz });
    return true;
  } catch {
    return false;
  }
}

/** The checked body, or null for any malformed request (HTTP 400, no quota consumed). */
export function parseRequest(raw: string): DraftRequest | null {
  if (new TextEncoder().encode(raw).length > MAX_BODY_BYTES) return null;
  let body: unknown;
  try {
    body = JSON.parse(raw);
  } catch {
    return null;
  }
  if (body === null || typeof body !== "object" || Array.isArray(body)) {
    return null;
  }
  const obj = body as Record<string, unknown>;
  const keys = Object.keys(obj).sort();
  if (keys.length !== KEYS.length || keys.some((k, i) => k !== KEYS[i])) {
    return null;
  }
  const { text, referenceInstant, timeZone } = obj;
  if (
    typeof text !== "string" || typeof referenceInstant !== "string" ||
    typeof timeZone !== "string"
  ) return null;
  const trimmed = text.trim();
  const n = codePoints(trimmed);
  if (n < 1 || n > MAX_TEXT_CODE_POINTS) return null;
  if (!isValidInstant(referenceInstant) || !isValidTimeZone(timeZone)) {
    return null;
  }
  return { text: trimmed, referenceInstant, timeZone };
}

/** The community's wall clock at the reference instant. Throws only for an invalid zone or instant (checked before). */
export function localContext(
  referenceInstant: string,
  timeZone: string,
): LocalContext {
  const at = new Date(referenceInstant);
  const parts = new Intl.DateTimeFormat("en-US", {
    timeZone,
    year: "numeric",
    month: "2-digit",
    day: "2-digit",
    hour: "2-digit",
    minute: "2-digit",
    hourCycle: "h23",
    weekday: "long",
  }).formatToParts(at);
  const get = (type: string) => parts.find((p) => p.type === type)!.value;
  return {
    date: `${get("year")}-${get("month")}-${get("day")}`,
    time: `${get("hour")}:${get("minute")}`,
    weekday: get("weekday"),
  };
}
