// What the page does, without the browser's page: tests run it alone (test/guest_page/logic.test.mjs).

/** After this time without an answer the page says that it could not check (PRD section 8, rule 8). */
export const ANSWER_TIMEOUT_MS = 10_000;
/** A timer above about 24.8 days fires at once, so a long wait is made of steps (FD-04.15). */
export const MAX_TIMER_MS = 3_600_000;
/** The least time between two checks that the page makes by itself. */
const MIN_TIMER_MS = 1_000;

const UNAVAILABLE = {
  kind: "unavailable",
  messageKey: "guest.statusUnavailable",
  actionKey: "action.tryAgain",
};
const INVALID = { kind: "invalid", messageKey: "guest.invalidLink" };

const STATES = new Map(Object.entries({
  READY: ["ready", "guest.ready"],
  NOT_STARTED: ["recoverable", "guest.notStarted"],
  OUTSIDE_HOURS: ["recoverable", "guest.outsideHours"],
  SUSPENDED: ["recoverable", "guest.notActive"],
  GATE_INACTIVE: ["recoverable", "guest.gateUnavailable"],
  CANCELLED: ["final", "guest.cancelled"],
  EXPIRED: ["final", "guest.expired"],
  EXHAUSTED: ["final", "guest.exhausted"],
}));

/** The token of a link: the text after `#`, or "" when there is none (FD-04.01). */
export function tokenOf(hash) {
  return hash.replace(/^#/, "").trim();
}

/** Hebrew, unless the browser's first language is another one (PD-F04-15). */
export function languageOf(languages) {
  const first = languages?.[0];
  return !first || /^he(-|$)/i.test(first) ? "he" : "en";
}

const isInstant = (value) =>
  typeof value === "string" && !Number.isNaN(Date.parse(value));

/**
 * What to show for an [answer] of invitation-status. Anything that is not a complete answer is "could not check":
 * the page never guesses.
 */
export function viewOf(answer) {
  if (answer?.state === "INVALID_LINK") return INVALID;
  const known = STATES.get(answer?.state);
  if (
    !known || !isInstant(answer.serverTime) ||
    typeof answer.guestName !== "string" ||
    typeof answer.communityName !== "string" ||
    typeof answer.gate?.name !== "string" || !isTimeZone(answer.timeZone) ||
    !Number.isInteger(answer.remainingOpenings)
  ) return UNAVAILABLE;

  const [kind, messageKey] = known;
  const waits = answer.state === "NOT_STARTED" ||
    answer.state === "OUTSIDE_HOURS";
  if (
    waits &&
    !(isInstant(answer.nextWindowStart) && isInstant(answer.nextWindowEnd))
  ) return UNAVAILABLE;
  const hasPeriod = isInstant(answer.validFrom) && isInstant(answer.validUntil);
  // The next moment at which this state ends by itself: the start, or the end of a period that is running.
  const nextChange = waits
    ? answer.nextWindowStart
    : kind === "ready" && hasPeriod
    ? answer.validUntil
    : undefined;
  return {
    kind,
    messageKey,
    actionKey: kind === "recoverable" ? "action.checkAgain" : undefined,
    guestName: answer.guestName,
    communityName: answer.communityName,
    gateName: answer.gate.name,
    timeZone: answer.timeZone,
    from: hasPeriod ? answer.validFrom : undefined,
    until: hasPeriod ? answer.validUntil : undefined,
    openings: kind === "final" ? undefined : answer.remainingOpenings,
    start: waits ? answer.nextWindowStart : undefined,
    end: waits ? answer.nextWindowEnd : undefined,
    // By the server's clock: the phone's own may be wrong (NFR-12).
    waitMs: nextChange
      ? Date.parse(nextChange) - Date.parse(answer.serverTime)
      : undefined,
  };
}

function isTimeZone(value) {
  if (typeof value !== "string") return false;
  try {
    new Intl.DateTimeFormat("en", { timeZone: value });
    return true;
  } catch {
    return false;
  }
}

/** An instant as `ddd dd/MM HH:mm` in [timeZone], 24-hour (NFR-17): the weekday, and the numbers apart from it. */
export function formatInstant(iso, timeZone, language) {
  const parts = Object.fromEntries(
    new Intl.DateTimeFormat(language === "he" ? "he-IL" : "en-GB", {
      timeZone,
      weekday: "short",
      day: "2-digit",
      month: "2-digit",
      hour: "2-digit",
      minute: "2-digit",
      hourCycle: "h23",
    }).formatToParts(new Date(iso)).map((p) => [p.type, p.value]),
  );
  return {
    weekday: parts.weekday,
    numbers: `${parts.day}/${parts.month} ${parts.hour}:${parts.minute}`,
  };
}

/** Asks the Edge Function. Returns its answer, or null for every kind of failure. */
export async function askStatus(token, { statusUrl, fetch, timeoutMs = ANSWER_TIMEOUT_MS }) {
  if (!statusUrl) return null;
  const limit = new AbortController(); // AbortSignal.timeout() is missing in older browsers.
  const timer = setTimeout(() => limit.abort(), timeoutMs);
  try {
    const response = await fetch(statusUrl, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({ token }),
      cache: "no-store",
      credentials: "omit",
      redirect: "error",
      referrerPolicy: "no-referrer",
      signal: limit.signal,
    });
    return response.ok ? await response.json() : null;
  } catch {
    return null;
  } finally {
    clearTimeout(timer);
  }
}

/**
 * Keeps the page up to date for one link at a time.
 *
 * [ask] gets the token and returns an answer or null; [show] draws a view; [timers] has `set`, `clear` and `now`
 * (a clock that never jumps).
 */
export function createPage({ ask, show, timers }) {
  let token = "";
  let call = 0;
  let timer;

  /** Waits for the next change, in steps, and then asks again. */
  function waitUntil(deadline) {
    const left = deadline - timers.now();
    timer = timers.set(
      () => left > MAX_TIMER_MS ? waitUntil(deadline) : check(),
      Math.min(Math.max(left, MIN_TIMER_MS), MAX_TIMER_MS),
    );
  }

  /**
   * Asks for the current state. Nothing older stays on the screen meanwhile. A question that is still running is
   * replaced: a phone may have stopped the tab in the middle of it, and its answer may be from long ago.
   */
  async function check() {
    timers.clear(timer);
    const mine = ++call;
    if (token === "") return show(INVALID); // No request at all (AC-08.37).
    show({ kind: "loading" });
    const view = viewOf(await ask(token));
    if (mine !== call) return; // Another question replaced this one.
    show(view);
    // Counted from the answer, which is a moment after the server's decision: rather a little late than early.
    if (view.waitMs !== undefined) waitUntil(timers.now() + view.waitMs);
  }

  return {
    check,
    /** Shows the link with [newToken]. */
    open(newToken) {
      token = newToken;
      return check();
    },
  };
}
