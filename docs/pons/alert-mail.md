# Alert mail: what terra gives pons

Spec 012 (`specs/012-alert-mail`). Changing this is a linked change in both repositories.

## What terra provides

Secret `pons-alert-mail-smtp` in the production vault, readable by the production `pons` identity only:

```json
{"host": "smtp.email.eu-frankfurt-1.oci.oraclecloud.com", "port": 587,
 "username": "…", "password": "…", "from": "monitoring@alerts.appliedintelligent.com"}
```

- Connect with STARTTLS (required) and AUTH PLAIN.
- Mail is accepted only when the sender is exactly `from`.
- terra warns the owner at 80 emails in 24 hours, and when mail bounces or is dropped, by a route that does
  not use this service.

## What pons must do

1. Read the secret with the production identity at deploy time. Never copy the password into a repository,
   a log or another environment.
2. Use it for production monitoring alerts to the owner only. No customer or login mail.
3. Group alerts and limit repeats, so one fault does not send dozens of emails.
4. Report failed sending by another route, since it cannot arrive by mail.
5. Send a regular test alert. This is the only way to notice mail that is accepted and then filed as spam.
6. After a rotation, re-read the secret, reload Alertmanager, send a test alert and tell terra's owner. The
   old credential keeps working until then, except after a leak.
