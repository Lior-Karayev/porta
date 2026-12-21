### Aborting an HTTP request instead of only ignoring the late answer

| Field | Value |
|---|---|
| File | `lib/features/ai_draft/data/remote/proxy_ai_draft_service.dart`, `supabase_ai_draft_function_port.dart` |
| Class / method | `ProxyAiDraftService.requestDraft` (a `Timer` and a `Completer<void>`), `SupabaseAiDraftFunctionPort.call` (`abortSignal`) |
| Explanation | A timeout on a `Future` only stops the program from waiting; the request keeps running on the network. An abort signal tells the HTTP client to cancel the request, so the server sees the connection close. |
| Why it is used here | After 8 seconds the app has already shown the local draft. If the request kept running, the Edge Function would still call Gemini, spend a unit of the daily quota and one free-tier request for an answer nobody reads (review finding PR179-01). |
| How it works in Porta | `requestDraft` starts a timer; when it fires it completes a `Completer`, hands that future to the port as the abort signal, and returns `timeout` through `Future.any` without waiting for the port. The port passes the future to the Supabase `functions.invoke(abortSignal: ...)`. |
| Possible exam question | Why does the adapter return through `Future.any` instead of waiting for the aborted request to throw? |
