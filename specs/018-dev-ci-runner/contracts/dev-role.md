# Contract: `docs/pons/dev-role.md`

Wording to publish. Links are written for the published place.

Replaces the paragraph that starts "`auth: none` is safe":

<!-- begin auth -->
  `auth: none` is safe **only** because the port is bound to 127.0.0.1, reached through the
  Access-protected tunnel, and closed to every other user of the server. Anyone who reaches the port acts
  as `ubuntu`. If the bind address ever changes, `auth` must change too; if another user is added, such as
  the CI runner's, wall W3 below must be in place first.
<!-- end auth -->

New section, before "Limits to design for":

<!-- begin section -->
## The CI runner for fabrica

Spec 018 (`specs/018-dev-ci-runner`), for pons brief 10. pons may install **one** GitHub Actions runner on
dev, registered to fabrica only. Installing, running, updating and removing it is pons's work. terra adds
no server, address, route, port or secret for it.

- **fabrica only.** pons and terra must never get a runner: they are public, and any stranger's pull
  request could run on dev. fabrica must be **private before** the runner is registered, and the runner
  removed before fabrica is ever made public.
- **dev only.** uat runs the same role but must never register a runner, rehearsals included.
- **Credentials**: only the two in [credentials.md](credentials.md#the-ci-runner-on-dev), which also says how
  the runner is registered.
- **Jobs**: which ones may use it is fabrica's side, [ci-runner.md](../fabrica/ci-runner.md).

### Walls

The runner and its jobs run as their own user, `<runner>` below, used for nothing else. That user must not
reach any of these. How each is closed is pons's choice, and all must hold before the runner is registered.

| # | Not reachable by the runner's user | Why |
|---|---|---|
| W1 | Administrator rights: no `sudo`, no group that gives them (`sudo`, `docker`, `lxd`, `adm`) | They open everything below |
| W2 | `/home/ubuntu` | The owner's work, sign-ins and git token |
| W3 | The editors, `127.0.0.1:8080` and `127.0.0.1:3773` | code-server asks for no password: a job that opens it acts as `ubuntu`. **A separate user does not close this** |
| W4 | The server's cloud identity, `169.254.169.254` | It can read dev's tunnel token from the vault. **A separate user does not close this** |
| W5 | `cloudflared`: its service, `/etc/cloudflared` and its token | It carries every route to dev |
| W6 | Memory beyond its own ceiling | A build must not freeze the editors |
| W7 | prod, MySQL and the AI PostgreSQL | Already true of dev; keep it so |

Closing W4 must not break name lookups, which Oracle serves from the same address on port 53.

### Limits

- **Memory**: one ceiling for the runner and its jobs together, apart from the editors'. All ceilings on dev
  together must leave room within 6 GB for the operating system and `cloudflared`. The figures are pons's; if
  the current split has no room, it must change.
- **Processor and disk** are shared with the editors, with no ceiling required here. Clean up after jobs.
- **Network**: outbound only, through dev's NAT gateway.
- **Version**: pons may pin it. GitHub stops sending jobs to a runner more than 63 days behind a newer version.
- **Boot**: it comes back by itself after a boot, like every service here. Jobs wait while dev is stopped, and
  fail after 24 hours.
- **Left to pons**: the labels (tell fabrica), one job at a time or more, cleaning up between jobs, and whether
  dev gets a local database for tests. Docker stays off dev: its group is an administrator right (W1). The
  runner stays registered between jobs, as registering for each job needs a credential that can add runners.

### Checks for the runner

Run on dev as `ubuntu`. Run the W3 and W4 commands without `sudo -u <runner>` too: they must answer there,
or the refusal proves nothing.

| Wall | Command | Expected |
|---|---|---|
| W1 | `sudo -l -U <runner>`; `id <runner>` | not allowed to run sudo; none of the groups above |
| W2 | `sudo -u <runner> ls /home/ubuntu` | permission denied |
| W3 | `sudo -u <runner> curl -sS -m 5 http://127.0.0.1:8080`; the same for 3773 | refused or timed out |
| W4 | `sudo -u <runner> curl -sS -m 5 -H 'Authorization: Bearer Oracle' http://169.254.169.254/opc/v2/instance/` | refused or timed out |
| W5 | `sudo -u <runner> ls /etc/cloudflared`; `sudo -u <runner> systemctl --no-ask-password reset-failed cloudflared` (harmless if the wall is missing; never test with `stop`) | both denied |
| W6 | a test job that uses memory past the ceiling | the job is stopped; both editors keep answering |
| W7 | `sudo -u <runner> nc -zv -w5 10.10.2.20 3306` | times out |
| Network | `ss -ltnp` before and after installing the runner | no new listening port |

Record the results in pons's proofs.
<!-- end section -->
