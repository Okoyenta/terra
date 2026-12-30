# Contract: `docs/pons/credentials.md`

Wording to publish at the end of the document. Links are written for the published place.

<!-- begin section -->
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
<!-- end section -->
