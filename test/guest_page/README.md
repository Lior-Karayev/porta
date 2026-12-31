# Tests of the guest page

The page is in `web/guest/` (P-F04.2, contract: `docs/architecture/CONTRACTS.md` section 19).

| File | What it proves | Runs |
|---|---|---|
| `guest_page_test.dart` | The preview, no other address, the size, the texts, the copy for Hosting | in CI, with `flutter test` |
| `logic.test.mjs` | The decisions: states, languages, times, timers, failures | by hand (Q-F042-4) |
| `page.test.mjs` | The page in a browser, with the real security headers and a stubbed answer | by hand (Q-F042-4) |

By hand, with Node.js 22.7 or later, in this folder:

```sh
npm ci
npx playwright install chromium
npm test
```

To use a browser that is already installed, skip the second line and set `CHROMIUM_PATH` to its program file. The tests
need no Supabase and no secret. `npm ci` installs exactly what `package-lock.json` names. Post the result with the commit
SHA on the pull request.
