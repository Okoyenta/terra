# Brief 17: The dev server runs fabrica's checks (contract change)

## Goal
Let pons put a CI runner for fabrica on the dev server (pons brief 10), so fabrica can be private without
paying for CI, and write down the rules that keep every credential that can push or publish off dev.

## What
- `docs/pons/dev-role.md` allows a GitHub Actions runner on dev, registered to fabrica only, running as
  its own user with no `sudo` and no access to `ubuntu`'s home, with its own memory ceiling.
- `docs/pons/credentials.md` says which credentials may be on dev for it: the runner's own registration,
  and the short-lived read-only job token GitHub gives each job. Never a credential that can push code,
  publish an image (the registry's `fabrica/*` publish login) or open pull requests in pons.
- A note for fabrica (`docs/fabrica/`): only jobs with `permissions: contents: read` and no secrets may
  target the runner; image builds and the release bot stay on GitHub's runners.
- Nothing rented changes: dev already reaches GitHub through its NAT gateway, and no hostname, route or
  port is added.

**In scope:** the contract changes above.
**Out of scope:** installing the runner (pons brief 10); fabrica's workflows (fabrica); making fabrica
private (the owner); a runner for pons or terra, which are public and must never get one.
**Needed by:** pons brief 10.
**Open questions:**
- How the runner is registered: by the owner by hand once, or from a registration token in a new
  `pons-*` secret in the dev vault. A vault secret means a new secret here and a way to renew it; by hand
  needs nothing from terra.
- Whether the free-allowance note changes: the runner uses dev's existing 1 core and 6 GB, so it adds no
  spend, but CI jobs and the editors now share them.

## Why
dev's contract says no credential that can push may be on it, because uat's branch code shares dev's
credentials. A runner brings new credentials to dev, so the contract must say which ones are allowed
before pons builds it.

## Prompt for /specify
Change the development server's contract so that our deployment repository may install a CI runner for
our application repository on it. The contract states that the runner serves the application repository
only, runs as its own user with no administrator rights and no access to the owner's files, and has its
own memory ceiling. It lists the credentials allowed on the server for it, the runner's registration
and each job's short-lived read-only token, and forbids any credential that can push code, publish an
image or open pull requests. It tells the application repository that only jobs needing no secret and
reading the code only may use the runner, and that image builds and the release bot stay on GitHub's own
runners. Nothing rented changes and no address is added. Done means: the contract documents say all of
this, the deployment repository can build its runner from them, and the cost is zero.
