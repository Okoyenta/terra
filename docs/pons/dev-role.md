# pons `dev` role: what terra provides and what pons installs

terra builds the dev server and its Cloudflare routes (spec 010, `stacks/dev`). Everything on the
server is pons's job: terra stops at the OS boundary, and cloud-init only installs `cloudflared` with
the server's tunnel token. This note is the contract between the two. Changing a port or hostname here
is a linked change in both repositories.

## The server terra hands over

| Item | Value |
|---|---|
| Instance | `dev-dev`, compartment `ai/dev`, VM.Standard.A1.Flex (Arm), 1 core, 6 GB memory, 50 GB disk |
| OS | Ubuntu 24.04 aarch64, user `ubuntu` |
| Inventory tags (`oracle.oci.oci` dynamic inventory) | `env = dev`, `role = dev`, `stack = dev`, `managed_by = terra` |
| Network | private IP in 10.30.1.0/24 only; no public IP; outbound internet through dev's NAT gateway; **no path to prod, MySQL or the AI PostgreSQL** |
| SSH for pons | `ssh-dev.appliedintelligent.com` through Cloudflare Access with the `dev-ci` service token, read from the dev vault secret `pons-access-ci` (output `access_ci_secret_id`) by the cloud identity `pons-uat-dev`. Login key: `pons-ci-uat-dev`. See [credentials.md](credentials.md) |
| Already installed | `cloudflared` as a service (cloud-init). **Do not manage, reconfigure or remove it**: it carries every route below |
| Power | **runs non-stop** since 2026-12-28 (no nightly stop); started and stopped only by the `dev` workflow's buttons. pons must check dev is running before a run, or start it (`dev` workflow, start) and every service must come back by itself after a boot |

terra outputs for pons (`terraform -chdir=stacks/dev output`): `server_private_ips`, `inventory_tags`,
`ssh_hostnames`, `code_hostname`, `vscode_hostname`, `tunnel_token_secret_ids` (ids only),
`access_ci_secret_id`.

## The two web interfaces

Both are reached only through the tunnel, behind Cloudflare Access for the owner's email. CI tokens
cannot open them. Each must listen on **127.0.0.1 only**: never `0.0.0.0`, never a firewall opening.

| Hostname | Tool | Local port (terra's route) |
|---|---|---|
| `https://vscode.appliedintelligent.com` | VS Code in the browser: [code-server](https://github.com/coder/code-server) (by Coder) | `127.0.0.1:8080` |
| `https://code.appliedintelligent.com` | T3 Code | `127.0.0.1:3773` (confirm the port T3 Code uses; spec 010 task T002) |

## What the `dev` role installs

### code-server (VS Code in the browser)

- **Install** the arm64 `.deb` release from GitHub (`code-server_<version>_arm64.deb`), pinned to a
  version, or the official script `curl -fsSL https://code-server.dev/install.sh | sh -s -- --version <v>`.
  Prefer the pinned `.deb` so runs are repeatable.
- **Run** as the `ubuntu` user with the packaged systemd unit: `systemctl enable --now code-server@ubuntu`.
  Enabled, so it starts again after every start of dev.
- **Configure** `/home/ubuntu/.config/code-server/config.yaml`:

  ```yaml
  bind-addr: 127.0.0.1:8080
  auth: none        # Cloudflare Access already checks the owner; a second password adds nothing
  cert: false       # TLS ends at Cloudflare; the tunnel to localhost is plain HTTP
  ```

  `auth: none` is safe **only** because the port is bound to 127.0.0.1, reached through the
  Access-protected tunnel, and closed to every other user of the server. Anyone who reaches the port acts
  as `ubuntu`. If the bind address ever changes, `auth` must change too; if another user is added, such as
  the CI runner's, wall W3 below must be in place first.
- **Extensions** come from Open VSX, not Microsoft's marketplace: most are there; Microsoft-only ones
  (Remote, Live Share, some language packs) are not. List the wanted extensions in the role and
  install them with `code-server --install-extension <id>` as `ubuntu`.
- **Data** lives in `/home/ubuntu/.local/share/code-server` (extensions, state) and the workspace
  folders; all on the 50 GB disk.

### T3 Code

- Installed and run as a systemd service enabled at boot, listening on `127.0.0.1:3773`.

### Shared tooling

- Node.js (LTS), git, and the coding agent CLIs the owner uses; build tools as needed.
- **No git credential that can push** may be on this server, whoever puts it there: uat's branch code
  shares dev's credentials, so a push credential here would lead to `main` and production (spec 011
  FR-015, [credentials.md](credentials.md)). Read-only git credentials are fine; push from elsewhere.
- Agent API keys are the owner's, put on the server by the owner or by pons from pons's own secret
  store; never from terra (terra holds no app secrets).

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

## Limits to design for

- **Memory 6 GB** for everything: code-server (~0.5–1 GB with a few extensions), T3 Code, language
  servers and agents. Set `MemoryMax=` on the services if agents crowd the editors out; the
  `dev-dev-memory` alarm fires at 90 % for 15 minutes.
- **Disk 50 GB**, the free-tier size every server now has; it cannot grow without cost. Keep caches
  (`~/.npm`, `~/.cache`) trimmed.
- **Stop button**: a soft stop (ACPI shutdown). Unsaved editor buffers can be lost; code-server keeps
  open files' state, but agents mid-run are killed. There is no nightly stop since 2026-12-28.

## Checks for the role

1. After a pons run with dev started: `systemctl is-active code-server@ubuntu` and T3 Code's unit
   are `active`; `ss -ltnp` shows 8080 and 3773 on 127.0.0.1 only.
2. In a private browser window, `https://vscode.appliedintelligent.com` asks for the Cloudflare
   login, then opens VS Code; the same for `https://code.appliedintelligent.com` with T3 Code.
3. Stop and start dev with the `dev` workflow: both come back without a pons run.
4. From dev, `nc -zv -w5 10.10.2.20 3306` times out (no path to prod's MySQL).
