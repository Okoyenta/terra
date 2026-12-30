# pons credentials: the two sets terra provides

The contract between terra and pons since spec 011. Changing it is a linked change in both repositories.
Rotation: [runbook](../runbook.md#login-key-rotate) and the root README.

## Which set, where

| pons GitHub environment | Branches allowed | Cloud identity | Login key | Access token |
|---|---|---|---|---|
| `staging`, `prod`, `shared` | `main` only | `pons` | `pons-ci` | `pons-access-ci` in the prod vault |
| `uat` | any | `pons-uat-dev` | `pons-ci-uat-dev` | `pons-access-ci` in the uat vault |
| `dev` | `main` only | `pons-uat-dev` | `pons-ci-uat-dev` | `pons-access-ci` in the dev vault |

The production set also reads `pons-registry-fetch` (spec 015), the login that lets production servers
fetch fabrica's app images: [image-registry.md](image-registry.md). The uat and dev set has no registry
login.

## What terra guarantees

- `pons-uat-dev` cannot read a production secret, list a production server or log in to one.
- `pons` cannot list uat or dev servers or read their access tokens.
- Neither can change anything in the cloud, read a tunnel token or read terra's state.
- Both can see compartment names.

## What pons must do

1. Keep the production set only in environments that accept `main`, never as a repository secret.
   terra's guarantee is worthless without this.
2. Build the inventory per set: the production identity looks only at `ai/prod`, the other only at
   `ai/uat` and `ai/dev`. Fail the run if an expected host is missing: a missing right can look like an
   empty list.
3. Never put a git credential that can push on the dev server, and do not let the owner's be left there.
   Branch code run on uat shares dev's credentials, so a push credential there would lead to `main` and
   the production set. Read-only credentials are allowed. pons's brief 1
   must say the same.
4. At every later key rotation, swap the login key on the running dev server, with dev started (first
   done 2026-12-14). Add `pons-ci-uat-dev`; prove a login
   with it; remove `pons-ci`; prove it is refused. Never remove the owner's key. Report the result to
   terra's `docs/proofs/0011-split-pons-credentials.md`.

## The CI runner on dev

Spec 018. The runner itself is described in [dev-role.md](dev-role.md#the-ci-runner-for-fabrica). It may have
**only these two** credentials on dev:

| Allowed | Limits |
|---|---|
| The runner's own registration | Written on dev when the owner registers it. It can only receive fabrica's jobs |
| The token GitHub gives each job | Short-lived, and `contents: read` on fabrica only |

**Everything else is forbidden**, even for the length of one job. In particular:

- anything that can push code or open pull requests in any repository, such as fabrica's release bot
  (`fabrica-release`) or a job token with a write right;
- anything that can publish: the image login `registry-publish` (`REGISTRY_USERNAME`/`REGISTRY_TOKEN`) and
  the Cloudflare Pages deploy token;
- anything that can add runners;
- pons's and terra's own credentials, and any other secret of fabrica.

The reason is rule 3 above: uat's branch code shares dev's credentials, so whatever dev holds, a branch may
reach. Rule 3 stays as it is and covers the runner too.

**Registering**: the owner does it by hand, once, on dev as the runner's user, with fabrica already private.
Run the runner's `config.sh` **without** `--token` and type the code from fabrica's settings when it asks.
The code expires after one hour. It must never be in a repository, a log or a command line. terra holds no
secret for this. Removing the runner works the same way, with a removal code.
