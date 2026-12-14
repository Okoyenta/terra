# Brief 13: Backup heartbeats

## Goal
Have someone outside our servers notice when a backup job stops running, because a job that has died
cannot report its own death.

## What
- One Better Stack heartbeat per backup job. pons's plan has six jobs:
  - prod MySQL, staging MySQL, prod PostgreSQL and staging PostgreSQL, each nightly
  - settings exports, weekly
  - the restore drill, monthly
- Each expects a signal on its job's own schedule, with enough grace for a slow night.
- Each starts paused and is switched on separately, once its job sends signals.
- The addresses reach pons only through the prod vault. They are credentials: anyone holding one could
  fake a successful backup.
- A runbook entry that says what to do for each job, pointing to pons for the job itself.

**In scope:** everything above, reusing the existing heartbeat module.
**Out of scope:** the backup jobs and the drill (pons brief 5); checking what is inside a backup.
**Needed by:** pons brief 5.
**Open questions:**
- Whether Better Stack accepts a period as long as a month. If not, the drill needs another kind of
  reminder.
- Severity. A missed prod backup is critical; staging, settings and the drill are probably warnings.
- One vault secret per heartbeat, or one secret holding all six. One each matches today's pattern.
- The free plan allows 10. With the monitoring heartbeat this makes 7, leaving 3 for the future
  billing backups and anything else.

## Why
Oracle refuses backups on the free MySQL, so pons's nightly copies are the only real ones. The usual way
to lose data is to find, on the day it is needed, that the job stopped months ago. A check inside our own
monitoring would fail together with the server it runs on, because the backup jobs and the monitoring
share `workers`.

## Prompt for /specify
Alert the owner from outside our servers when a scheduled backup job stops reporting success. Each of
these has its own outside check: the nightly backups of the production and staging main databases, the
nightly backups of the production and staging AI databases, the weekly settings export, and the monthly
restore drill. Each check expects a signal on its job's own schedule, with a grace period that avoids
false alarms on a slow run, and emails the owner when the signal is missing. Each starts switched off and
can be switched on by itself once its job is running, without changing its address. The addresses are
treated as secrets: they reach our server-configuration repository only through the production secret
store and never appear in outputs, plans or logs. Every alert names written instructions. Done means: a
signal sent to each check is recorded; a missed signal sends an email within the grace period; checks
that are switched off stay silent; no address appears in any plan or log; and the total stays within the
provider's free allowance of ten. The backup jobs themselves are not part of this. The cost is zero.
