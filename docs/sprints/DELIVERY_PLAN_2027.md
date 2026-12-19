# Porta delivery plan to 24 Jan 2027

Status: approved direction (Lior, 19 Dec 2026); slice content and Feature PRD ids are planning proposals until each Feature PRD is approved (D-61). Internal completion **Sun 24 Jan 2027**; contingency **25–31 Jan**. Weeks run Sunday–Saturday (Israel).

## 0. Confirmed requirements vs planning assumptions

| | Item | Source |
|---|---|---|
| **Confirmed** | Three features per **group** per submission week | Teaching assistant guidance, confirmed by Lior 19 Dec 2026 (supersedes the repo's "three features per student", D-45/Q-19/R-18) |
| **Confirmed** | Six features already submitted (do not count again) | same |
| **Confirmed** | 20–26 Dec 2026 is submission-free | same |
| **Confirmed** | Master PRD feature groups may be split into smaller, independently demonstrable features | same |
| **Confirmed** | Every new feature has its own 15-section Feature PRD (D-41) before implementation | same; CP0 C2 |
| **Confirmed** | One feature per student per submission week (target) | Lior, 19 Dec 2026 |
| Assumption | Submission weeks are 27 Dec–2 Jan, 3–9 Jan, 10–16 Jan, 17–23 Jan (4 weeks → **12 slots**) | to verify against each course announcement |
| Assumption | A server-backed version of a previously submitted local slice counts as a new feature only when its PRD defines new, separately demonstrable behaviour (persistence across devices, server enforcement, multi-user flow) | to confirm with the TA before W2 |
| Assumption | Submissions are demos of released builds from `main` | team convention |

## 1. The twelve slices

Each slice is a new Feature PRD (proposed ids P-F07–P-F18) that decomposes a Master PRD group; none repeats the six submitted features.

| Week | Lior (P-F01/P-F06 groups) | Daniel (P-F02/P-F04 groups) | Avishag (P-F03/P-F05 groups) |
|---|---|---|---|
| **W2 27 Dec–2 Jan** | **P-F07** AI permission drafts with Gemini via Firebase AI Logic, data-use notice (FR-35, FR-41) | **P-F11** Server-backed one-time permissions: create, suspend, resume, cancel, derived status, RPCs + pgTAP (FR-06, FR-10, FR-11, FR-13) | **P-F15** Server invitations: `create_invitation`, Vault-protected `link_for`, real share link and QR (FR-15, FR-16, D-64, D-65) |
| **W3 3–9 Jan** | **P-F08** Supabase sign-up/sign-in and join a community by code with pending state (FR-01, FR-02) | **P-F12** Server gate opening: atomic `request_gate_open`, reason codes, rate limits, demo gate panel (FR-19, FR-20, FR-24) | **P-F16** Activity history from the server: receipts and summaries with filters (FR-26, FR-27) |
| **W4 10–16 Jan** | **P-F09** Admin approval of members (S-08) and server-side roles (FR-03, FR-05) | **P-F13** Guest web page W-01/W-02 on Firebase Hosting, no registration (FR-21, FR-25, D-68) | **P-F17** Push notification on entry via FCM with device tokens (FR-29) |
| **W5 17–23 Jan** | **P-F10** AI usage caps, kill switch and the G8 quality evaluation (FR-42) | **P-F14** Live gate simulator screen S-10 for admins (realtime, Master PRD "Must") | **P-F18** Notification preferences on the server (global and per-permission, D-66) and recent activity on S-04 |

Not planned as features (optional if time allows): App Links / in-app invitation screen (Could), offline activity cache, recurring permissions on the server (local version submitted; server version only if the TA confirms it counts and time allows).

## 2. Week 1 (20–26 Dec, submission-free): foundations

| Owner | Work |
|---|---|
| Lior | Merge #35 and #36; governance migration; `develop`; **INF-1 shared Supabase baseline** (profiles, communities, memberships, gates, `porta_now()`, membership helpers, `normalise_request_key`, UUID seed) + error-code and enum-mapping registry (CONTRACTS §4 steps 2–3); PRDs P-F07, P-F08 |
| Daniel | PRD P-F11; joint schema PR (permissions tables) against the baseline contract |
| Avishag | PRDs P-F15, P-F16; joint schema PR (E-08 access events, E-09 device tokens, notification switch) |

## 3. Dependencies and critical path

```
#35 → INF-1 baseline ─┬→ joint schema PR ─┬→ P-F11 → P-F12 → P-F13 → P-F14
                      │                   ├→ P-F15 (needs #36 vectors)
                      │                   └→ P-F16 → P-F17 → P-F18   (P-F16 demos on seeded events until P-F12 writes them)
                      └→ P-F08 → P-F09
Firebase Spark → P-F07 → P-F10   (no Supabase dependency)
```

**Critical path:** #35 → INF-1 (on `develop` by **Tue 29 Dec**) → joint schema → P-F11 → P-F12 → P-F13. **Parallel:** P-F07/P-F10 need no Supabase; Daniel and Avishag write PRDs, pgTAP tests and Dart adapters against the agreed contracts with fakes during W1; P-F16 uses seeded events before P-F12.

## 4. Cadence

Feature PRD approved by Sunday of the week before · PRs to `develop` by Thursday · Wednesday integration check (PD) · Friday release candidate `vX.Y.0` on `main` if eligible · submission from the released build.

| Week | Release candidate |
|---|---|
| W1 | `v0.3.0` (baseline on develop) |
| W2 | `v0.4.0` (P-F07, P-F11, P-F15) |
| W3 | `v0.5.0` (P-F08, P-F12, P-F16) |
| W4 | `v0.6.0` (P-F09, P-F13, P-F17) — end-to-end invite → guest page → gate → history → push |
| W5 | `v1.0.0-rc1` (P-F10, P-F14, P-F18); freeze 23 Jan |
| 24 Jan | `v1.0.0` |

## 5. Contingency (25–31 Jan buffer)

| Trigger | Recovery |
|---|---|
| INF-1 slips past 29 Dec | W2 demos run on the local Supabase stack with the joint schema applied; P-F08 stays W3 |
| P-F12 slips | P-F16 keeps seeded events; P-F17 moves to W5 and P-F18 to the buffer |
| TA does not count server versions of local slices | replace P-F11/P-F15/P-F16 with not-yet-submitted capabilities (recurring permissions on the server, App Links, offline cache) and re-plan with `porta-delivery-planning` |
| A slice is not demonstrable on the Friday | ship the smaller FR subset its PRD marks as Must; move the rest to the buffer |
| Remote deploy unavailable | demos on the local stack; the laptop DB engineer deploys when available |
