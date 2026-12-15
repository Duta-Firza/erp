# 0018. Money as integer rupiah

- **Status:** Proposed
- **Date:** 2026-12-15
- **Related:** HRX-01, HRX-02, HRX-08, the PAY and FIN epics,
  [0002](0002-nestjs-postgresql-drizzle.md), [0007](0007-openapi-driven-typed-client.md)

## Context

Until HRX, the platform stored no money. Reimbursements (HRX-02) and business trips (HRX-08) bring
claim amounts, limits, per diem rates, advances and settlements. Payroll (PAY) and finance (FIN) will
follow, so the first representation becomes the convention for every later module.

The forces:
- **Rupiah only, for now.** Every group company pays and is reimbursed in IDR. Rupiah has a sen
  subunit on paper, but prices, receipts, payslips and bank transfers use whole rupiah.
- **Exactness.** Sums and limits must never drift. JavaScript numbers are binary floats, and
  PostgreSQL `numeric` arrives in node-postgres as a string by default.
- **Size.** Amounts stay far below 2^53 (about 9 × 10^15), the largest integer a JavaScript number
  holds exactly. A group-wide yearly total in the hundreds of billions of rupiah is about 10^12.
- **One contract.** Zod generates the OpenAPI spec, which generates the web client
  ([ADR 0007](0007-openapi-driven-typed-client.md)), so the API type of an amount is decided once.
- **Later currencies.** Trips abroad, and FIN's foreign-currency bank accounts, may need other
  currencies one day. That should not need a column rename.

## Decision

1. **Store whole rupiah as `bigint`.** Money columns are named `*_amount` (`amount`, `limit_amount`,
   `advance_amount`). They are `bigint`, never `numeric` or floating point, and are non-negative unless
   a spec says otherwise (a settlement balance can be negative).
2. **Name the currency.** A table with money has a `currency` column (`text`, default `IDR`), with a
   check constraint `currency = 'IDR'`. A future ADR can widen the check and add the minor unit
   rules. Until then, every amount in a row shares its row's currency.
3. **Read as JavaScript numbers.** Drizzle maps the columns with `bigint({ mode: 'number' })`. Zod
   schemas use `z.number().int().nonnegative().max(MAX_AMOUNT)`, with `MAX_AMOUNT` = 10^12 (one trillion
   rupiah) for a single amount, so a sum of many amounts stays exact. The API sends integers.
4. **Sum in SQL or with integers.** Totals are computed with `sum()` in SQL, cast back to `bigint`, or
   by adding integers in code. Nothing divides an amount without a rounding rule written in the spec.
   When a rule does divide (a pro-rated per diem, for example), the spec names the rounding (half up to
   the whole rupiah by default).
5. **Format only at the edges.** The web formats with
   `Intl.NumberFormat(locale, { style: 'currency', currency: 'IDR', maximumFractionDigits: 0 })`
   (`Rp 150.000` in `id`, `IDR 150,000` in `en`). Exports write plain integers in a column whose
   header names the currency, so spreadsheets can sum them. A shared money input accepts digits only
   and shows the thousands separator while typing.

## Consequences

- **Positive:**
  - exact sums and comparisons with no decimal library, in SQL, in the API and in the web;
  - one obvious convention for PAY and FIN;
  - the OpenAPI type is a plain integer, so the generated client needs no custom parsing;
  - the `currency` column makes a later multi-currency change additive.
- **Negative / trade-offs:**
  - no sen. If a statutory computation in PAY needs fractions of a rupiah (for example a tax step),
    it computes them in a higher precision internally and rounds once at the end, as its spec states;
  - `bigint` read as a JavaScript number trusts the `MAX_AMOUNT` bound. The zod bound and a check
    constraint (`amount <= 1000000000000`) guard it.
- **Follow-ups:**
  - a shared `MoneyInput` and `formatMoney` in erp-web (`src/components/`, `src/lib/`), added to the
    component inventory with HRX-02;
  - a `money` zod helper in erp-api's `src/common/`;
  - foreign currencies for HRX-08 trips abroad stay an open question in that spec.

## Alternatives considered

| Option | Why not |
|---|---|
| `numeric(15,2)` with decimal strings in the API | Exact, but every reader parses strings, the generated client types amounts as strings, and the two decimals are always zero for rupiah |
| `numeric` with a decimal library (`decimal.js`, `big.js`) | A new dependency in both repos for precision rupiah does not use |
| `bigint` in sen (minor units, ×100) | Exact and ready for fractions, but every display and input divides by 100 for a subunit nobody uses, and mistakes would be off by a factor of 100 |
| Floating-point `double precision` | Inexact: sums and limit checks drift |
| A `money` PostgreSQL type | Depends on the server's `lc_monetary`, and is discouraged for applications |
