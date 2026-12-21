### Replaying a fixed evaluation set against a scorer (G8)

| Field | Value |
|---|---|
| File | `test/fixtures/ai_draft_eval.json`, `test/helpers/draft_eval.dart`, `test/features/ai_draft/domain/ai_draft_eval_test.dart` |
| Class / method | `scoreAnswer`, `scoreRun`, `EvalReport.g8a`, `EvalReport.g8b` |
| Explanation | An evaluation set is a fixed list of inputs with the answers a good system should give. A scorer compares real answers with them and reports a percentage, so "is the AI good enough" has a number. |
| Why it is used here | G8 asks for at least 80 percent correct fields and zero permissions outside the limits on 20 sentences, including injection attempts. |
| How it works in Porta | CI scores a perfect answer (100 percent) and hostile answers (0 violations after the sanitiser) without calling Gemini. Lior's real run feeds the model answers to the same scorer. |
| Possible exam question | Why is the answer scored after `sanitizeDraft`, not before? |
