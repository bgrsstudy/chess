# Chess backend security rollout

## Before deployment

- Back up PostgreSQL and verify a restore in isolation. Review existing Owner accounts against independently verified identities. Earlier versions marked the configured owner email verified automatically. Existing role and verification flags are preserved, so review them before enabling access.
- Use a restricted administrative process to provision or remove owners. Verify the person's email independently, match the immutable user ID, and record approval before setting the Owner role and email verification flag. Public sign-up reserves OwnerSetup__Email. The assistant also requires that configured address. Enforce MFA on administrative access through your identity provider or access gateway.
- Set Jwt__SigningKey to a unique secret generated from at least 32 random bytes, stored in the deployment secret manager. Keep it consistent across replicas. Rotate if exposed. Rotation invalidates current sessions. Development without a configured key generates a fresh key on restart.
- New passwords require 15–256 characters. Existing password hashes are upgraded at successful login. Deploy all API replicas together. Older binaries cannot verify the new v2 format, so keep a rollback build with v2 verification.
- Use HTTPS and WSS at ingress. Restrict the origin server to trusted ingress, configure explicit frontend origins and redact access_token query values, credentials and authorization headers from infrastructure logs.
- For one trusted proxy hop set Traffic__KnownProxies__0 to its actual IP address and add additional addresses with successive indices. The proxy must set client IP and protocol correctly. Without this setting, IP limits use the direct peer and users behind a proxy may share limits. Verify independent client addresses in staging. Do not trust arbitrary forwarded headers.

## Operations

HTTP limits are per API process. The defaults allow 12 login requests and 5 registrations per minute per IP. Registration and login bodies are capped at 8 KiB. Other API requests are capped at 64 KiB except avatars at 1 MiB. The game hub accepts messages up to 32 KiB. TrafficProtection.cs and GameRateFilter contain the remaining budgets.

Use upstream DDoS protection, distributed rate limits and origin connection limits. Tune budgets against expected legitimate traffic, including shared networks. Monitor HTTP 429, 401, 403 and 5xx responses, connection counts, database latency, rejected queue entries and unusual balance movements. Alert on owner changes and reconcile the journal against balances. Verify log retention and alert delivery.

Before release test registration, existing player login, authenticated matchmaking, cancellation and refunds, disconnect recovery, resignation, settlement and daily reward claims in staging with a real database. Verify client retry behavior and cross-client play. Practice records remain client-supplied legal move histories. Keep them separate from competitive payouts.
