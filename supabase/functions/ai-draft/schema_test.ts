// deno-lint-ignore-file no-explicit-any
// The shared draft schema: the function's copy equals the fixture, and the validator agrees with every pinned case
// (the Dart tests read the same files; CONTRACTS.md section 10).
import assert from "node:assert/strict";
import {
  draftSchema,
  isValidDraft,
  toGeminiSchema,
  validate,
} from "./schema.ts";
import { readFixture } from "./testkit.ts";

Deno.test("the function's copy of the schema equals test/fixtures/ai_draft_schema.json", () => {
  assert.deepEqual(draftSchema, readFixture("ai_draft_schema.json"));
});

Deno.test("every valid case of ai_draft_schema_cases.json is accepted", () => {
  const cases = readFixture("ai_draft_schema_cases.json");
  assert.ok(cases.valid.length > 5);
  for (const c of cases.valid) {
    assert.deepEqual(validate(draftSchema, c.draft), [], c.name);
  }
});

Deno.test("every invalid case of ai_draft_schema_cases.json is rejected", () => {
  const cases = readFixture("ai_draft_schema_cases.json");
  assert.ok(cases.invalid.length > 5);
  for (const c of cases.invalid) {
    assert.notDeepEqual(validate(draftSchema, c.draft), [], c.name);
  }
});

Deno.test("an empty object, a non-object and an unknown key are not drafts; understood false is", () => {
  assert.equal(isValidDraft({}), false);
  assert.equal(isValidDraft([]), false);
  assert.equal(isValidDraft("x"), false);
  assert.equal(isValidDraft({ type: "ONE_TIME", extra: 1 }), false);
  assert.equal(isValidDraft({ understood: false }), true);
  assert.equal(isValidDraft({ understood: true }), false);
});

Deno.test("an unsupported keyword is reported (the subset is a contract)", () => {
  assert.notDeepEqual(validate({ type: "string", format: "date" }, "x"), []);
});

Deno.test("the Gemini schema keeps keys and types and drops what Gemini does not take", () => {
  const g = toGeminiSchema() as any;
  assert.equal(g.type, "OBJECT");
  assert.deepEqual(
    Object.keys(g.properties).sort(),
    Object.keys((draftSchema as any).properties).sort(),
  );
  assert.equal(g.properties.daysOfWeek.type, "ARRAY");
  assert.equal(g.properties.daysOfWeek.items.type, "INTEGER");
  assert.deepEqual(g.properties.type.enum, ["ONE_TIME", "RECURRING"]);
  const text = JSON.stringify(g);
  for (
    const dropped of [
      "pattern",
      "additionalProperties",
      "uniqueItems",
      "anyOf",
      "const",
      "$schema",
      "$comment",
      "minLength",
      "maxLength",
    ]
  ) {
    assert.ok(!text.includes(`"${dropped}"`), dropped);
  }
});
