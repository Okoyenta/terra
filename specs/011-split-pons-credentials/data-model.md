# Data Model: Separate pons credentials

## Credential sets

| | Production set | Test and development set |
|---|---|---|
| Cloud identity (user, group, policy) | `pons` (existing) | `pons-uat-dev` (new) |
| Registered public key | `bootstrap/keys/pons-202612.pub.pem` (unchanged) | `bootstrap/keys/pons-uat-dev-<yyyymm>.pub.pem` |
| Login key, public half | `pons-ci.pub` in `stacks/prod/keys` | `pons-ci-uat-dev.pub` in `stacks/uat/keys` and `stacks/dev/keys` |
| Private halves held in (the owner's laptop until pons's environments exist) | pons GitHub environments `staging`, `prod`, `shared` (`main` only) | pons GitHub environments `uat` (any branch), `dev` (`main` only) |
| Access token it can read | `prod-ci` | `uat-ci`, `dev-ci` |

Rules: the two public keys of each kind differ; no private half enters this repository, state, plans,
logs or outputs.

## Policy statements (exact sets, asserted by tests)

`pons`:

- `read secret-bundles in compartment ai:prod where any {target.secret.name = …}` for each name in
  `pons_secret_names` (unchanged; 7 names)
- `read instance-family in compartment ai:prod`
- `read virtual-network-family in compartment ai:prod`
- `inspect compartments in tenancy`

Removed from `pons`: the two `pons-access-ci` statements and the four inventory statements for `ai:uat`
and `ai:dev`.

`pons-uat-dev`, for each of `ai:uat` and `ai:dev`:

- `read secret-bundles in compartment ai:<env> where target.secret.name = 'pons-access-ci'`
- `read instance-family in compartment ai:<env>`
- `read virtual-network-family in compartment ai:<env>`

and once: `inspect compartments in tenancy`. Seven statements in total; none names `ai:prod`.

## Login keys accepted

| Server | Today | After PR 2 | After pons's swap |
|---|---|---|---|
| `prod-app`, `prod-workers` | owner, `pons-ci` | unchanged | unchanged |
| a new uat server | owner, `pons-ci` | owner, `pons-ci-uat-dev` | same |
| `dev-dev`, running | owner, `pons-ci` | unchanged | owner, `pons-ci-uat-dev` |
| `dev-dev`, if rebuilt | owner, `pons-ci` | owner, `pons-ci-uat-dev` | same |

## Outputs

| Output of bootstrap | Change |
|---|---|
| `key_inventory` | + one entry for `pons-uat-dev`; the consumer text of `pons` names its three environments |
| `identity_policies` | + `pons-uat-dev`; `pons` narrowed |
| `pons_secret_ids` | unchanged |

No output of `prod`, `uat`, `dev` or `global` changes.
