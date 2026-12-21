// The shared draft schema (test/fixtures/ai_draft_schema.json, CONTRACTS.md section 10, #110) and a validator for exactly
// the keyword subset it uses, so the function and the Dart tests read one file and cannot drift. Pure.
// A copy of the fixture sits next to this file because a deployed function bundles only its own folder; a test fails
// when the two differ.
import schema from "./ai_draft_schema.json" with { type: "json" };

export type Schema = Record<string, unknown>;
export const draftSchema: Schema = schema as Schema;

const ANNOTATIONS = new Set([
  "$schema",
  "$id",
  "$comment",
  "title",
  "description",
]);
const KEYWORDS = new Set([
  "type",
  "properties",
  "additionalProperties",
  "required",
  "enum",
  "const",
  "pattern",
  "minimum",
  "maximum",
  "minLength",
  "maxLength",
  "items",
  "minItems",
  "maxItems",
  "uniqueItems",
  "anyOf",
]);

function codePoints(s: string): number {
  let n = 0;
  for (const _ of s) n++;
  return n;
}

function typeOk(type: string, v: unknown): boolean {
  switch (type) {
    case "object":
      return v !== null && typeof v === "object" && !Array.isArray(v);
    case "array":
      return Array.isArray(v);
    case "string":
      return typeof v === "string";
    case "boolean":
      return typeof v === "boolean";
    case "integer":
      return typeof v === "number" && Number.isInteger(v);
    case "number":
      return typeof v === "number" && Number.isFinite(v);
    default:
      return false;
  }
}

/** Problems of `value` against `s` (empty = valid). An unknown keyword is a problem: the subset is a contract. */
export function validate(s: Schema, value: unknown, path = "$"): string[] {
  const out: string[] = [];
  for (const k of Object.keys(s)) {
    if (!KEYWORDS.has(k) && !ANNOTATIONS.has(k)) {
      out.push(`${path}: unsupported keyword ${k}`);
    }
  }
  if (typeof s.type === "string" && !typeOk(s.type, value)) {
    return [...out, `${path}: expected ${s.type}`];
  }
  if ("const" in s && JSON.stringify(value) !== JSON.stringify(s.const)) {
    out.push(`${path}: const`);
  }
  if (
    Array.isArray(s.enum) &&
    !s.enum.some((e) => JSON.stringify(e) === JSON.stringify(value))
  ) out.push(`${path}: enum`);
  if (typeof value === "string") {
    if (
      typeof s.pattern === "string" && !new RegExp(s.pattern, "u").test(value)
    ) out.push(`${path}: pattern`);
    if (typeof s.minLength === "number" && codePoints(value) < s.minLength) {
      out.push(`${path}: minLength`);
    }
    if (typeof s.maxLength === "number" && codePoints(value) > s.maxLength) {
      out.push(`${path}: maxLength`);
    }
  }
  if (typeof value === "number") {
    if (typeof s.minimum === "number" && value < s.minimum) {
      out.push(`${path}: minimum`);
    }
    if (typeof s.maximum === "number" && value > s.maximum) {
      out.push(`${path}: maximum`);
    }
  }
  if (Array.isArray(value)) {
    if (typeof s.minItems === "number" && value.length < s.minItems) {
      out.push(`${path}: minItems`);
    }
    if (typeof s.maxItems === "number" && value.length > s.maxItems) {
      out.push(`${path}: maxItems`);
    }
    if (
      s.uniqueItems === true &&
      new Set(value.map((v) => JSON.stringify(v))).size !== value.length
    ) out.push(`${path}: uniqueItems`);
    if (s.items && typeof s.items === "object") {
      value.forEach((v, i) =>
        out.push(...validate(s.items as Schema, v, `${path}[${i}]`))
      );
    }
  }
  if (value !== null && typeof value === "object" && !Array.isArray(value)) {
    const obj = value as Record<string, unknown>;
    const props = (s.properties ?? {}) as Record<string, Schema>;
    if (Array.isArray(s.required)) {
      for (const r of s.required as string[]) {
        if (!(r in obj)) out.push(`${path}: required ${r}`);
      }
    }
    for (const [k, v] of Object.entries(obj)) {
      if (k in props) out.push(...validate(props[k], v, `${path}.${k}`));
      else if (s.additionalProperties === false) {
        out.push(`${path}: unknown key ${k}`);
      }
    }
  }
  if (
    Array.isArray(s.anyOf) &&
    !(s.anyOf as Schema[]).some((sub) =>
      validate(sub, value, path).length === 0
    )
  ) out.push(`${path}: anyOf`);
  return out;
}

export function isValidDraft(value: unknown): boolean {
  return validate(draftSchema, value).length === 0;
}

/**
 * The subset Gemini's responseSchema takes (OpenAPI style, upper-case types): no pattern, additionalProperties,
 * uniqueItems, anyOf, const or string lengths. The shared file stays the validator.
 */
export function toGeminiSchema(s: Schema = draftSchema): Schema {
  const out: Schema = {};
  if (typeof s.type === "string") out.type = s.type.toUpperCase();
  if (typeof s.description === "string") out.description = s.description;
  if (Array.isArray(s.enum)) out.enum = s.enum;
  if (typeof s.minimum === "number") out.minimum = s.minimum;
  if (typeof s.maximum === "number") out.maximum = s.maximum;
  if (typeof s.minItems === "number") out.minItems = s.minItems;
  if (typeof s.maxItems === "number") out.maxItems = s.maxItems;
  if (s.properties && typeof s.properties === "object") {
    out.properties = Object.fromEntries(
      Object.entries(s.properties as Record<string, Schema>).map((
        [k, v],
      ) => [k, toGeminiSchema(v)]),
    );
  }
  if (s.items && typeof s.items === "object") {
    out.items = toGeminiSchema(s.items as Schema);
  }
  return out;
}
