# Data Model: Dev Runs fabrica's Checks

Nothing is stored. These are the things the contract documents define.

## Runner

| Field | Rule |
|---|---|
| repository | fabrica only; private while the runner exists |
| server | `dev-dev` only; never uat, prod or a rehearsal |
| user | its own; no administrator rights; used for nothing else |
| memory | its own ceiling, shared by the runner and its jobs |
| network | outbound only |

**States**: installed (pons) → registered (owner, fabrica private) → removed (before fabrica is made public).

## Credential

| Credential | On dev for the runner? |
|---|---|
| Runner's registration | allowed |
| Job token, `contents: read` | allowed, for the job |
| Registration code | typed once by the owner; never stored |
| Anything that can add runners | forbidden |
| Job token with any write right | forbidden |
| Image publishing login (`registry-publish`) | forbidden |
| Release bot's credential (`fabrica-release`) | forbidden |
| Cloudflare Pages deploy token | forbidden |
| pons's or terra's cloud keys, login keys, Access tokens, `SOPS_AGE_KEY` | forbidden |
| Any other secret of fabrica | forbidden |

## Wall

| Wall | What the runner's user must not reach |
|---|---|
| W1 | administrator rights, or a group that gives them |
| W2 | `/home/ubuntu` |
| W3 | the editors: 127.0.0.1:8080 and 127.0.0.1:3773 |
| W4 | the server's cloud identity: 169.254.169.254 |
| W5 | `cloudflared`: its service, files and token |
| W6 | memory beyond its ceiling |
| W7 | prod and its databases (already true of dev) |

## Job

| Job | Where |
|---|---|
| Lint, type checks, unit tests | dev allowed |
| Needs any secret or write right | GitHub's runners |
| Builds or publishes an image or site | GitHub's runners |
| Release bot | GitHub's runners |
