// The decisions of the guest page, with a fake clock and stubbed answers (P-F04.2, #59). No browser and no network.
import assert from "node:assert/strict";
import { test } from "node:test";

import {
  askStatus,
  createPage,
  formatInstant,
  languageOf,
  MAX_TIMER_MS,
  tokenOf,
  viewOf,
} from "../../web/guest/logic.js";
import { answer, NOT_STARTED, READY } from "./answers.mjs";

const HOUR = 3_600_000;

test("AC-08.31 a valid invitation shows its details", () => {
  const view = viewOf(READY);
  assert.equal(view.kind, "ready");
  assert.equal(view.messageKey, "guest.ready");
  assert.deepEqual(
    [view.guestName, view.communityName, view.gateName, view.openings],
    ["Noa", "Porta Demo", "Main gate", 2],
  );
  assert.equal(view.actionKey, undefined);
});

test("each state has its own text and group (epic PRD section 8.2)", () => {
  const expected = {
    SUSPENDED: ["recoverable", "guest.notActive"],
    GATE_INACTIVE: ["recoverable", "guest.gateUnavailable"],
    CANCELLED: ["final", "guest.cancelled"],
    EXPIRED: ["final", "guest.expired"],
    EXHAUSTED: ["final", "guest.exhausted"],
  };
  for (const [state, [kind, messageKey]] of Object.entries(expected)) {
    const view = viewOf(answer({ state }));
    assert.deepEqual([view.kind, view.messageKey], [kind, messageKey]);
    assert.equal(view.actionKey, kind === "final" ? undefined : "action.checkAgain");
    assert.equal(view.openings, kind === "final" ? undefined : 2);
  }
});

test("AC-08.17 OUTSIDE_HOURS shows the next window", () => {
  const view = viewOf(answer({
    state: "OUTSIDE_HOURS",
    validFrom: undefined,
    validUntil: undefined,
    nextWindowStart: "2027-01-12T06:00:00Z",
    nextWindowEnd: "2027-01-12T10:00:00Z",
  }));
  assert.equal(view.messageKey, "guest.outsideHours");
  assert.equal(view.start, "2027-01-12T06:00:00Z");
});

test("INVALID_LINK shows nothing else, whatever comes with it", () => {
  assert.deepEqual(viewOf(answer({ state: "INVALID_LINK" })), {
    kind: "invalid",
    messageKey: "guest.invalidLink",
  });
});

test("AC-08.35 an incomplete or unknown answer is 'could not check'", () => {
  for (
    const bad of [
      null,
      undefined,
      "READY",
      {},
      { state: "READY" },
      answer({ state: "OPEN" }),
      answer({ state: "toString" }),
      answer({ guestName: undefined }),
      answer({ gate: null }),
      answer({ timeZone: "Mars/Base" }),
      answer({ remainingOpenings: "2" }),
      answer({ serverTime: "now" }),
      answer({ state: "NOT_STARTED" }),
    ]
  ) assert.equal(viewOf(bad).messageKey, "guest.statusUnavailable");
});

test("AC-08.29 the language of the page", () => {
  for (const he of [["he"], ["he-IL", "en"], ["HE"], [], undefined, [""]]) {
    assert.equal(languageOf(he), "he");
  }
  for (const en of [["en-US", "he"], ["fr"], ["hex"]]) {
    assert.equal(languageOf(en), "en");
  }
});

test("AC-08.29 times are ddd dd/MM HH:mm in the community's zone", () => {
  const at = (iso, language) => formatInstant(iso, "Asia/Jerusalem", language);
  assert.deepEqual(at("2027-01-05T06:05:00Z", "en"), {
    weekday: "Tue",
    numbers: "05/01 08:05",
  });
  assert.equal(at("2027-01-05T06:05:00Z", "he").numbers, "05/01 08:05");
  assert.match(at("2027-01-05T06:05:00Z", "he").weekday, /ג/);
  assert.equal(at("2027-01-05T22:00:00Z", "en").numbers, "06/01 00:00");
});

test("the token is the text after #", () => {
  assert.equal(tokenOf("#abc-_"), "abc-_");
  assert.equal(tokenOf("#"), "");
  assert.equal(tokenOf(""), "");
});

test("AC-08.12 the token is only in the body of the request", async () => {
  const calls = [];
  const fetch = async (...args) => {
    calls.push(args);
    return Response.json(READY);
  };
  assert.deepEqual(await askStatus("secret", { statusUrl: "https://f.example/s", fetch }), READY);
  const [url, init] = calls[0];
  assert.equal(url, "https://f.example/s");
  assert.equal(init.method, "POST");
  assert.equal(init.body, '{"token":"secret"}');
  assert.equal(init.referrerPolicy, "no-referrer");
  assert.equal(init.credentials, "omit");
  assert.ok(!JSON.stringify(init.headers).includes("secret"));
});

test("AC-08.35 errors, no connection and a late answer are no answer", async () => {
  const ask = (fetch, more) => askStatus("t", { statusUrl: "https://f.example/s", fetch, ...more });
  const never = (_, { signal }) =>
    new Promise((_, reject) => signal.addEventListener("abort", () => reject(signal.reason)));
  assert.equal(await ask(async () => new Response("{}", { status: 503 })), null);
  assert.equal(await ask(async () => Response.json({}, { status: 400 })), null);
  assert.equal(await ask(async () => new Response("<html>")), null);
  assert.equal(await ask(async () => { throw new TypeError("offline"); }), null);
  assert.equal(await ask(never, { timeoutMs: 20 }), null);
  assert.equal(await askStatus("t", { statusUrl: "", fetch: never }), null);
});

/** A page whose clock and answers the test controls. */
function rig() {
  let now = 0;
  let ids = 0;
  const pending = new Map();
  const r = {
    shown: [],
    asked: [],
    answers: [],
    timers: pending,
    /** Moves the clock and runs what is due, in order. */
    async advance(ms) {
      const end = now + ms;
      for (;;) {
        const next = [...pending].filter(([, t]) => t.at <= end)
          .sort((a, b) => a[1].at - b[1].at)[0];
        if (!next) break;
        pending.delete(next[0]);
        now = next[1].at;
        next[1].run();
        await settle();
      }
      now = end;
    },
  };
  r.page = createPage({
    ask: async (token) => {
      r.asked.push(token);
      return await r.answers.shift();
    },
    show: (view) => r.shown.push(view.messageKey ?? view.kind),
    timers: {
      set: (run, ms) => {
        pending.set(++ids, { run, at: now + ms, ms });
        return ids;
      },
      clear: (id) => pending.delete(id),
      now: () => now,
    },
  });
  return r;
}
const settle = () => new Promise((resolve) => setImmediate(resolve));

test("AC-08.37 a link without a fragment asks nothing", async () => {
  const r = rig();
  await r.page.open("");
  assert.deepEqual([r.shown, r.asked], [["guest.invalidLink"], []]);
});

test("AC-08.14 the page asks again by itself at the start", async () => {
  const r = rig();
  r.answers.push(NOT_STARTED(60_000), READY);
  await r.page.open("t");
  await r.advance(59_999);
  assert.equal(r.asked.length, 1);
  await r.advance(1);
  assert.deepEqual(r.shown, ["loading", "guest.notStarted", "loading", "guest.ready"]);
});

test("AC-08.17 OUTSIDE_HOURS asks again by itself at the next window", async () => {
  const r = rig();
  const { nextWindowStart, nextWindowEnd } = NOT_STARTED(HOUR);
  r.answers.push(answer({ state: "OUTSIDE_HOURS", nextWindowStart, nextWindowEnd }), READY);
  await r.page.open("t");
  await r.advance(HOUR - 1);
  assert.equal(r.asked.length, 1);
  await r.advance(1);
  assert.equal(r.shown.at(-1), "guest.ready");
});

test("AC-08.14 a start in 30 days is a chain of short timers", async () => {
  const r = rig();
  r.answers.push(NOT_STARTED(30 * 24 * HOUR), READY);
  await r.page.open("t");
  for (let hour = 1; hour < 30 * 24; hour++) {
    assert.ok([...r.timers.values()].every((t) => t.ms <= MAX_TIMER_MS));
    await r.advance(HOUR);
  }
  assert.equal(r.asked.length, 1);
  await r.advance(HOUR);
  assert.equal(r.asked.length, 2);
});

test("a period that ends while the page is open is checked again", async () => {
  const r = rig();
  r.answers.push(READY, answer({ state: "EXPIRED" }));
  await r.page.open("t");
  await r.advance(2 * HOUR);
  assert.deepEqual(r.shown.slice(-2), ["loading", "guest.expired"]);
  assert.equal(r.timers.size, 0);
});

test("AC-08.35 after a failure no earlier state stays", async () => {
  const r = rig();
  r.answers.push(READY, null);
  await r.page.open("t");
  await r.page.check();
  assert.deepEqual(r.shown, ["loading", "guest.ready", "loading", "guest.statusUnavailable"]);
  assert.equal(r.timers.size, 0);
});

test("an answer that waited while the phone slept is replaced by a new question", async () => {
  const r = rig();
  let answerFirst;
  r.answers.push(new Promise((resolve) => answerFirst = resolve), answer({ state: "CANCELLED" }));
  const first = r.page.open("t");
  const second = r.page.check(); // The tab is visible again.
  answerFirst(READY);
  await Promise.all([first, second]);
  assert.ok(!r.shown.includes("guest.ready"));
  assert.equal(r.shown.at(-1), "guest.cancelled");
  assert.equal(r.timers.size, 0);
});

test("the late answer for an earlier link is dropped", async () => {
  const r = rig();
  let answerFirst;
  r.answers.push(new Promise((resolve) => answerFirst = resolve), answer({ state: "CANCELLED" }));
  const first = r.page.open("one");
  await r.page.open("two");
  answerFirst(READY);
  await first;
  assert.deepEqual(r.asked, ["one", "two"]);
  assert.deepEqual(r.shown, ["loading", "loading", "guest.cancelled"]);
  assert.equal(r.timers.size, 0);
});
