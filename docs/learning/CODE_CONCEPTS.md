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
| `async` / `await` and `Future` | API calls from the app (Sprint 1) | [Async and Future](#async-await-future-and-stream) |
| Abstract classes and interfaces | Repository / service interfaces between UI and backend, if the team uses them | [Abstract classes and interfaces](#abstract-classes-and-interfaces) |
| Inheritance and polymorphism | Permission types (one-time vs recurring), if modelled as subclasses | — |
| Dependency injection | Passing services to widgets or state objects, if used | [Dependency injection](#dependency-injection-the-composition-root) |
| Flutter widgets (stateless / stateful) | First screens (Sprint 1) | — |
| State management | Permission list and form state (Sprint 1–2) | [ChangeNotifier](#changenotifier-state-management) |
| Database operations | Permission and event storage (Sprint 1) | — |
| HTTP requests | Guest page → gate-open endpoint (Sprint 1) | — |
| Error handling | Offline and denial handling (Sprint 1–2) | [Sealed failures](#error-handling-sealed-failures) |
| Transactions and atomic updates | Gate-open validation and counter (Sprint 1–2) | — |
| Testing and mocking | First unit and backend tests (Sprint 1) | [Fakes](#testing-with-fakes-and-the-adapter-swap-test) |

## Entries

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

### Testing with fakes and the adapter-swap test

| Field | Value |
|---|---|
| File | `test/helpers/fake_auth_repository.dart` (line 12); `test/app/adapter_swap_test.dart` |
| Class / method | `FakeBackendAuthRepository`, `SpyAuthRepository` |
| Explanation | A fake is a simple stand-in object used in tests; a spy wraps a real object and counts calls. |
| Why it is used here | The same screen tests run against `LocalAuthRepository` and against a fake backend, proving that swapping the repository needs no screen change (AC-14.20). The spy proves that empty fields make no request. |
| How it works in Porta | `adapter_swap_test.dart` loops over two compositions and runs the same sign-in, sign-up, sign-out and route-guard tests on each. |
| Possible exam question | What does it prove that the same tests pass with two different repositories? |
