<!-- Title: the real-world change, e.g. "Add workers server (1 OCPU, 6 GB)". One stack per PR where possible. -->

## Change

<!-- What changes in OCI or Cloudflare, and why. -->

## Cost

<!-- Monthly cost this adds, or "0 USD". -->

## Plan reviewed

<!-- Per root: the counts from the plan comment, "N to import, N to add, N to change, N to destroy". -->

## allow-destroy

<!-- Only if the plan destroys or replaces anything in prod: why, and the rollback path (runbook allow-destroy). -->

## Server-level change

<!-- Network, firewall, image, boot step, server module or stacks/uat (scripts/server-level-paths.txt). -->

- [ ] Not server-level
- [ ] Server-level, tested on uat at the head commit (runbook uat-test):
      uat create run: <link>; pons run on uat: <link>
