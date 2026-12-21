### One schema file, two validators, pinned by cases (contract by fixture)

| Field | Value |
|---|---|
| File | `test/fixtures/ai_draft_schema.json`, `ai_draft_schema_cases.json`, `test/helpers/json_schema_subset.dart`, `test/features/ai_draft/domain/ai_draft_schema_contract_test.dart` |
| Class / method | `validateAgainstSchema`, `parseRemoteDraftJson` |
| Explanation | A JSON Schema describes which JSON objects are allowed. When two programs in two languages must agree, they read the same schema file and the same list of valid and invalid examples. |
| Why it is used here | The Edge Function (TypeScript) validates the model answer, and the app (Dart) parses it. If each side had its own idea of the shape, a change on one side would only fail at run time, on the server. |
| How it works in Porta | Both test suites run every case in `ai_draft_schema_cases.json` through their own small validator and must give the same answer; the Dart test also checks that every key of the schema is a key `parseRemoteDraftJson` reads. Ranges such as the number of openings are left out on purpose, because the app sanitiser clears them. |
| Possible exam question | Why does the schema accept `maxOpenings: 1000`, and where is it refused? |
