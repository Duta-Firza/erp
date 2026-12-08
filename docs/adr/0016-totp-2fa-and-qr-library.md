# 0016. TOTP 2FA and the QR library

- **Status:** Accepted
- **Date:** 2026-12-08
- **Related:** OPS-05, IAM-01, IAM-04, [0005](0005-session-based-authentication.md),
  [0011](0011-spreadsheet-import-libraries.md), [0013](0013-web-push-notifications.md)

## Context

OPS-05 adds two-factor authentication. The earlier decision
([identity-and-access.md](../01-architecture/identity-and-access.md)) is TOTP, required for admin
roles: every group role, plus `company_admin` and `hr_admin` in any company.

The pieces:
- **TOTP** (RFC 6238 on RFC 4226): an HMAC of the current 30-second step with a shared secret,
  truncated to 6 digits;
- **enrollment:** the secret reaches the authenticator app through an `otpauth://` URI, usually shown as
  a QR code, with the base32 key as a manual fallback;
- **storage:** the server must keep the secret readable to check codes, so it cannot be hashed like a
  password;
- **recovery:** one-time recovery codes for a lost phone.

Constraints:
- `node:crypto` already has HMAC-SHA-1 and AES-256-GCM;
- nothing in the stack draws a QR code;
- the web bundle is under a budget (OPS-07);
- the project prefers small, maintained, MIT-style libraries, pinned exactly
  ([ADR 0011](0011-spreadsheet-import-libraries.md), [ADR 0013](0013-web-push-notifications.md)).

## Decision

1. **TOTP is written in-house** on `node:crypto`, in `src/iam/mfa/totp.ts`:
   - HMAC-SHA-1, 6 digits, a 30-second step, a 20-byte random secret in base32;
   - one step of drift either way, checked in constant time;
   - a per-user `last_used_step`, so a code is accepted at most once.
   
   These parameters work with every common authenticator. It is about 50 lines, tested against the
   RFC 6238 test vectors.
2. **The QR code is drawn by the API** with [`qrcode-generator`](https://github.com/kazuhikoarase/qrcode-generator),
   pinned exactly, and returned as an SVG data URL in the setup response.
   - **At adoption (2026-12-08):** version 2.0.4, MIT, no dependencies, bundled TypeScript types, and
     dual CommonJS and ESM builds since 2.0. About 10.8 million downloads a week, from the author of the
     original JavaScript QR library.
   - **Why the API:** the secret reaches the browser anyway (the manual key), so drawing the code on the
     server reveals nothing more. The web bundle gains nothing. A future native app gets the same
     image. The CSP already allows `img-src data:`.
3. **Secrets are encrypted at rest** with AES-256-GCM:
   - a random 12-byte IV per seal, and the user ID as additional authenticated data;
   - the key is `MFA_ENCRYPTION_KEY` (32 bytes, base64), required in production;
   - `MFA_ENCRYPTION_KEY_PREVIOUS` and `pnpm cli mfa:rotate-key` handle rotation, and a `key_id` per row
     names the key that sealed it.
4. **Recovery codes:**
   - 10 per set, 10 characters of Crockford base32 each;
   - stored as argon2id hashes with the existing `PasswordHasher` (`@node-rs/argon2`), so no key is
     involved and a rotation does not touch them;
   - shown once, and single use.
5. **Sign-in:** after the right password, a user with 2FA gets a 5-minute challenge, an `HttpOnly`,
   `SameSite=Strict` cookie scoped to `/api/v1/auth/mfa`, instead of a session. The session is created
   only after a valid code or recovery code. The second factor's attempt limits and lock mirror the
   login limiter.
6. **Admins without 2FA:** their sessions are restricted to the setup endpoints (`403`
   `MFA_SETUP_REQUIRED`) until they set it up. Setting it up revokes the user's other sessions.

## Consequences

- **Positive:**
  - one small dependency, with no transitive packages and no browser code;
  - a stolen password alone no longer opens an admin account, and a stolen database alone reveals
    neither the TOTP secrets nor the recovery codes;
  - the in-house TOTP is small enough to read in one sitting, and the RFC vectors pin its behaviour.
- **Negative / trade-offs:**
  - **We own security-sensitive code.** The TOTP check, the replay rule and the encryption need careful
    review and tests. The RFC vectors and a decoding test of the QR code reduce the risk.
  - **The encryption key becomes critical:** losing it disables every 2FA, and leaking it with a
    database copy exposes the secrets. It needs its own backup, apart from the database backups.
  - **SHA-1 HMAC** is the de facto TOTP standard. Its use in HMAC is not affected by SHA-1's collision
    weakness. Stronger algorithms are poorly supported by authenticator apps.
  - **Checking a recovery code** costs up to 10 argon2 verifications (about half a second). That is
    acceptable for a rare, rate-limited action.
- **Follow-ups:**
  - add `MFA_ENCRYPTION_KEY` to `.env.example` and to the OPS-01 secrets list, with its separate
    backup;
  - make NTP time sync an OPS-01 checklist item;
  - record the new session revocation reasons in [identity-and-access.md](../02-product/modules/identity-and-access.md);
  - when the native app arrives, return the challenge token in the body instead of a cookie.

## Alternatives considered

| Option | Why not |
|---|---|
| `otpauth` 9.6.0 (MIT, no dependencies, about 4.7 million downloads a week) | Well maintained and a fine fallback, but TOTP itself is a few lines on `node:crypto`. Writing it keeps the code we depend on small and visible. |
| `otplib` 13.6.0 | The same argument, with more surface (HOTP, plugins) than we need. |
| `qrcode` 1.5.4 (about 46.6 million downloads a week) | The most used, but it brings `pngjs`, `dijkstrajs` and `yargs` (for its command line), and its last release was in August 2024. |
| `uqr` 0.1.3, `lean-qr` 2.7.4 | No dependencies and small, but `uqr` is mostly a transitive dependency with rare releases, and `lean-qr` has a much smaller user base. |
| Drawing the QR code in the browser | Puts a QR encoder in the web bundle, for no security gain, because the secret is shown to the user anyway. |
| WebAuthn passkeys instead of TOTP | Stronger and phishing-resistant, but support on the mid-range Android phones and shared devices used by field staff is uneven, and recovery is harder to explain. A later step, next to TOTP. |
| SMS or WhatsApp codes | Cost per message, weaker (SIM swap), and a phone-number dependency. Not chosen by the owner. |
| Hashing recovery codes with HMAC and a server key | Fast lookups, but tied to the encryption key, so a key rotation would invalidate every code set. |
