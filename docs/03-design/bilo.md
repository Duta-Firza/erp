# BILO — Brand Identity and Illustration System (BRD-01)

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-08

BILO is the platform's mascot and digital work buddy. It makes the platform feel friendly, modern and
easy to use without losing the professional feel of a business platform. BILO greets people, explains
states and gives feedback. It is a colleague who helps, not a chatbot that keeps talking, and not a
decoration on every page.

The voice that goes with BILO is in [voice-and-tone.md](voice-and-tone.md) (BRD-02). The decision to
draw BILO as code is [ADR 0014](../adr/0014-bilo-illustrations-as-svg-components.md).

## Identity

| | |
|---|---|
| Product name | **BILO by Duta Firza**. Short name: **BILO** |
| Meaning (Indonesian) | **B**isnis · **I**ntegrasi · **L**ayanan · **O**perasional |
| Meaning (English) | **B**usiness **I**ntegration & **L**ifecycle **O**perations |
| Tagline | "Teman kerja andalanmu" (`id`) · "Your go-to work buddy" (`en`) |
| Brand message | "Satu platform untuk menghubungkan seluruh aktivitas perusahaan." |
| Personality | Friendly, Helpful, Smart, Reliable, Playful |

**The four letters:**

| Letter | Area | What it covers |
|---|---|---|
| **B** | Bisnis | Clients, sales, projects and business activity |
| **I** | Integrasi | Connecting data, departments and processes |
| **L** | Layanan | HR, employees, procurement and internal needs |
| **O** | Operasional | Workflow, approvals, finance and administration |

**Owner decisions (2026-12-08):**
- **The product is called "BILO by Duta Firza".** Someone else owns the BILO domain, and the name may
  still change, so the name lives in one place per repo:
  - erp-web: `src/app/brand.ts`;
  - erp-api: `src/platform/branding/product.ts`.

  The planned addresses are subdomains such as `bilo.dutafirza.com` or `bilo.df18.co.id`. The
  repositories keep their names (`erp`, `erp-api`, `erp-web`).
- **The tagline is "Teman kerja andalanmu".** It was chosen over "Your Business Buddy", which sounded
  too formal. It is translated, so it lives in i18n (`common:app.tagline`).
- **BILO is drawn from scratch.** The reference sheets the owner shared were AI-made design examples,
  not final art.
- **The primary accent becomes Navy.**

## Character

BILO is a small, friendly robot with chibi proportions: the head is about 55% of its height.

| Part | Look |
|---|---|
| Head | A rounded white helmet with silver shading |
| Face | A navy visor (Navy with a deeper gradient) with a small glare. Eyes and mouth are white or cyan shapes |
| Ears | Headphone-like discs in cyan, with navy rims |
| Sprout | A two-leaf sprout on top of the head, in green. It is the only colour outside the palette, kept from the reference because it says "growth". One constant changes it |
| Body | A short white body with a bold **coral B** on the chest |
| Arms and legs | Cyan sleeves, navy legs, white mitten hands and shoes |
| Ground | A soft shadow under the feet |

**Expressions:** happy (^ ^), wink, curious (o o), thinking (eyes up), apologetic (droopy eyes and a
sweat drop), sleepy, focused.

**Do:**
- use the registry poses as they are;
- keep BILO's colours and proportions;
- give BILO room: it sits next to the text, never behind it.

**Don't:**
- recolour, stretch, rotate or crop BILO;
- draw new characters or "friends" for BILO;
- put the coral anywhere else on BILO than the B;
- add BILO to a page only to fill space;
- put text on top of BILO.

## Palette — Balanced

| Colour | Hex | Role | Limits |
|---|---|---|---|
| Navy | `#102D68` | The identity colour: the primary accent in the light theme, text on brand surfaces, BILO's visor | Dominant |
| Cyan | `#12A9D6` | Technology and interaction: the primary accent in the dark theme, active details, BILO's ears and sleeves, illustration backdrops | On white it is 2.7:1, so it is never text or the only state cue in the light theme |
| White | `#FFFFFF` | Backgrounds and BILO's body | — |
| Silver | `#B9C4D4` | BILO's shading and details, subtle brand surfaces | Decoration only |
| Orange | `#FFAA28` | Highlights, ideas and positive moments: sparkles, the bell, the lightbulb | A fill or icon, never text on white |
| Coral | `#F15C54` | The B on BILO's chest, and the small alert badge in the `error` pose | An accent only. Coral is not a Duta Firza brand colour yet. The UI's destructive colour stays red |

Rules:
- Navy stays dominant, and cyan adds the modern touch.
- Orange and coral are small accents.
- Never use every colour at once in one component.
- Neutrals (zinc) and status colours (success, warning, destructive, info) do not change.

### UI tokens

| Token | Light | Dark | Use |
|---|---|---|---|
| `--primary` / `--primary-foreground` | Navy `#102D68` / white | A cyan-blue tuned from `#12A9D6` / `#1e1e21` | The accent: primary buttons, active navigation, links |
| `--ring` | = `--primary` | = `--primary` | Focus indicator |
| `--brand-navy`, `--brand-cyan`, `--brand-silver`, `--brand-orange`, `--brand-coral` | The palette | The palette, with the cyan surfaces dimmed | BILO, brand surfaces and highlights only, never text below AA |

The measured contrast ratios are in [design-principles.md](design-principles.md#colors).

## Illustration system

BILO is drawn as an SVG React component built from shared parts, so every pose is on-model, sharp at
any size and needs no image files ([ADR 0014](../adr/0014-bilo-illustrations-as-svg-components.md)).

- **Parts:** `erp-web/src/components/bilo/` holds:
  - the shared SVG parts (head, visor, expressions, ears, sprout, body with the B, arms, legs, shadow
    and props);
  - the pose registry;
  - `BiloIllustration`.
- **Usage:** `<BiloIllustration pose="empty" size="md" />`.
  - It is decorative (`aria-hidden`) unless it gets a `title`.
  - Gradient IDs are unique per instance (`useId`).
- **Sizes:**

  | Size | Pixels | Typical use |
  |---|---|---|
  | `xs` | 40 | Inline next to text |
  | `sm` | 72 | Error, offline and no-access states; auth pages on phones |
  | `md` | 128 | Page-level empty states, success panels |
  | `lg` | 200 | The login hero on tablets |
  | `xl` | 280 | The login hero on desktop |

- **Adding a pose:** add a registry entry, plus a new part if it needs a new prop. No component
  changes are needed.
- **Files:** `palette.ts` (with the sprout green in `SPROUT_GREEN`), `defs.tsx` (gradients, with IDs
  from `useId`), `parts.tsx`, `poses.tsx` (the registry) and `bilo-illustration.tsx`.
- **The dark theme** uses a slightly lighter navy on BILO's body parts and a thin light edge on the hips
  and legs, so they stay visible on dark surfaces. The visor and the app icon are the same in both
  themes.

### Pose registry

| Identifier | Pose | Use case |
|---|---|---|
| `welcome` | Waving, wink, orange sparkles | Login, activation, onboarding |
| `happy` | Arms up, confetti | Success, greeting, "all done" |
| `notification` | Holding an orange bell with a dot | Notifications, reminders, the push prompt |
| `empty` | Holding an empty clipboard, curious | Empty lists on first use |
| `error` | Sitting, apologetic, coral alert badge | Load and save errors, invalid links |
| `loading` | Holding a mug, calm, gentle bob | Initial loading and long processes |
| `thinking` | Hand on chin, question mark | Help and information |
| `tip` | A lightbulb, bright face | Tips |
| `offline` | Sleepy, wifi-off sign | No connection |
| `security` | Holding a shield with a lock | No access, session expired, security pages |
| `search` | Holding a magnifying glass | Searches and filters with no results, not found |
| `mark` | Head only | Brand mark, app icon |

## Components

The existing state components carry BILO, so there is one API per job:
- **`EmptyState`** gains `illustration` (a pose) and `size`.
  - With a pose, BILO replaces the icon circle.
  - Without one, the icon stays. This is the compact form for cards and panels.
- **These show BILO at `sm` by default.** `compact` keeps the icon:
  - `ErrorState`: `error`;
  - `NoAccessState`: `security`;
  - `OfflineState`: `offline`;
  - the not-found page: `search`;
  - the session error page: `error`.
- **New components:**
  - `BiloGreeting`: the Home greeting;
  - `BiloLoading`: full-screen or inline;
  - `BiloSuccess`: result panels;
  - `BiloHero`: the auth pages.

## Where BILO appears

| Place | Pose and size | Notes |
|---|---|---|
| Login | `welcome`. `xl` beside the form from 1024 px, `sm` above the title below that | "Halo! Selamat datang kembali." The form stays above the fold on phones |
| Forgot password | `notification` | — |
| Reset password | `security` | — |
| Sign-in step 2 (two-step verification) | `security` | OPS-05 |
| Forced 2FA setup (`/two-factor-setup`) | `security` as the hero | OPS-05. Security copy stays precise |
| Activate account | `welcome`, then `happy` | — |
| Invalid or expired links | `error` | — |
| Initial app loading | `loading`, full screen | Shown only after about 400 ms, so there is no flash |
| Home | `BiloGreeting` with BILO `welcome` `sm` | "Selamat pagi/siang/sore/malam, {first name}!" in the device's local time (pagi from 04:00, siang from 11:00, sore from 15:00, malam from 18:00). One context line: "Ada {n} pengajuan yang menunggu persetujuanmu." with "Buka Persetujuan" when the user can approve and something is waiting, else "Semoga harimu lancar!" |
| Page-level empty lists | `empty`, `md`, with a CTA when there is an action | Message per module, never one generic text. The CTA in the empty state shows on desktop only; phones already have it in the sticky action bar |
| Searches and filters with no results | `search` | — |
| Approvals inbox with nothing waiting | `happy` | "Semua beres!" |
| Load errors (`QueryStates`) | `error`, `sm` | Says what happened and offers a retry |
| No access | `security`, `sm` | — |
| Offline | `offline`, `sm` | The offline banner stays text only |
| Not found | `search` | — |
| Result moments | `BiloSuccess` (`happy`, `md`) | The employee import and opening-balance import results, the leave bulk grant result, and the bulk approval summary when every request succeeded. Activation ends with a toast, because the page navigates away |
| Push prompt card | `notification`, `xs` | — |
| Notification centre (`/notifications`) | `notification` when there is nothing yet, `happy` when nothing is unread, `md` | The bell panel keeps the icon |
| Not an employee (attendance, leave, the correction form) | `thinking`, `sm` | With a hint to contact HR |
| Company unavailable | `search` when not found, `security` when there is no access | — |
| Bantuan articles (`/help/$articleId`, HelpSheet) | The article's pose at `sm`; at most one pose per step at `xs`; `tip` at `xs` beside tips | OPS-06. Poses come from the article data, and a content test keeps them in the registry |
| Bantuan home (`/help`) | `tip`, `xs`, beside the tip line; `search` when a search finds nothing | OPS-06 |
| "Masukan saya" with no items, the group feedback inbox with no items | `empty` | OPS-06 |
| A feedback item that is not found | `search`, `sm` | OPS-06 |
| A page that fails to load or render | `error` (RouteErrorPage, through ErrorState) | OPS-04 |

**BILO does not appear in:**
- form validation, which stays inline text;
- button loading, which stays a spinner;
- list loading, which stays skeletons;
- toasts, which stay text with an icon;
- tables, cards and panels with little room, where the icon form is used;
- urgent or important notifications, where the information comes first;
- "Status sistem" (`/group/system`), an operations page where the status badges carry the meaning.

## Accessibility and motion

- **Decorative by default.** BILO is decorative, and the text next to it carries the meaning, so it
  meets WCAG 2.2 AA in both themes.
- **Motion:**
  - only a subtle blink or bob on `welcome` and `loading`, and only under `motion-safe`;
  - nothing loops forever outside loading;
  - `prefers-reduced-motion` stops everything.
- **Layout:** the illustrations scale with their container, and no layout overflows at 360 px.

## Brand guideline page

The page lives at **`/dev/brand`**, next to the component gallery, behind the same development flag
(owner decision, 2026-12-08). It may later open to employees or the public.

It is a self-contained page in `erp-web/src/modules/brand/` with its own i18n namespace `brand`, and
needs no company or session data. Moving it to a signed-in route, or to a public `/brand`, is
therefore a routing change. A public `/brand` also needs `BRAND` in ORG-02's reserved codes.

It renders, with the real components:
1. the identity and tagline;
2. the meanings and the four letters;
3. the personality;
4. the character and the do and don't rules;
5. the pose registry;
6. the palette and the UI tokens;
7. the voice and tone;
8. live usage examples;
9. the name and the app icon.

## Implementation notes (2026-12-08)
- **Web foundation:** erp-web #50.
  - The pose registry has 12 entries: the table above plus `mark`. `tip` became a pose of its own
    rather than a variant of `thinking`.
  - `src/app/brand.ts` also exports `APP_DESCRIPTION`. `vite.config.ts` fills `index.html` from it.
    The push fallback title is `APP_NAME` ("BILO").
  - `brand-mark.tsx` draws BILO's head on Navy. A unit test keeps `public/favicon.svg` identical to it:
    regenerate with `UPDATE_FAVICON=1 pnpm test brand-mark`, then `pnpm gen:pwa-assets`.
  - `EmptyState` takes `illustration` and `illustrationSize`. `ErrorState`, `NoAccessState` and
    `OfflineState` show BILO at `sm` and take `compact`, which `QueryStates` passes on. Pickers, the
    user search dialog, the notification popover and the Today card use `compact`.
  - The `_app` route's pending component is `BiloLoading`, with `pendingMs` 400 and `pendingMinMs` 600.
  - **Auth pages:** from 1024 px, BILO `xl` sits beside the form. Below that, including tablets, BILO
    `sm` sits in a left-aligned row beside the greeting above the title. On 360 × 640 the sign-in
    button ends at 560 px. The hero strings are under `iam:hero.*`.
  - **Activation** shows `welcome` only, because the page navigates away with a toast once the account
    is active.
  - `/dev/brand` is inside the signed-in shell, next to `/dev/components`. The page itself has no
    session dependency.
  - Three emphasis panels with status badges inside (correction parts, the correction editor, the HR
    employee leave page) use `bg-primary/4`, because Navy at 5% put the success badge text at 4.49:1.
- **API voice and name:** erp-api #57 added `src/platform/branding/product.ts`, the friendly copy, and
  Navy email buttons. `voice.spec.ts` renders every notification type and email and fails on "Anda",
  "Silakan", "Mohon", the old product word "ERP", or private details in a public variant.

- **Soft 3D look:** erp-web #54 (owner feedback on 2026-12-08: "too 2D, no depth, inconsistent light,
  stiff limbs").
  - **One lighting model:** key light from the top left; cool navy shadows on the lower right; a faint
    cyan bounce light on the lower-right edges; glossy speculars on the upper left; a two-layer ground
    contact shadow.
  - **Volumes:**
    - a radially shaded helmet with a neck ring;
    - a recessed visor with a bevel, a reflection band and a soft face glow;
    - ear cups with depth;
    - a sprout growing from a socket nub;
    - a pebble-shaped body with the head's cast shadow and an embossed B;
    - tapered arms from rounded shoulder volumes, with real elbows where the arm reaches the face;
    - mittens with thumbs that wrap the props;
    - chunky shoes;
    - seated poses with knee volumes and front-facing shoes.
  - **Detail levels:** `xs`, `sm` and the brand mark use no filters. From `md` up, two blur filters
    soften the cast shadows and the face glow.
  - **Budget:** a test keeps every pose under 300 SVG nodes (the most is 227). `/dev/brand`, with 25
    drawings, scrolls at 60 fps.
  - **The owner chose to stay with SVG** after a before/after review, rather than switching to raster 3D
    renders. The limits: shading follows each shape and does not wrap like a true render, and the
    three-quarter turn is only a hint.
- **Module placements:** erp-web #51 (attendance, leave, approvals) and #52 (the other modules, Home
  and the notification centre) follow the table above. Empty states inside cards, panels, sheets and
  pickers keep the icon. Searches with no hits use the shared hint `common:states.searchHint`.

## Acceptance criteria

- [ ] Every registry pose renders on-model at every size in both themes, with no broken rendering.
- [ ] The auth pages, Home, every page-level empty, error, offline and no-access state, the not-found
      and session error pages, and the initial loading use BILO as mapped above.
- [ ] The primary accent is Navy in the light theme and a cyan-blue in the dark theme. Axe (WCAG 2.2 AA)
      passes on every route in both themes at 360, 768 and 1280 px.
- [ ] The product name "BILO by Duta Firza" comes from one place in each repo. This covers the shell,
      document titles, the PWA manifest, the push fallback title and the emails.
- [ ] The brand mark, favicon and PWA icons show BILO's head on Navy.
- [ ] `/dev/brand` shows every section and is covered by the responsive and axe checks.
- [ ] No new dependency, no business logic change and no API contract change.
