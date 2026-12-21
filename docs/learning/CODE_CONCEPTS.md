# Code Concepts Index

A study aid: where each programming concept is **actually used** in Porta's code, and why. It helps every contributor explain the code they wrote and the features they took part in.

**Rules** (`AGENTS.md`, Section 8)

- Add an entry when a concept first appears in merged code, or when a new use shows something different.
- The file path and the class or method must exist. **Never invent code examples or locations.** When code moves, update the entry.
- Do not add abstractions to the code only so that a concept appears here.
- This index supports learning; it does not replace understanding the code.

## Entry template

```markdown
### <Concept name>

| Field | Value |
|---|---|
| File | `lib/…/file.dart` (line or range, optional) |
| Class / method | `ClassName.methodName` |
| Explanation | What the concept is, in two sentences |
| Why it is used here | … |
| How it works in Porta | … (data flow, what calls what) |
| Possible exam question | … |
```

## Concepts to watch for

Placeholders, not entries. Fill them in only when real code uses them.

| Concept | Likely first appearance (planned, not yet written) | Entry |
|---|---|---|
| `async` / `await` and `Future` | API calls from the app (Sprint 1) | [Async and Future](#async-await-future-and-stream); Also used in `DescribeController.createDraft`. |
| Abstract classes and interfaces | Repository / service interfaces between UI and backend, if the team uses them | [Abstract classes and interfaces](#abstract-classes-and-interfaces); Also: *Abstract interface and dependency injection* below (`AiDraftService`). |
| Inheritance and polymorphism | Permission types (one-time vs recurring), if modelled as subclasses | — |
| Dependency injection | Passing services to widgets or state objects, if used | [Dependency injection](#dependency-injection-the-composition-root); Also: *Abstract interface and dependency injection* below. |
| Flutter widgets (stateless / stateful) | First screens (Sprint 1) | — |
| State management | Permission list and form state (Sprint 1–2) | [ChangeNotifier](#changenotifier-state-management) |
| Database operations | Permission and event storage (Sprint 1) | — |
| HTTP requests | Guest page → gate-open endpoint (Sprint 1) | — |
| Error handling | Offline and denial handling (Sprint 1–2) | [Sealed failures](#error-handling-sealed-failures); also *Result types with a `kind`* below |
| Transactions and atomic updates | Gate-open validation and counter (Sprint 1–2) | — |
| Testing and mocking | First unit and backend tests (Sprint 1) | [Fakes](#testing-with-fakes-and-the-adapter-swap-test); [Test doubles and a fake clock](#test-doubles-fakes-and-a-fake-clock); `FakeService` / `FakeRemote` in `test/features/ai_draft/presentation/draft_flow_test.dart` |

## Entries

### Regular-expression parsing

| Field | Value |
|---|---|
| File | `lib/features/ai_draft/data/local/local_rule_based_draft_service.dart` |
| Class / method | `_Parser.parse`, `_Work.take`, the `RegExp` constants such as `_timeRange` and `_countDigits` |
| Explanation | A regular expression (`RegExp`) describes a pattern of text, for example "digits, a colon, digits". `RegExp.allMatches` finds the places in a string where the pattern occurs, and *groups* in brackets give the parts (hours, minutes). |
| Why it is used here | The offline draft engine must read a sentence such as "from 16:00 to 18:00, 2 times" in Hebrew and English without any AI, network or key. A fixed list of patterns is free and gives the same answer every time. |
| How it works in Porta | `_Parser.parse` runs the patterns in a fixed order: count, dates, weekdays, time window, gate, name. Each match is cut out of the working text (`_Work.cut`), so no later pattern reads the same words twice. The pieces become a `Draft`; anything not found stays empty and is flagged "please choose". The result goes through `sanitizeDraft`. |
| Possible exam question | Why does the parser cut each match out of the text? What would go wrong if "14/12" were read by the time pattern as well? |

### Result types with a `kind` (not exceptions)

| Field | Value |
|---|---|
| File | `lib/features/ai_draft/domain/draft_result.dart`, used in `lib/features/ai_draft/presentation/describe_controller.dart` |
| Class / method | `DraftResult` (named constructors `.draft`, `.notUnderstood`, `.unavailable`, `.invalidInput`), `DraftResultKind`, `DescribeController.createDraft` |
| Explanation | A function can report "it did not work" as a *value* instead of throwing an exception. Here the value is a `DraftResult` that carries a `kind` enum, and a `switch` over the enum must cover every case. |
| Why it is used here | Asking for a draft often fails in normal use (nothing understood, engine unavailable). The screen must never crash, and the manual editor must always stay open. |
| How it works in Porta | `AiDraftService.createDraft` never throws. `DescribeController.createDraft` switches over `result.kind`: a draft opens the editor filled, "not understood" and "unavailable" open it blank with the text kept. Note: `DraftResult` is a normal class with a `kind` enum, **not** a Dart `sealed` class; the compiler checks the `switch` over the enum, not over subclasses. Unexpected storage errors, in contrast, are exceptions (`DraftStorageFailure`). |
| Possible exam question | When is a returned result better than a thrown exception? What does the `switch` guarantee when someone adds a new `DraftResultKind`? |

### Form validation

| Field | Value |
|---|---|
| File | `lib/features/ai_draft/presentation/draft_editor_controller.dart` (screen: `draft_editor_screen.dart`) |
| Class / method | `DraftEditorController.errors`, `DraftEditorController.missingFields`, `DraftEditorController.canSave`; the limits in `lib/core/rules/permission_limits.dart` |
| Explanation | Validation checks what the user entered before it is used, and tells them what to fix. |
| Why it is used here | A draft may be saved incomplete (empty fields are only "please choose"), but a value outside the limits (1000 openings) must never be saved. Those are two different rules. |
| How it works in Porta | The controller keeps the values; `errors` computes an inline error per field from `PermissionLimits`; `missingFields` lists empty visible fields. The screen shows both under each field and disables "Save draft" while `errors` is not empty. The same limits are applied by `sanitizeDraft` to engine output, so engine and user cannot break them. These checks give fast feedback only; the backend must repeat them later. |
| Possible exam question | Why is an empty field allowed when saving but a value of 1000 is not? Why must the server validate again? |

### Abstract interface and dependency injection

| Field | Value |
|---|---|
| File | `lib/features/ai_draft/domain/ai_draft_service.dart`, `lib/features/ai_draft/domain/fallback_draft_service.dart`, `lib/app/dependencies.dart` |
| Class / method | `AiDraftService` (abstract interface), `FallbackDraftService`, `LocalRuleBasedDraftService`, `AppDependencies.create`, `DescribeController` |
| Explanation | An interface (`abstract interface class`) lists what a class can do without saying how. Dependency injection means a class receives the objects it needs (through its constructor) instead of creating them. |
| Why it is used here | The real free AI engine is not chosen yet. The screens depend only on `AiDraftService`, so the offline parser can later be put behind or in front of an AI engine without changing any screen. |
| How it works in Porta | `AppDependencies.create` (the only place that names implementations) builds `FallbackDraftService(local: LocalRuleBasedDraftService(), sanitize: sanitizeDraft)`. `DescribeScreen` reads `AppDependencies` from the widget tree and gives the service to `DescribeController`. Tests pass a fake service instead. |
| Possible exam question | What would you have to change to add a remote engine? Why can a test run the whole screen flow without a network? |

### Test doubles (fakes) and a fake clock

| Field | Value |
|---|---|
| File | `test/helpers/fake_remote_engine.dart`, `test/helpers/fake_local_engine.dart`, `test/features/ai_draft/domain/fallback_draft_service_test.dart` |
| Class / method | `FakeRemoteEngine` (also `.deferred`, `.throwing`), `FakeLocalEngine`, the group "the 8-second limit, with a fake clock" |
| Explanation | A fake is a simple stand-in object that implements the same interface as the real one, so a test can control its answers and count its calls. A fake clock moves time only when the test says so (`tester.pump(duration)` in `testWidgets`). |
| Why it is used here | The real remote engine does not exist yet (D-50), and a test must never call a network. A fake lets us test "429", "5xx", "invalid JSON" and "no answer for 8 seconds" in milliseconds and in the same way every time. |
| How it works in Porta | `FakeRemoteEngine` implements `RemoteDraftEngine` and records every `RemoteDraftRequest` it receives. `FallbackDraftService` calls it through `Future.timeout`; the test pumps 7.9 s (still waiting), then 0.2 s more (timeout), then completes the late answer and checks that it is ignored. |
| Possible exam question | Why is a fake better than a mock framework here? How do you test a timeout without waiting 8 real seconds? |

### Data minimisation and untrusted output

| Field | Value |
|---|---|
| File | `lib/features/ai_draft/domain/remote_draft_engine.dart`, `lib/features/ai_draft/domain/remote_draft_json.dart`, `lib/features/ai_draft/domain/draft_sanitizer.dart` |
| Class / method | `RemoteDraftRequest.fromUserInput`, `redactPersonalData`, `parseRemoteDraftJson`, `sanitizeDraft` |
| Explanation | Data minimisation means a program sends only the data that is needed. Output of an outside system is **untrusted input**: it is checked by code before the app uses it, whatever the system claims. |
| Why it is used here | A future remote engine is run by another company. The request class has no field for an ID, name or device, so these cannot be sent by mistake. The answer may be wrong or hostile ("1000 openings"), so the app never trusts it. |
| How it works in Porta | Request: the text goes through `redactPersonalData` (e-mails and digit runs of 7 or more are removed). Answer: `parseRemoteDraftJson` turns text into a `Draft` (bad JSON → "unavailable", unknown keys ignored, wrong types cleared and flagged), then `FallbackDraftService` runs `sanitizeDraft` on it (limits, gates). Only then can a screen show it. |
| Possible exam question | Which data could the request leak if it were a `Map<String, Object>` instead of a class? Why does the sanitiser run on the local engine's drafts too? |

### Abstract classes and interfaces

| Field | Value |
|---|---|
| File | `lib/features/auth/domain/auth_repository.dart` (line 9); `lib/features/auth/data/local/local_auth_repository.dart` (line 33) |
| Class / method | `AuthRepository` (interface), `LocalAuthRepository implements AuthRepository` |
| Explanation | An interface lists what an object can do (method names, inputs, outputs) without saying how. A class that `implements` it promises to provide every method. |
| Why it is used here | Screens must not depend on one backend. The sign-in screen only knows `AuthRepository`, so a Supabase version can replace the demo one later without changing any screen (AC-14.20). |
| How it works in Porta | `SessionController` holds an `AuthRepository`. The composition root gives it a `LocalAuthRepository` today; tests give it `FakeBackendAuthRepository`. The same screen code runs with both. |
| Possible exam question | Why does `SessionController` not create `LocalAuthRepository` itself? What would change if it did? |

### Async, await, Future and Stream

| Field | Value |
|---|---|
| File | `lib/features/auth/data/local/local_auth_repository.dart` (`signIn` line 95, `_serialized` line 238, `sessionChanges` line 160) |
| Class / method | `LocalAuthRepository.signIn`, `_serialized`, `sessionChanges` |
| Explanation | A `Future` is a value that arrives later; `await` pauses a function until it arrives, without freezing the app. A `Stream` delivers several values over time. |
| Why it is used here | Reading storage and (later) calling a backend take time, so every `AuthRepository` method returns a `Future`. The session changes over time (sign in, sign out), so it is a `Stream`. |
| How it works in Porta | `_serialized` chains each operation after the previous one, so two sign-ups with the same email run one after the other and only one succeeds. `sessionChanges()` first sends the current session, then each change; the router follows it. |
| Possible exam question | What goes wrong if two sign-ups with the same email run at the same time? How does `_serialized` prevent it? |

### ChangeNotifier (state management)

| Field | Value |
|---|---|
| File | `lib/features/auth/presentation/session_controller.dart` (line 22, `_run` line 86) |
| Class / method | `SessionController extends ChangeNotifier` |
| Explanation | A `ChangeNotifier` keeps some state and calls `notifyListeners()` when it changes; widgets that listen rebuild. |
| Why it is used here | Screens and the router need to know who is signed in, and whether a request is running, without calling the repository directly. |
| How it works in Porta | The sign-in screen calls `signIn`; the controller sets `isBusy`, calls the repository, stores a failure or the new session, and notifies. The router listens to the same object (`refreshListenable`) and moves the user to Home or back to sign-in. |
| Possible exam question | Why does the sign-in button read `isBusy` instead of the screen keeping its own flag? |

### Persistence (local storage)

| Field | Value |
|---|---|
| File | `lib/features/auth/data/local/local_session_store.dart` (line 26); `local_user_store.dart`; `local_string_storage.dart` (line 10) |
| Class / method | `LocalSessionStore`, `LocalUserStore`, `LocalStringStorage` |
| Explanation | Persistence means data survives closing the app. The app saves small JSON strings on the device. |
| Why it is used here | Persistent sign-in needs the session after a restart. The session (secure storage) holds only the user id and the last-use time; the users (`shared_preferences`) hold a salted password hash, never the password. |
| How it works in Porta | `currentSession()` reads the saved user id, looks the user up again for role and status, checks the 30-day expiry with an injected `Clock`, and returns `null` if anything is wrong. Tests use `InMemoryStringStorage`. |
| Possible exam question | Why is the role not saved in the session? What would an attacker gain if it were? |

### Dependency injection (the composition root)

| Field | Value |
|---|---|
| File | `lib/app/dependencies.dart` (`AppDependencies.create`, line 47) |
| Class / method | `AppDependencies.create` |
| Explanation | Dependency injection means an object receives the objects it needs instead of building them. One place (the composition root) builds everything. |
| Why it is used here | Only this file names `LocalAuthRepository`. It also refuses to build it in a production release (`BuildFlavor`), and tests pass in-memory storage and a fake clock. |
| How it works in Porta | `main()` resolves the `BuildFlavor`, calls `create`, awaits `session.restore()`, then `runApp`. `PortaApp` shares the result with `provider`. |
| Possible exam question | What happens when `create` is called with `BuildFlavor.production`, and why? |

### Error handling (sealed failures)

| Field | Value |
|---|---|
| File | `lib/features/auth/domain/auth_failure.dart` (line 19); `lib/features/auth/presentation/auth_form_widgets.dart` (`messageForFailure`) |
| Class / method | `sealed class AuthFailure`, `messageForFailure` |
| Explanation | A `sealed` class has a fixed set of subclasses, so a `switch` over it must handle every case or the code does not compile. |
| Why it is used here | Every expected failure (wrong credentials, duplicate email, invalid input, unavailable) has its own type, and the screen turns each into a translated message. Wrong credentials never say whether the email or the password was wrong. |
| How it works in Porta | The repository throws an `AuthFailure`; the controller catches it into `lastFailure`; the screen shows the localised message and never shows `detail`. |
| Possible exam question | Why does a sign-in with an unknown email show the same message as a wrong password? |

### Time zones: wall-clock time versus an instant

| Field | Value |
|---|---|
| File | `lib/features/permissions/domain/local_time.dart` (line 84) |
| Class / method | `localToInstant`, `instantToLocal` |
| Explanation | An instant is one point in time (stored in UTC); a wall-clock time ("16 Dec, 10:00") means a different instant in each time zone, and around a clock change a wall-clock time can be missing or happen twice. |
| Why it is used here | The resident picks times in the community's zone (`Asia/Jerusalem`), not the phone's. The permission must store exact instants so that the gate check is the same everywhere (FD-02.06). |
| How it works in Porta | `localToInstant` tries the zone's offsets around that date and keeps those that give back the same wall-clock time: none means the time does not exist (error), two means a repeated hour (the first is used). The screens convert back with `instantToLocal`. |
| Possible exam question | What does Porta do when a resident picks 02:30 on the night the clocks move forward, and why? |

### Idempotent create and serialised writes

| Field | Value |
|---|---|
| File | `lib/features/permissions/data/local/local_permission_repository.dart` (lines 78 and 206) |
| Class / method | `LocalPermissionRepository.createOneTimePermission`, `_serialized` |
| Explanation | An operation is idempotent when repeating it has the same effect as doing it once. Serialising means running calls one after another, never at the same time. |
| Why it is used here | A retry after a lost answer, or a double tap, must not create two permissions (FD-02.16, AC-01.5, AC-01.25). |
| How it works in Porta | The form sends one request ID per request. The repository first looks for a permission with that ID and the same input and returns it; with different input it refuses (`permission-request-reused`). `_serialized` chains every call onto the previous one, so two calls cannot both see "not saved yet". |
| Possible exam question | Why does the form keep the same request ID on Retry, but take a new one after the resident edits a field? |

### Callback hook between features (dependency inversion)

| Field | Value |
|---|---|
| File | `lib/app/draft_conversion.dart`; `lib/features/ai_draft/presentation/draft_editor_screen.dart` (`_convert`) |
| Class / method | `DraftConversionLauncher`, `openDraftConversion`, `AppDependencies.draftConversionLauncher` |
| Explanation | Instead of one feature calling another directly, it receives a function (a callback) from the composition root. The feature depends only on the function's type, not on the code behind it. |
| Why it is used here | P-F06 must never import P-F02 (AC-13.23), yet its draft editor needs a "Create permission" button that opens P-F02's form. |
| How it works in Porta | The composition root sets the callback only when P-F02 is wired. The editor shows the button only when the callback exists and the draft is complete; tapping it saves the draft if needed and calls the callback with the draft ID, which opens `/permissions/new?draftId=…`. |
| Possible exam question | Why is the button missing in a build without P-F02, and what would break if the editor imported the permissions screens directly? |

### Testing with fakes and the adapter-swap test

| Field | Value |
|---|---|
| File | `test/helpers/fake_auth_repository.dart` (line 12); `test/app/adapter_swap_test.dart` |
| Class / method | `FakeBackendAuthRepository`, `SpyAuthRepository` |
| Explanation | A fake is a simple stand-in object used in tests; a spy wraps a real object and counts calls. |
| Why it is used here | The same screen tests run against `LocalAuthRepository` and against a fake backend, proving that swapping the repository needs no screen change (AC-14.20). The spy proves that empty fields make no request. |
| How it works in Porta | `adapter_swap_test.dart` loops over two compositions and runs the same sign-in, sign-up, sign-out and route-guard tests on each. |
| Possible exam question | What does it prove that the same tests pass with two different repositories? |

### Secure random tokens and hashing (P-F03)

| Field | Value |
|---|---|
| File | `lib/features/invitations/domain/invitation_token.dart` |
| Class / method | `generateInvitationToken`, `invitationTokenDigest`, `invitationLink` |
| Explanation | A token is a secret made of random bytes; `Random.secure()` takes them from the operating system's cryptographically secure generator. A hash (SHA-256) turns the token into a fixed-length "fingerprint" that cannot be turned back into the token. |
| Why it is used here | An invitation link must be impossible to guess (NFR-05: at least 128 bits; we use 256). Storing only the digest means that whoever reads the stored data still cannot build a working link. |
| How it works in Porta | `LocalInvitationRepository` (demo only) makes 32 random bytes, writes them as base64url (43 characters), stores `sha256(token)` and gives the owner the link `<base>#<token>`. The token is in the `#` fragment, which browsers never send to a server. On the server, `create_invitation` will do the same. |
| Possible exam question | Why is the token stored as a SHA-256 digest and not as plain text, and why is `Random()` not good enough here? |

### Platform features behind an interface (share sheet and clipboard)

| Field | Value |
|---|---|
| File | `lib/features/invitations/domain/share_service.dart`, `lib/features/invitations/data/platform_share_service.dart`, `test/helpers/fake_share_service.dart` |
| Class / method | `ShareService`, `PlatformShareService.share`, `FakeShareService` |
| Explanation | Code that talks to the phone (the native share sheet, the clipboard) is hidden behind a small interface. The screen only knows the interface, so a fake can replace the real phone in tests. |
| Why it is used here | Widget tests cannot open a real share sheet. With `FakeShareService` they check exactly what would be sent, and they can simulate "dismissed", "unavailable" and a failed copy (AC-05.10–AC-05.12). |
| How it works in Porta | The composition root registers `PlatformShareService` (`share_plus` and `Clipboard`); tests pass `FakeShareService` through `buildDependencies`. Errors become a `ShareOutcome` value, so the screen never sees a platform exception. |
| Possible exam question | What would be harder to test if `ShareInvitationScreen` called `SharePlus.instance` directly? |

### CustomPainter (drawing the QR code)

| Field | Value |
|---|---|
| File | `lib/features/invitations/presentation/invitation_qr_code.dart` |
| Class / method | `InvitationQrCode`, `_QrPainter.paint` |
| Explanation | A `CustomPainter` draws directly on a `Canvas`. `paint` is called with the available size and draws shapes; `shouldRepaint` tells Flutter when to draw again. |
| Why it is used here | The `qr` package computes which squares ("modules") of the code are dark; drawing them ourselves needs no extra widget package (PD-F03-3). |
| How it works in Porta | `QrCode.fromData` encodes the link, `QrImage` gives `isDark(row, column)`, and the painter draws one black square per dark module, always black on white with a quiet zone, also in dark mode. |
| Possible exam question | Why is the QR code drawn black on white even when the app is in dark mode? |

### Read-only contract and pure rule functions (P-F05)

| Field | Value |
|---|---|
| File | `lib/features/activity/domain/access_event_repository.dart`, `lib/features/activity/domain/activity_rules.dart` |
| Class / method | `AccessEventRepository.listMine`, `filterAccessEvents`, `shouldNotifyEntry` |
| Explanation | An interface can make a rule impossible to break: the app's history contract has only a read method, so no screen can write an event. Pure functions (same input, same output, no side effects) hold the rules. |
| Why it is used here | Events are written only by the server (AC-06.9, PD-F05-1). The filter order and the notification rule (AC-06.4, AC-06.11) can be tested directly, without widgets or storage. |
| How it works in Porta | `LocalAccessEventStore` implements `listMine` with `filterAccessEvents`. The demo-only writes live in a separate `DemoAccessEventRecorder` interface. `ActivityController.simulateEntry` uses `shouldNotifyEntry` to decide whether to show the demo notification. |
| Possible exam question | How does splitting the read contract from the demo recorder enforce "no app operation writes events"? |

### Enhanced enums with values (reason codes)

| Field | Value |
|---|---|
| File | `lib/features/activity/domain/access_event.dart` |
| Class / method | `AccessReason`, `AccessReason.fromCode` |
| Explanation | A Dart enum can carry fields and a constructor. Each value keeps its stored code, for example `AccessReason.cancelled` has `code == 'CANCELLED'`. |
| Why it is used here | The server stores codes as text (P-F04 §8.2); the app works with typed values, and `switch` over the enum makes the compiler check that every reason has a translated label. |
| How it works in Porta | The local store saves `reason.code` and reads it back with `AccessReason.fromCode`; `ActivityLabels.activityReason` maps every value to a localised text. |
| Possible exam question | What happens at compile time if a new reason is added to `AccessReason` but not to `activityReason`? |

### Function-typed seam for a third-party client (`SupabaseClientFactory`)

| Field | Value |
|---|---|
| File | `lib/core/backend/supabase_client_factory.dart`, `lib/app/dependencies.dart` |
| Class / method | `SupabaseClientFactory` (a `typedef`), `initializeSupabaseClient`, `AppDependencies.create` |
| Explanation | A `typedef` names a function type. A parameter of that type lets the caller choose the function: the real one in the app, a different one in a test. |
| Why it is used here | `Supabase.initialize` needs device plugins. The composition root takes the factory as a parameter, so a unit test creates the client without a plugin or a network and can count that exactly one client is made (AC-INF1.1). |
| How it works in Porta | `main()` calls `AppDependencies.create` with the default `initializeSupabaseClient`; `test/app/dependencies_test.dart` passes `_CountingFactory.call`, which returns a plain `SupabaseClient` and records the call. |
| Possible exam question | Why is a function parameter enough here, and when would you write a full interface instead? |

### Sealed class with an exhaustive `switch` (`ServerStatus`)

| Field | Value |
|---|---|
| File | `lib/core/backend/server_status.dart`, `lib/features/settings/presentation/server_status_tile.dart` |
| Class / method | `ServerStatus`, `ServerConnected`, `ServerNotReachable`, `_ServerStatusTileState.build` |
| Explanation | A `sealed` class has a fixed set of subclasses in one library. A `switch` over it must handle each subclass, and the compiler reports a missing case. |
| Why it is used here | The settings line has exactly three states (checking, connected, not reachable). A sealed type cannot carry an error message, so nothing sensitive can reach the screen. |
| How it works in Porta | `ServerStatusService.check()` returns a `ServerStatus`; the tile's `FutureBuilder` maps `null` (still checking), `ServerConnected` and `ServerNotReachable` to an icon and a translated text. |
| Possible exam question | What happens at compile time if a third subclass is added and the tile is not changed? |

### Regular expressions and an exact-match allowlist (secret scan)

| Field | Value |
|---|---|
| File | `test/helpers/secret_scan.dart`, `test/core/secret_scan_test.dart` |
| Class / method | `findSecretFormats`, `scanRepository`, `allowedDummyLiterals` |
| Explanation | A `RegExp` finds text of a given shape; a JWT is decoded (base64url, then JSON) to read its `role`. An allowlist is a `Set` of exact strings, checked with `contains`, so a longer or different string is not allowed. |
| Why it is used here | The scan must catch real-format secrets in files and in history but allow the bare words in guard code (D-69). Only two dummy test strings are allowed, exactly. |
| How it works in Porta | `scanRepository` reads `git ls-files` and the added lines of `git log -p`; the tests build secret-shaped fixtures at run time from fragments, so no literal reaches history. A scan fails closed: a failing `git log` throws, and a shallow clone is reported (`isShallow`) so the history test is skipped with a reason, never passed as clean (QA133-02). The key guard `AppConfig.validatePublishableKey` is the same idea turned around: an allowlist of the publishable format instead of a denylist of secret formats (QA133-01). |
| Possible exam question | Why is a value one character longer than an allowed dummy literal still caught? |

### Row-level security with no policy, plus privilege revocation (deny by default)

| Field | Value |
|---|---|
| File | `supabase/migrations/20261221034247_baseline_shared_schema.sql` (the four `create table` blocks and the default-privilege statements at the top) |
| Class / method | `alter table … enable row level security`; `revoke all on table … from public, anon, authenticated`; `alter default privileges for role postgres …` |
| Explanation | Row-level security (RLS) filters which rows a role may see or change. With RLS enabled and no policy, every row is hidden from every non-owner role. Privileges decide whether a role may touch a table at all. |
| Why it is used here | D-67 SB-18: the app must not read or write the shared tables directly. A resident could otherwise update their own membership row. Privileges stop the statement, RLS stops it again if a grant is added by mistake. |
| How it works in Porta | Clients call `SECURITY DEFINER` functions (`get_my_session()` and others) that run as the owner. The tests `20_baseline_privileges_test.sql` and `21_baseline_membership_test.sql` check both layers, including a deliberate grant inside a rolled-back transaction. |
| Possible exam question | Why is "RLS enabled" alone not enough to protect a column such as `join_code`, and why do the functions still work when no policy exists? |

### SECURITY DEFINER functions with a pinned search_path

| Field | Value |
|---|---|
| File | `supabase/migrations/20261221034247_baseline_shared_schema.sql` (`porta_private.require_approved_member`, `public.get_community_context`) |
| Class / method | `create function … security definer set search_path = ''` |
| Explanation | A definer function runs with its owner's rights, not the caller's. Pinning `search_path` to empty forces every name to be schema-qualified, so a caller cannot plant a look-alike object that the function would pick up. |
| Why it is used here | The helpers must read tables the client cannot read, and the caller identity must come from `auth.uid()`, never from a parameter. |
| How it works in Porta | Every feature RPC will start with `porta_private.require_approved_member()`, which raises `permission-not-allowed` unless the caller's active membership is `APPROVED`. A catch-all pgTAP test fails for any function that lacks the pinned `search_path`. |
| Possible exam question | What attack does `set search_path = ''` prevent in a `SECURITY DEFINER` function, and what must you do inside the function body because of it? |

### Idempotent seed data with INSERT ... ON CONFLICT

| Field | Value |
|---|---|
| File | `supabase/seed.sql` (communities, gates, `auth.users`, `auth.identities`, `community_members`) |
| Class / method | `insert ... on conflict (id) do update set ...` and `on conflict ... do nothing` |
| Explanation | A unique or primary key makes PostgreSQL detect that a row already exists. `ON CONFLICT` then updates it or skips it instead of raising an error, so running the same script again has the same result as running it once. |
| Why it is used here | Tests and demos need the same fixed ids every time, and a developer may run the seed again without resetting the database. |
| How it works in Porta | The seed uses fixed UUIDs as keys. Community, gates and memberships are re-asserted with `do update`; the accounts (and their password hash) are left alone with `do nothing`. The sign-up trigger writes the `profiles` rows when an `auth.users` row is inserted. |
| Possible exam question | What is the difference between `on conflict do nothing` and `on conflict do update`, and why can a seed that generates random ids with `gen_random_uuid()` not be made idempotent this way? |
### Port and adapter around a third-party client (`AuthPort`)

| Field | Value |
|---|---|
| File | `lib/features/auth/data/supabase/auth_port.dart`, `supabase_client_auth_port.dart`, `supabase_auth_repository.dart` |
| Class / method | `AuthPort` (interface), `SupabaseClientAuthPort`, `SupabaseAuthRepository` |
| Explanation | A port is a small interface that your own code owns and that describes only what it needs from an outside library. An adapter implements the port with the library; everything else depends on the port. |
| Why it is used here | `SupabaseAuthRepository` holds all the rules (validation, the 30-day expiry, offline behaviour, mapping). With a port, a test can replace the Supabase client by a fake and check those rules with no network and no plugin. |
| How it works in Porta | `AuthRepository` is the interface the screens use. `SupabaseAuthRepository` implements it and calls only `AuthPort`. The composition root passes `SupabaseClientAuthPort(client)`; `test/helpers/fake_auth_port.dart` is the fake server used by the unit tests. |
| Possible exam question | Why is `AuthPort` a second interface when `AuthRepository` already exists, and which tests would become slow or impossible without it? |

### Classifying errors: rejected versus unreachable (fail closed, never fail on offline)

| Field | Value |
|---|---|
| File | `lib/features/auth/data/supabase/auth_error_mapper.dart` |
| Class / method | `classifySessionError`, `SessionVerdict`, and `mapAuthError` |
| Explanation | An error can mean "the server said no" or "we could not ask". Treating both the same is a bug in one direction: either an offline user is signed out, or a revoked session stays signed in. |
| Why it is used here | NFR-08 requires that a revoked or deleted session signs the user out, and NFR-14 requires that a network error never does. |
| How it works in Porta | On app start `SupabaseAuthRepository._restore` asks the server. A definite refusal (an Auth 4xx, a missing session, a refused token, no profile row) is `rejected`: sign out. Everything else, including any error the function does not know, is `unreachable`: keep the saved display copy. |
| Possible exam question | Why does `classifySessionError` default to `unreachable` for an unknown error, and what would the opposite default do to a user in a lift with no signal? |

### A registry of callbacks with a time limit (`PreSignOutHooks`)

| Field | Value |
|---|---|
| File | `lib/features/auth/domain/pre_sign_out_hooks.dart` |
| Class / method | `PreSignOutHooks.register`, `PreSignOutHooks.runAll` |
| Explanation | A callback registry lets code you do not know yet (a later feature) run at a moment you own. `Future.timeout` and a `try`/`catch` make sure one slow or broken callback cannot stop the rest. |
| Why it is used here | When a user signs out, the device's push token must be removed while the session still exists, but the feature that knows about push tokens (P-F05.3) belongs to someone else and comes later. |
| How it works in Porta | The composition root creates one `PreSignOutHooks` and gives it to `SupabaseAuthRepository`. On sign-out the repository calls `runAll` before it revokes the session; each hook gets 3 seconds and its errors are ignored (AC-14.42). |
| Possible exam question | What would happen to a user who taps "Sign out" with no network if the hooks were awaited without a time limit? |

### One registry as the single source for two languages (contract fixture and drift guard)

| Field | Value |
|---|---|
| File | `test/fixtures/error_codes.json`, `test/fixtures/enums.json`, `supabase/tests/database/91_error_enum_registry_contract_test.sql`, `test/contracts/error_registry_contract_test.dart` |
| Class / method | `pg_temp.raise_sites()` and `pg_temp.raise_offenders()` (SQL); the `SQL contract test repeats the fixture` group (Dart) |
| Explanation | One JSON file lists every error code and enum value. Each language tests itself against that file, so the server and the app cannot disagree without a test failing. |
| Why it is used here | The database raises `permission-not-allowed` and the app maps the same string to a failure; a typo on either side would only show up at runtime. |
| How it works in Porta | The pgTAP test reads the source of every function in `public` and `porta_private` with a regular expression and compares the codes it finds with the registry; the Dart test checks that the SQL test repeats exactly the fixture values (the database container cannot read the file). |
| Possible exam question | Why does the SQL test repeat the values instead of reading the JSON file, and what stops the copy from going stale? |

### Fixed-window rate limiting with an atomic upsert and an advisory lock

| Field | Value |
|---|---|
| File | `supabase/migrations/20261221051500_rate_limiting_infrastructure.sql`, `supabase/tests/database/92_rate_limiting_test.sql` |
| Class / method | `porta_private.rate_limit_check()`, `rate_limit_hit()`, `rate_limit_require()` |
| Explanation | A counter row per (scope, subject, time window) is increased with `insert ... on conflict do update set hits = hits + 1`, so two requests at the same moment cannot lose a count. A transaction-level advisory lock on the subject makes "read the count, then decide" one step: the next request waits and then sees the committed count. |
| Why it is used here | Porta limits guest requests per invitation and per IP, and join-code attempts per account (NFR-06). Without the lock a burst of parallel requests could all read "9 of 10" and all pass. |
| How it works in Porta | The window start is the instant rounded down to a multiple of the window length, so 60 s is the clock minute. A denied request counts nothing and does not extend the lock-out. Expired counters are deleted by the same functions, a few rows at a time. The IP never reaches SQL: the Edge Function sends a keyed digest. |
| Possible exam question | Why can a fixed window let through 20 requests in two seconds, and why must a failed attempt that must be counted not be followed by `raise exception` in the same transaction? |

### A recovery session that is not a sign-in (PKCE reset link)

| Field | Value |
|---|---|
| File | `lib/features/auth/data/supabase/supabase_auth_repository.dart`, `supabase_client_auth_port.dart`, `lib/features/auth/domain/recovery_link.dart` |
| Class / method | `SupabaseAuthRepository.requestPasswordReset`, `openRecoveryLink`, `completePasswordReset`; `SupabaseClientAuthPort.exchangeRecoveryLink` |
| Explanation | PKCE (Proof Key for Code Exchange) ties a one-time code to the install that asked for it: the app keeps a secret (the code verifier) and the server accepts the code only together with it. A reset link that opens on another phone has no verifier and fails. |
| Why it is used here | A reset email must not let anyone who sees the link set the password from somewhere else, and the temporary session the link creates must never count as being signed in (AC-14.36, AC-14.37). |
| How it works in Porta | `resetPasswordForEmail` stores the verifier on this install. `openRecoveryLink` exchanges the code from the deep link; the SDK then holds a session that the app does not publish, whose saved record is removed, and that `completePasswordReset` ends after `updateUser(password)`. A link opened on another install fails with `AuthRecoveryLinkFailure`. |
| Possible exam question | Why does the app not show Home after a valid reset link, although the SDK holds a session for the user? |

### Neutral answers against account enumeration

| Field | Value |
|---|---|
| File | `lib/features/auth/data/supabase/recovery_error_mapper.dart`, `supabase_auth_repository.dart` |
| Class / method | `mapRecoveryError` (returns `null` for the request step), `requestPasswordReset` |
| Explanation | A screen that answers differently for a known and an unknown email lets an attacker list who has an account (enumeration). The defence is one answer for both. |
| Why it is used here | AC-14.35: an unknown address or a mailer refusal on the hosted project must look exactly like success. A network error is still reported, so a real outage is not hidden. |
| How it works in Porta | `mapRecoveryError` returns `null` for `email_address_not_authorized`, `unexpected_failure`, status 500 without a code and `user_not_found`; the repository swallows exactly those and returns normally, and S-01 shows the same confirmation. |
| Possible exam question | Why is a rate-limit answer shown to the user while an unknown-address answer is hidden, and what does the rate limit still reveal? |
