# Brief 11: Split pons's credentials

## Goal
Make sure code from an unmerged pons branch can never reach prod, by giving pons one set of
credentials for the prod servers and a separate one for uat and dev.

## What
Current → desired:
- **Cloud identity:** one `pons` identity reads every `pons-*` prod secret, and the uat and dev CI
  tokens → `pons` keeps prod only, and a second identity covers uat and dev only.
- **SSH key:** the same `pons-ci` key is installed on prod, uat and dev → prod keeps it, and uat and dev
  get their own.
- **Access tokens:** already separate per environment. No change.
- The second identity can list uat and dev servers and read only those two environments' CI tokens. It
  cannot read any prod secret or list prod servers.
- The scope proof covers both identities: what each may read, and what each is refused.
- The README, the key rotation steps and `docs/pons/dev-role.md` name the right credential.

**In scope:** everything above.
**Out of scope:** splitting staging from prod (both run on the prod servers, so it would add nothing);
storing the keys in pons's GitHub environments (the owner, pons brief 1).
**Needed by:** pons brief 1, so this comes first.
**Open questions:**
- terra sets SSH keys at first boot only and then leaves them to pons, so the running dev server keeps
  the old key. pons has to swap it (pons brief 1), or dev is replaced.
- Whether uat and dev should be split from each other too. Decided for now: no. A uat run from a branch
  could reach dev while it is running, which is accepted while only the owner can push to pons.
- Spec 005 and spec 010 each gave `pons` its uat or dev read. Both need a note that this moves.

## Why
pons must run server changes on uat from a branch before merging them. With today's single identity and
key, that branch could also read the database admin password and log in to the prod servers. terra
already avoids this for itself with a uat-only identity. The scope proofs show pons has not yet used its
credential in CI, so splitting it now breaks nothing. Later it would mean rotating credentials in use.

## Prompt for /specify
Split the credentials we give our server-configuration repository, pons, so that code from an unmerged
branch can never reach production. Today it has one cloud identity that can read every production secret
meant for it, plus the access tokens for the throwaway test and development environments, and one login
key accepted on servers in all three. After this change, the existing identity and login key work for
production only, and a second identity and login key work for the test and development environments only.
The second identity can list the servers of those two environments and read only the access token for
each. It cannot read any production secret, list production servers, or log in to them. The private
halves of the keys never enter this repository. Done means: a proof run shows each identity reading what
it should and being refused everything else; a new test server accepts only the owner's key and the new
key; production accepts no new key; and the rotation instructions cover both sets. No server is replaced
and nothing else changes for production. The cost is zero.
