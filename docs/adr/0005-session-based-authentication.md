# 0005. Server-side session authentication

- **Status:** Accepted
- **Date:** 2026-12-01
- **Related:** IAM-01 to IAM-04, [identity-and-access.md](../01-architecture/identity-and-access.md)

## Context

The web app and the API share one origin. Admins must be able to revoke access immediately (for example
when an employee leaves), and users should see and revoke their own devices. A native app may come
later.

## Decision

- Use **opaque, random session tokens**. Only a SHA-256 hash is stored in `sessions`.
- On the web, send the token as an `HttpOnly`, `Secure`, `SameSite=Lax` cookie. Expiry slides, with an
  absolute maximum lifetime.
- Later, native clients receive the same kind of token as a bearer token from the same table.
- Hash passwords with argon2id. Implement auth in-house on these primitives (a small surface: login,
  logout, reset, invite) instead of adopting an auth framework.

## Consequences

- **Positive:** instant revocation, no token-refresh complexity in the SPA, no JWT pitfalls, and the
  model works for both web and native.
- **Negative:** a database or cache lookup per request (cheap at this scale, and cacheable in Redis).
  Security-sensitive code is ours to maintain, so it needs thorough tests.

## Alternatives considered

| Option | Why not |
|---|---|
| JWT access + refresh tokens | Hard to revoke, more client complexity, and no benefit with a same-origin SPA. |
| Better Auth or another auth library | Its organization model would compete with our employment model. Can be revisited for SSO (epic INT). |
