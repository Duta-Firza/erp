# Vision

## Problem

Duta Firza Group runs several business lines. Each one operates like its own company, with its own
employees, rules and admins. Attendance, leave and other HR and business processes are handled
separately in each company, often by hand, with no shared view at group level. Employees often work
remotely or in the field, which makes attendance hard to verify.

## Goal

Build one ERP platform for the whole group where:

- the **group** sets up and oversees all companies from a single place;
- each **company** runs with its own rules, employees and admins, fully isolated from the other
  companies;
- one **person** uses a single account even when they hold positions in several companies;
- employees handle daily self-service tasks (attendance, leave and later more) from their phones in an
  app-like experience;
- managers and HR approve requests and monitor their teams from any device.

## Principles

1. **One platform, many companies.** Every feature is multi-tenant from day one. Company-specific
   behavior comes from configuration, not code forks.
2. **Person-centric identity.** One account per person, with employments per company.
3. **Mobile-first, app-like.** Employee flows are designed for phones first: a bottom tab bar, no
   horizontal scrolling, and touch-friendly controls. Tablet and desktop layouts are first-class too.
4. **Configurable, with sensible defaults.** Policies such as schedules, leave rules and approval chains
   are set per company, seeded with defaults based on Indonesian practice.
5. **Build shared engines once.** Approvals, notifications, files and audit logging are platform
   services that every module reuses.
6. **Auditable and private by design.** Every change is traceable. Personal data, especially location,
   is collected minimally and handled under UU PDP.
7. **Minimal, clean, modern UI.** Show less, and make the primary action obvious.
8. **Documented for agents.** Everything an AI agent needs to continue the work lives in this repository.

## Initial companies

The codes below are working assumptions. The owner will confirm them in Phase 1 (ORG-02).

| Code | Company | Notes |
|---|---|---|
| DF | Duta Firza | |
| DF18 | Duta Firza Mulia | Brand "DF18" |
| DFT | Duta Firza Technology | |
| DSAI | Data Sumber Analitika Indonesia | Brand "Analitika" |
| ADIGSI | ADIGSI | |

If the holding employs staff directly, it is registered as a company too (for example `DFG`).
