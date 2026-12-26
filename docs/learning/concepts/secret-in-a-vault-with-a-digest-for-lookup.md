### Secret in a vault, digest for the lookup

| Field | Value |
|---|---|
| File | `supabase/migrations/20261228100000_p_f03_invitations.sql`, `supabase/tests/database/40_invitations_test.sql` |
| Class / method | table `public.invitations`, functions `porta_private.create_invitation(uuid)` and `public.link_for(uuid)` |
| Explanation | A digest is the result of a one-way function: the same token always gives the same digest, but the token cannot be calculated back from it. A vault stores a value encrypted and keeps the key outside the table. |
| Why it is used here | Two readers need different things. The guest page only has to recognise a token, so a digest is enough. The owner must see the link again on another device, so the token itself has to be kept, encrypted. |
| How it works in Porta | `create_invitation` makes a random token, stores its SHA-256 digest in `invitations` and the token in Supabase Vault. `link_for` checks that the caller owns the permission and only then reads the token from Vault. |
| Possible exam question | Passwords are stored only as a digest. Why is a digest not enough for Porta's invitation link? |
