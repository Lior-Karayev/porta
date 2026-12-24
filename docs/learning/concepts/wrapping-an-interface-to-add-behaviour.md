### Decorator: wrap an interface to add one behaviour

| Field | Value |
|---|---|
| File | `lib/features/ai_draft/data/local/ai_availability_memory.dart`, `lib/features/ai_draft/data/remote/refusal_recording_engine.dart` |
| Class / method | `AiAvailabilityMemory.reasonToSkipRemote`, `RefusalRecordingEngine.requestDraft` |
| Explanation | A decorator implements the same interface as the object it holds, passes the call on to it and adds one behaviour before or after. The caller cannot tell the difference. |
| Why it is used here | The app has to remember a refusal and stop asking the server, without changing the draft service, the remote adapter or the data-use notice policy that already work and are tested. |
| How it works in Porta | `RefusalRecordingEngine` wraps the remote engine and notes each refusal after the answer. `AiAvailabilityMemory` wraps the notice policy: that one is asked first, and the memory only adds a reason to skip. It can never allow a request the policy refused. Only the composition root knows the wrappers exist. |
| Possible exam question | Why is a wrapper preferred here over adding the memory inside `ProxyAiDraftService`? |
