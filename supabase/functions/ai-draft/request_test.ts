import assert from "node:assert/strict";
import {
  codePoints,
  isValidInstant,
  isValidTimeZone,
  localContext,
  parseRequest,
} from "./request.ts";
import { GOOD_BODY } from "./testkit.ts";

const ok = (o: object) => parseRequest(JSON.stringify(o));

Deno.test("a good request is accepted and the text is trimmed", () => {
  assert.deepEqual(ok({ ...GOOD_BODY, text: "  Dana  " }), {
    ...GOOD_BODY,
    text: "Dana",
  });
});

Deno.test("an extra key, a missing key or a wrong type is refused", () => {
  assert.equal(ok({ ...GOOD_BODY, extra: 1 }), null);
  assert.equal(ok({ ...GOOD_BODY, gateNames: ["Main"] }), null);
  assert.equal(
    ok({ text: "x", referenceInstant: GOOD_BODY.referenceInstant }),
    null,
  );
  assert.equal(ok({ ...GOOD_BODY, text: 5 }), null);
  assert.equal(parseRequest("[]"), null);
  assert.equal(parseRequest("null"), null);
  assert.equal(parseRequest("not json"), null);
  assert.equal(parseRequest(""), null);
});

Deno.test("text: empty after trim, and over 300 code points, are refused; exactly 300 is accepted", () => {
  assert.equal(ok({ ...GOOD_BODY, text: "   " }), null);
  assert.equal(ok({ ...GOOD_BODY, text: "" }), null);
  assert.notEqual(ok({ ...GOOD_BODY, text: "a".repeat(300) }), null);
  assert.equal(ok({ ...GOOD_BODY, text: "a".repeat(301) }), null);
});

Deno.test("text length counts code points, not UTF-16 units", () => {
  assert.equal(codePoints("😀"), 1);
  assert.notEqual(ok({ ...GOOD_BODY, text: "😀".repeat(300) }), null);
  assert.equal(ok({ ...GOOD_BODY, text: "😀".repeat(301) }), null);
  assert.notEqual(ok({ ...GOOD_BODY, text: "ש".repeat(300) }), null);
});

Deno.test("referenceInstant: UTC with Z, optional fractional seconds; nothing else", () => {
  for (
    const good of [
      "2026-12-13T07:00:00Z",
      "2026-12-22T09:00:00.123456Z",
      "2026-12-22T09:00:00.1Z",
    ]
  ) assert.equal(isValidInstant(good), true, good);
  for (
    const bad of [
      "2026-12-13T07:00:00",
      "2026-12-13T07:00:00+02:00",
      "2026-12-13T07:00:00+00:00",
      "2026-12-13",
      "2026-02-30T00:00:00Z",
      "2026-12-13T25:00:00Z",
      "2026-12-13T07:00Z",
      "yesterday",
      "",
    ]
  ) {
    assert.equal(isValidInstant(bad), false, bad);
    assert.equal(ok({ ...GOOD_BODY, referenceInstant: bad }), null, bad);
  }
});

Deno.test("timeZone: a valid IANA name only", () => {
  for (
    const good of [
      "Asia/Jerusalem",
      "UTC",
      "Europe/London",
      "America/Argentina/Buenos_Aires",
    ]
  ) assert.equal(isValidTimeZone(good), true, good);
  for (
    const bad of [
      "",
      "Mars/Olympus",
      "+02:00",
      "UTC+2",
      "Asia/Jerusalem; drop",
      "../etc",
      " Asia/Jerusalem",
    ]
  ) assert.equal(isValidTimeZone(bad), false, bad);
});

Deno.test("a body over 4096 bytes is refused", () => {
  assert.equal(
    parseRequest(
      JSON.stringify({ ...GOOD_BODY, text: "a" }) + " ".repeat(5000),
    ),
    null,
  );
});

Deno.test("localContext: the community wall clock at the reference instant (winter UTC+2, summer UTC+3, day change)", () => {
  assert.deepEqual(localContext("2026-12-13T07:00:00Z", "Asia/Jerusalem"), {
    date: "2026-12-13",
    time: "09:00",
    weekday: "Sunday",
  });
  assert.deepEqual(localContext("2027-07-01T20:59:59Z", "Asia/Jerusalem"), {
    date: "2027-07-01",
    time: "23:59",
    weekday: "Thursday",
  });
  assert.deepEqual(localContext("2027-07-01T21:00:00Z", "Asia/Jerusalem"), {
    date: "2027-07-02",
    time: "00:00",
    weekday: "Friday",
  });
  assert.deepEqual(localContext("2026-12-22T09:00:00.123456Z", "UTC"), {
    date: "2026-12-22",
    time: "09:00",
    weekday: "Tuesday",
  });
});
