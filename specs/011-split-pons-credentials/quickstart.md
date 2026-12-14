# Quickstart: prove the split

Results go in `docs/proofs/0011-split-pons-credentials.md`. Never paste a token or a private key there.
Applies need the owner's go-ahead for that specific change.

## 1. Before PR 1: the owner makes the two key pairs

Outside the repository, on the owner's laptop:

```bash
ym=$(date +%Y%m)
openssl genrsa -out "$HOME/oci-keys/pons-uat-dev-$ym.pem" 2048
openssl rsa -pubout -in "$HOME/oci-keys/pons-uat-dev-$ym.pem" -out "bootstrap/keys/pons-uat-dev-$ym.pub.pem"
ssh-keygen -t ed25519 -C pons-ci-uat-dev -f "$HOME/.ssh/pons-ci-uat-dev"
```

`pons-ci-uat-dev.pub` is copied to `stacks/uat/keys/` and `stacks/dev/keys/` in PR 2.

## 2. Offline checks (both PRs)

```bash
pre-commit run --all-files
scripts/run-tests.sh
```

All pass. To see the guards work, widen a `pons-uat-dev` statement to `ai:prod`, or copy `pons-ci.pub`
into `stacks/uat/keys/`: the matching test must fail. Undo it.

## 3. PR 1: apply bootstrap

The plan comment for `bootstrap` shows **6 to add, 3 to change, 0 to destroy**. After merge and the
owner's go-ahead, start `apply.yml` with root `bootstrap` and those counts. Wait a few minutes for the
rules to take effect.

## 4. Identity proof (SC-001 to SC-003)

Add OCI CLI profiles `pons` and `pons-uat-dev` on the laptop, then run each identity
([contract](contracts/scope-proof.md)):

```bash
export PROOF_OWNER_PROFILE=DEFAULT   # plus the PROOF_* ids
OCI_CLI_PROFILE=pons          scripts/scope-proof.sh pons
OCI_CLI_PROFILE=pons-uat-dev  scripts/scope-proof.sh pons-uat-dev
```

Expected: every row passes. Also run `scope-proof.yml`; its `uat` and `dev-operator` rows pass with the
longer secret list.

## 5. PR 2: plans and the uat run (SC-004, SC-006)

1. The `dev` plan shows no changes. `prod` is not planned because nothing it uses changed; start
   `drift.yml` from `main` after the merge to show prod and dev are clean.
2. Start `uat` from the PR branch, action `create`. The `uat-tested` status turns green.
3. Read the uat access token with `pons-uat-dev` into `TUNNEL_SERVICE_TOKEN_ID` and
   `TUNNEL_SERVICE_TOKEN_SECRET` without printing it. Use a clean `HOME` with no cached Cloudflare
   login, or the owner's login can hide a token that does not work. Then, for each key:

```bash
ssh -F /dev/null -o IdentitiesOnly=yes -o IdentityAgent=none -o BatchMode=yes \
  -o UserKnownHostsFile=/dev/null -o StrictHostKeyChecking=accept-new \
  -o ProxyCommand="cloudflared access ssh --hostname %h" \
  -i <private key> ubuntu@ssh-uat.appliedintelligent.com \
  'ssh-keygen -lf ~/.ssh/authorized_keys'
```

| Key | Expected |
|---|---|
| `pons-ci-uat-dev` | a login listing exactly 2 keys: the owner's and `pons-ci-uat-dev` |
| owner's | the same list |
| `pons-ci` | `Permission denied (publickey)` |

4. Run `uat` with action `destroy`, then merge. No dev apply is needed.

## 6. Production refuses the new set (SC-005)

With the token variables unset, so the owner's own login passes the gate, run the command above against
`ssh-app` and `ssh-workers`:

| Key | Expected |
|---|---|
| `pons-ci-uat-dev` | `Permission denied (publickey)` on both |
| owner's | a login; the list is the same as before the change (owner's and `pons-ci`) |

Then set the token variables to the uat token, and after that the dev token, and try both hostnames:
the gate refuses each one before SSH starts. Run this from a shell with no cached owner login for those
hostnames (a clean `HOME`), or the owner's login hides the refusal.

## 7. Key hygiene (SC-007)

```bash
git grep -lE -e '-----BEGIN ([A-Z]+ )?PRIVATE KEY-----'
```

Expected: only `modules/ci-identity/tests/ci_identity.tftest.hcl` and
`modules/server/tests/server.tftest.hcl`, which hold fake headers to prove private keys are rejected.
State, plans and logs cannot hold a private half: Terraform is given only the `.pub` files, and both
modules reject a private key.

Later, once pons's GitHub environments exist (its brief 1), put the private halves there and delete the
laptop copies and the two OCI profiles.

## 8. Open until pons does it (FR-013)

The running dev server's key swap ([contract](contracts/pons-credentials.md)). The proof record keeps
the row open until a login with `pons-ci-uat-dev` works on `ssh-dev` and one with `pons-ci` is refused.
