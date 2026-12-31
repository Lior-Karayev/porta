### Secret in the URL fragment (the part after `#` stays in the browser)

| Field | Value |
|---|---|
| File | `web/guest/logic.js`, `web/guest/app.js`, `supabase/functions/invitation-status/handler.ts` |
| Class / method | `tokenOf()`, `askStatus()`, `readToken()` |
| Explanation | A browser sends the path and the query of an address to the server, but never the fragment. A secret in the fragment therefore does not reach the server's access log or the `Referer` header by itself. Only a script on the page can read it. |
| Why it is used here | NFR-05: whoever has the token has the invitation. The hosting service and the apps that make link previews must not get it. |
| How it works in Porta | The link is `https://<host>/i/#<token>`. The page reads `location.hash` and sends the token in the body of a POST request. The Edge Function reduces it to a SHA-256 digest, and only the digest goes to the database. A Content-Security-Policy lets the page connect to that function only. |
| Possible exam question | Why is the token sent with POST and not as `?token=...`? Name two places where a query string would be stored. |
