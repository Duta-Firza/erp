# 0002. NestJS + PostgreSQL + Drizzle for the backend

- **Status:** Accepted
- **Date:** 2026-12-01
- **Related:** FND-05

## Context

One developer builds and maintains the platform, and their strongest stack is TypeScript. The domain is
transactional and relational (people, organizations, ledgers, approvals) with strict tenant isolation.
An earlier internal stack review for another Duta Firza system recommended TypeScript + NestJS +
PostgreSQL + Drizzle for the same reasons.

## Decision

- **Runtime:** Node.js 24 LTS, TypeScript in strict mode.
- **Framework:** NestJS with the Fastify adapter, structured as a modular monolith (one Nest module per
  domain module).
- **Database:** PostgreSQL 18, chosen for native `uuidv7()`, RLS and mature JSON support.
- **Data access:** Drizzle ORM and drizzle-kit migrations. Raw SQL is used through Drizzle's `sql`
  template only for heavy queries and RLS DDL.
- **Validation and docs:** zod schemas (via `nestjs-zod`) for validation and OpenAPI.
- **Jobs and cache:** Redis + BullMQ. The same codebase runs in API mode and worker mode.
- **Logging:** pino with request IDs.

## Consequences

- **Positive:** one language across the stack, a large ecosystem, structure that suits agent-generated
  code, and strong relational integrity.
- **Negative:** Node uses more memory than Go. Drizzle is younger than Prisma or TypeORM. Both are
  acceptable at this scale.

## Alternatives considered

| Option | Why not |
|---|---|
| Go + PostgreSQL | Most resource-efficient, but slower to build for one developer and uses a different language from the frontend. |
| Laravel | Batteries included, but a different language from the frontend and less aligned with the owner's current stack. |
| Prisma | Weaker raw SQL and RLS ergonomics, and a heavier runtime. |
