# Quickstart: validating the prod servers brief

This guide shows how to prove each user story. The interfaces are in [contracts/](./contracts/) and
the values in [data-model.md](./data-model.md). Applies and the proofs marked **owner** need the
owner. Agents run only checks, tests and plans (constitution, Agent Working Agreements).

## 0. Prerequisites (owner, once)

1. Commit the public SSH keys `stacks/prod/keys/owner.pub` and `stacks/prod/keys/pons-ci.pub`.
   They are public halves only.
2. In Better Stack, create the team Uptime token "terra". Store it as `BETTERUPTIME_API_TOKEN` in
   the GitHub environments `everyday-plan` and `everyday-apply`. First try a read-only token for
   `everyday-plan` (research R12).
3. Have `cloudflared` on the laptop for SSH through Access.

## 1. Local checks (anyone; no credentials)

```bash
pre-commit run --all-files          # fmt, validate, tflint, trivy (incl. TERRA-OCI-008), docs
scripts/run-tests.sh                # server, tunnel, access, uptime-monitor, dns, prod, global
bash scripts/tests/capacity-retry.test.sh
```

All pass. The tests cover US1 (limits), US2 (no public IP, IMDS), US3 (no token in boot data), US4
(Access policies), US6 (alarms, paused monitors) and US8. The retry test covers US7.

**Negative checks (US8, on a scratch branch)**: each of the following makes `run-tests.sh` or the
prod plan fail:

- raise `app.ocpus` to 2;
- set `workers.boot_gb = 154`;
- set `assign_public_ip = true` in the module;
- delete the `role` tag;
- put a literal token in the boot template.

## 2. PR 1, bootstrap → PR 2, global → PR 3, prod (research R14)

For each PR:

1. Read the plan comment.
2. Check the counts against the contracts: bootstrap `0/3/0`, global `0/0/1`, prod about 35 to add
   with nothing destroyed.
3. Merge after `checks` passes.
4. **owner**: start `apply.yml` with the root and the reviewed counts.

After PR 3's apply, confirm the `prod-alerts` subscription from its email.

## 3. Post-apply proofs (owner) → `docs/proofs/0004-prod-servers.md`

| Story | Command / action | Expected |
|---|---|---|
| US1 | `oci compute instance list -c <prod> --query 'data[].{n:"display-name",s:"shape-config"}'` | `prod-app` 1/6, `prod-workers` 1/6; boot 47/100 GB |
| US2 | `oci compute instance list-vnics --instance-id <id>` per server | `public-ip` null; `instance-options.are-legacy-imds-endpoints-disabled` true |
| US3 | `oci compute instance get --instance-id <id> --query 'data.metadata."user_data"' \| base64 -d` | a script with the secret OCID and region; no token |
| US3 | Cloudflare dashboard (read-only) or API: tunnel status | both tunnels HEALTHY, one connector each |
| US3 | `oci iam policy list -c <tenancy> --name uat-servers-policy` / `dev-servers-policy` | statements name only `ai:uat` / `ai:dev` (SC-007; a real attempt in the uat brief) |
| US4 | `ssh -o ProxyCommand='cloudflared access ssh --hostname %h' ubuntu@ssh-app.appliedintelligent.com` (and ssh-workers) | email login, then a shell, in under 1 minute |
| US4 | the same with `--service-token-id` and `--service-token-secret` from `pons-access-ci` | shell with no browser |
| US4 | `curl -sI https://ssh-app.appliedintelligent.com https://grafana.appliedintelligent.com` with no login | Access login redirect (302), never the origin |
| US5 | on app: `sudo python3 -m http.server 80` (by hand); then `curl -s https://appliedintelligent.com/ https://staging.appliedintelligent.com/` | the directory listing through Cloudflare; stop the server afterwards |
| US5 | with no test page | Cloudflare 502 origin error |
| US6 | `oci monitoring alarm list -c <prod>` | 6 alarms, severities CRITICAL/WARNING, bodies naming the runbook |
| US6 | `sudo systemctl stop cloudflared` on workers for 5 minutes, then start | `tunnel-down` email, then recovery; record the times (SC-006) |
| US6 | `oci compute instance action --action STOP` on `prod-workers` (owner, recorded as a deliberate test; `state` is not set in code, so it is not drift), then `START` | `server-down` email within 10 minutes, then it clears |
| US6 | Better Stack monitors list | 2 monitors, paused |
| spec 003 T048 | `bastion-break-glass` runbook steps 1–6 against `prod-app` | session reaches SSH, or record the fallback need |
| SC-008 | open a no-op PR touching `stacks/prod` (or run `drift.yml` by hand) | `No changes.`; drift green for global and prod |
| US7 | the apply log | either no capacity error, or the retry lines recorded |

## 4. Done when

- Every row above is recorded in the proof file with date and output (secrets redacted).
- `CLAUDE.md` "Current state" and the build guide's server, tunnel and handover sections are
  updated (cloud-init reads the vault; no `public_ip` output; tunnel tokens in the vault).
- The PR descriptions cite the uat exception and state 0 USD (FR-026).
