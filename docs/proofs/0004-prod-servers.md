# Proof: prod servers, tunnels, Access and alerts (spec 004, T086)

Recorded 2026-12-08. Applies ran from `main` through CI behind `infra-prod`. The read-backs and
tests below ran from the owner's laptop (OCI CLI profile, `cloudflared` with the owner's email
login) with the owner's approval. Times are UTC. Instance, alarm, topic and tunnel IDs, the account
email and every secret are left out.

## Apply (PRs #25 → #26 → #27, then #28, #30, #31)

| Step | Run | Result |
|---|---|---|
| bootstrap apply, PR #25 | 47978528017 | 0 added, 3 changed, 0 destroyed |
| global apply, PR #26 (prod takes over the apex; old A record retired) | 47978745105 | 0 added, 0 changed, 1 destroyed |
| prod apply, first attempt | 47979067984 | failed: Cloudflare Access was not yet enabled on the account; the owner enabled Zero Trust |
| prod apply, second attempt | 47980367880 | failed: `400-InvalidParameter`, boot volume 47 GB is below OCI's minimum of 50 GB |
| prod apply after PR #28 (minimum boot 50 GB; constitution 1.1.2) | 47985838636 | 7 added, 0 changed, 0 destroyed |
| prod apply after PR #30 (servers replaced, see below) | 48021687958 | 2 added, 6 changed, 2 destroyed |
| PR #31 plan (`ignore_changes` on the boot script restored) | 48022521967 | 0 to import, 0 to add, 0 to change, 0 to destroy |

PR #29 dropped the temporary global exception for the retired apex A record (no live change).

**US7 (capacity):** each apply log shows `apply, attempt 1` and no `Out of host capacity` error, so
`scripts/capacity-retry.sh` never had to retry.

### Boot fix (PR #30)

After the 47985838636 apply both tunnels stayed down (Cloudflare error 1033 on the apex). The
serial console showed `part-001: line 21: /run/terra-boot/venv/bin/pip: Permission denied`: Ubuntu
24.04 mounts `/run` `noexec`, so the first-boot script could not run the OCI SDK from a venv there.
PR #30 moved the venv to `mktemp -d /root/terra-boot.XXXXXX`, waits for the apt lock
(`DPkg::Lock::Timeout=900`), adds a test that the script never uses `/run/`, and replaced both
servers deliberately under the `allow-destroy` label. The apex answered 502 (tunnel up, no origin)
about two minutes after the new servers launched. PR #31 restored `ignore_changes` on
`metadata["user_data"]`.

## US1, US2: servers (read-back 2026-12-08)

| Check | prod-app | prod-workers |
|---|---|---|
| Shape | VM.Standard.A1.Flex, 1 OCPU, 6 GB | VM.Standard.A1.Flex, 1 OCPU, 6 GB |
| Boot volume | 50 GB | 100 GB |
| Created | 08:41:27 | 08:41:27 |
| Public IP | none | none |
| Private IP | 10.10.1.137 (app subnet) | 10.10.2.35 (data subnet) |
| NSGs | 2 | 2 |
| Legacy IMDS endpoints disabled | true | true |
| Tags | `env=prod`, `role=app`, `stack=prod`, `managed_by=terra` | same, `role=workers` |

Totals: 2 OCPU, 12 GB, 150 of 200 GB, within the free tier.

## US3: tunnel tokens stay in the vault

| Check | Result |
|---|---|
| Boot data (`user_data`, base64-decoded) | an 85-line bash script on each server; reads the secret through the instance principal (2 references); 0 token-like strings (`eyJ…`, `TUNNEL_TOKEN=<value>`); uses `/root/terra-boot` |
| `/etc/cloudflared/tunnel.env` on workers | mode 600, owner root |
| Tunnels `prod-app`, `prod-workers` (Cloudflare Zero Trust, owner) | both Healthy |
| `prod-servers-policy` | `Allow dynamic-group prod-servers to read secret-bundles in compartment ai:prod` |
| `uat-servers-policy` | `Allow dynamic-group uat-servers to read secret-bundles in compartment ai:uat` |
| `dev-servers-policy` | `Allow dynamic-group dev-servers to read secret-bundles in compartment ai:dev` |

Each policy names only its own compartment (SC-007). A real cross-environment attempt belongs to the
uat brief.

**verify (research):** the token format `base64(json{a,t,s})` works, because both tunnels connect.

## US4: Access

| Check | Result |
|---|---|
| `curl -sI` to `ssh-app`, `ssh-workers`, `grafana` without a login | 302 to the team's `cloudflareaccess.com` login, never the origin |
| `ssh -o ProxyCommand='cloudflared access ssh --hostname %h' ubuntu@ssh-app.appliedintelligent.com` | email login, then a shell at 10:38:14: `prod-app`, cloudflared `active`, only address 10.10.1.137 |
| the same to `ssh-workers` | email login, then a shell at 10:38:31: `prod-workers`, cloudflared `active`, only address 10.10.2.35 |
| CI service token (`pons-access-ci`) | **not yet run**: waits for the pons repository, which will hold the credentials |

## US5: sites through the tunnel

| Check | Result |
|---|---|
| `https://appliedintelligent.com/`, `https://staging.appliedintelligent.com/` with no origin | Cloudflare 502 (tunnel connected, nothing listening), checked through Cloudflare's edge address |
| Test page on app port 80 | **not run**: it would publish a directory listing on the apex; done when pons deploys the first site |

## US6: alerts

| Check | Result |
|---|---|
| Alarms | 6, all enabled: `prod-app-down`, `prod-workers-down` CRITICAL; `prod-app-cpu`, `prod-app-memory`, `prod-workers-cpu`, `prod-workers-memory` WARNING |
| Alarm bodies | name the runbook, e.g. `CRITICAL: prod-workers is down: no metrics for 5 minutes. Runbook: docs/runbook.md#server-down` |
| Subscription | the owner confirmed the `prod-alerts` email subscription |
| Better Stack monitors | **owner to check**: 2 monitors, paused (`sites_monitored` off) |

### Tunnel-down test (SC-006)

On prod-workers: `systemd-run --on-active=6min systemctl start cloudflared`, then
`systemctl stop cloudflared`.

| Time | Event |
|---|---|
| 10:41:01 | cloudflared stopped |
| 10:41:01.5 | Cloudflare records `prod-workers` Down |
| about 10:41 | email `[Alert] Tunnel health changed: prod-workers`, "Tunnel prod-workers is now down" |
| 10:47:26 | cloudflared restarted by the timer; SSH through Access works at 10:47:30 |

**verify (research):** the notification fires on `TUNNEL_STATUS_TYPE_DOWN` alone.

### Server-down test

`oci compute instance action --action SOFTSTOP` on `prod-workers`, then `START`. The instance's
`state` is not set in code, so this is not drift.

| Time | Event |
|---|---|
| 10:47:57 | SOFTSTOP sent; STOPPED at 10:48:23 |
| 10:48:08 | Cloudflare records `prod-workers` Down again (expected) |
| 10:53:00 | alarm window: `CpuUtilization[1m]{…}.absent()` true for the 5-minute trigger delay |
| 10:56 | email `Alarm: OK_TO_FIRING \| CRITICAL \| prod-workers-down` from topic `prod-alerts`; alarm status FIRING at 10:56:40 |
| 10:56:52 | START sent; RUNNING at 10:57:11; SSH through Access at 10:57:31 |
| 11:01:27 | alarm back to OK (metrics flowing again) |

Email about 8 minutes after the stop, inside the 10 minutes required.

**verify (research):** agent metrics flow: the `-down` alarms were OK before the test and fired only
while the server was stopped, so `CpuUtilization` arrives from the Compute Instance Monitoring
plugin.

## SC-008: no drift

| Check | Result |
|---|---|
| PR #31 plan after the last apply | 0 to import, 0 to add, 0 to change, 0 to destroy |
| `drift.yml` run 48045279369, by hand, after both tests (11:00) | `global` and `prod` both clean |

## Not yet proved

- **CI login with the service token:** when the pons repository exists.
- **Spec 003 T048, bastion session against `prod-app`:** the bastion's allow-list is the placeholder
  `192.0.2.1/32`, so a session needs the `bastion-break-glass` runbook (a prod change). Left for a
  separate, approved run.
- **Tunnel token updated in place (research verify):** no rotation has happened yet; proved at the
  first rotation.
- **Better Stack monitors paused:** owner check in the Better Stack dashboard.
