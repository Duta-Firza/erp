# 0014. BILO illustrations as SVG components, and the product name in one place

- **Status:** Accepted
- **Date:** 2026-12-08
- **Related:** BRD-01, BRD-02, [bilo.md](../03-design/bilo.md), [ADR 0004](0004-react-spa-pwa.md)

## Context

The owner introduced BILO, a mascot that appears on the auth pages, on Home and in the empty, error,
loading, success and notification states. No artwork exists. The reference sheets the owner shared
were AI-made examples, and BILO is to be drawn from scratch.

The illustrations need to:
- stay on-model across about ten poses;
- look sharp from 40 px to 280 px and on high-density screens;
- sit well on the light theme and the soft dark theme;
- work offline in the PWA;
- add no dependency.

The product is now called "BILO by Duta Firza". Someone else owns the BILO domain, so the name may
change. Today it is hard-coded in several places in each repo.

## Decision

- **BILO is drawn as SVG built by React components** in `erp-web/src/components/bilo/`.
  - Shared parts (head, visor, expressions, ears, sprout, body, arms, legs, props) are combined by a
    typed pose registry and rendered by `BiloIllustration`.
  - Gradient IDs are unique per instance.
  - Motion, if any, is CSS under `motion-safe`.
  - The brand mark and the app icon use the same head, exported once to `public/favicon.svg`, from
    which `pnpm gen:pwa-assets` makes the PNG icons.
- **The product name lives in one module per repo:**
  - erp-web: `src/app/brand.ts`. The PWA manifest, the push fallback title and the i18n default
    variables `{{appName}}` and `{{appFullName}}` read it;
  - erp-api: `src/platform/branding/product.ts`. Email and notification copy read it.

  A rename is a change to these two files, plus the icons if the mark changes.

## Consequences

- **Positive:**
  - one geometry for every pose, so BILO stays on-model;
  - sharp at any size;
  - no image files to precache or optimise, and it works offline;
  - details can follow the theme;
  - adding a pose is a registry entry;
  - no new dependency;
  - a rename touches two files.
- **Negative / trade-offs:**
  - hand-built vector art is simpler than a designer's raster art, with flat shading and gradients
    only;
  - changing the art means editing code;
  - emails cannot render React, so they carry no BILO for now.
- **Amendment (2026-12-08):** the owner asked for a more 3D look. The SVG gained one consistent
  lighting model, volumes, occlusion, cast shadows and up to two blur filters from `md` up, within a
  300-node budget per pose (erp-web #54). Raster 3D renders were offered as the alternative, and the
  owner chose to stay with SVG.
- **Follow-ups:**
  - a designer may later redraw BILO as SVG files that replace the parts behind the same registry and
    API;
  - export PNGs if emails or external materials need BILO.

## Alternatives considered

| Option | Why not |
|---|---|
| Raster images (PNG/WebP) per pose | No final artwork exists. Raster files blur at large sizes, need several resolutions and precache rules (`.webp` is not precached today), and every pose is a separate drawing that drifts off-model |
| Static SVG files per pose | Each file repeats the whole character, so poses drift apart and colours cannot follow the theme |
| Lottie or Rive animations | A new dependency and runtime for motion the design does not need |
| Generating images with an AI service at build time | Output is not reproducible or on-model, and it sends brand work to a third party |
