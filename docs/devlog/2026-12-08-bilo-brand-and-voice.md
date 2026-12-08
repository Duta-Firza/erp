# 2026-12-08 — BILO by Duta Firza: mascot, Navy accent and the friendly professional voice

- **Phase:** cross-cutting brand and experience.
- **Features:** BRD-01 (BILO visual identity) and BRD-02 (friendly professional voice), both done.
- **Repos touched:** erp, erp-api, erp-web

## Done
- **Specs:** [bilo.md](../03-design/bilo.md) (BRD-01) and [voice-and-tone.md](../03-design/voice-and-tone.md)
  (BRD-02), approved by the owner on 2026-12-08 through the plan. Also
  [ADR 0014](../adr/0014-bilo-illustrations-as-svg-components.md): BILO as SVG components, and the product
  name in one place. The new catalog prefix is BRD, because the docs checker expects three letters.
- **erp-web #50 (foundation):**
  - BILO drawn from scratch as SVG components, with 12 registry poses: welcome, happy, notification,
    empty, error, loading, thinking, tip, offline, security, search and mark;
  - the Navy accent (13.15:1 in light) and a cyan-blue accent in dark (`#57b8e3`, 7.41:1);
  - the decorative brand tokens;
  - the BILO head as the brand mark, favicon and PWA icons;
  - `src/app/brand.ts` with "BILO by Duta Firza";
  - BILO in the error, no-access, offline and not-found states;
  - the auth pages with `BiloHero`, and `BiloLoading` as the app's pending screen;
  - the dev-only brand guideline page at `/dev/brand`.
- **erp-api #57:**
  - the friendly voice in the 13 notification types, the 6 emails, the push test message and the
    localized details;
  - `src/platform/branding/product.ts`;
  - Navy email buttons;
  - `voice.spec.ts`, which guards the voice and the privacy of public variants.
- **erp-web #51 and #52:** every `id` locale string rewritten to "kamu", with English refreshed. Also:
  - BILO on every page-level empty state, with `search` for empty searches and `happy` for "Semua
    beres!";
  - `BiloSuccess` for import and bulk results;
  - the Home greeting, with the time of day, first name and pending approvals;
  - BILO `thinking` for the not-an-employee state.
- **erp-web #53:** the API client regenerated for the new API title. Comments only.
- **Visual check** on the owner's dev server: login at 390 and 1280 px, Home with the greeting in light
  and dark, and the empty approvals inbox ("Semua beres!").

## Decisions
- **Product name: "BILO by Duta Firza", short "BILO".** Someone else owns the BILO domain, and the name
  may change. The planned addresses are subdomains such as `bilo.dutafirza.com` or `bilo.df18.co.id`.
  A rename touches `src/app/brand.ts` in erp-web and `src/platform/branding/product.ts` in erp-api.
- **Meaning and tagline:**
  - in Indonesian, "Bisnis · Integrasi · Layanan · Operasional";
  - in English, "Business Integration & Lifecycle Operations";
  - the tagline is "Teman kerja andalanmu" / "Your go-to work buddy", chosen over "Your Business
    Buddy", which sounded too formal.
- **"kamu" replaces "Anda"** in the UI, notifications and emails. This reverses the 2026-12-01 rule.
  Important information stays precise.
- **BILO is drawn from scratch.** The owner's sheets were AI-made examples. The sprout stays green, the
  only colour outside the palette.
- **Navy is the primary accent.** The neutrals and status colours are unchanged.
- **The brand guideline page stays dev-only for now.** It is built to move to a signed-in or public
  route later. A public `/brand` needs `BRAND` in ORG-02's reserved codes.

## Open questions
- **Opening `/dev/brand`:** whether and when to open it to employees or the public.
- **Final artwork:** a designer may later redraw BILO as SVG files behind the same registry.
- **BILO in emails:** emails carry no BILO yet. That needs exported PNGs.
- **Repository visibility:** the repositories are still public for GitHub Actions. They go back to
  private once billing is fixed.

## Problems and notes
- **Owner's checkout:** the owner's dev server runs from the main checkout, which the agents never
  touch, so the new look did not appear until `erp-web` and `erp-api` were fast-forwarded to `main`.
  After merges, fast-forward the main checkouts so the dev servers show the change.
- **Badge tint:** a Navy panel holding status badges needs `bg-primary/4`. At 5%, the success badge
  text was 4.49:1.
- **Shared strings:** the two copy PRs ran in parallel on separate namespaces. Tests in one module that
  asserted `common` strings were updated in the second PR after its rebase.

## Next step
- **Phase 4** (OPS-04 to OPS-07), or OPS-01 to OPS-03 when the owner wants a server.
- **Before rollout:** HR checks the leave templates, and the repositories go back to private.
