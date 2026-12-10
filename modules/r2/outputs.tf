# Contract: specs/008-r2-backups-pages/contracts/r2-and-pages-modules.md. No credential here: the
# keys are bootstrap's vault secrets.

output "bucket_names" {
  description = "Map of store key (prod, staging) to bucket name."
  value       = { for k, b in cloudflare_r2_bucket.this : k => b.name }
}

output "endpoint" {
  description = "The account's S3-compatible R2 endpoint."
  value       = "https://${var.account_id}.r2.cloudflarestorage.com"
}

output "retention" {
  description = "Map of store key to its expiry and lock days (lock_days null when unlocked)."
  value       = { for k, s in var.stores : k => { expire_days = s.expire_days, lock_days = s.lock_days } }
}
