# Design Principles

The target is **minimal, clean and modern**, and on phones it should feel like a native mobile app.

## Principles

The platform's character is BILO, a friendly work buddy ([bilo.md](bilo.md)). BILO appears where it
helps people, never as decoration.


1. **One primary action per screen.** Make the main task obvious (for example the big Clock in
   button on Home). Secondary actions go into menus or sheets.
2. **Content over chrome.** Use few borders, generous whitespace and a neutral palette. Color is for
   meaning (status, primary action), not decoration.
3. **Mobile app conventions on phones.** Use a bottom tab bar, a top app bar, bottom sheets, full-screen
   detail pages, sticky bottom actions and pull-to-refresh where lists update often.
4. **Consistency.** Use the same component for the same job everywhere. There are no one-off styles,
   and new patterns go into [components.md](components.md) first.
5. **Immediate feedback.** Show a skeleton while loading, keep the layout stable, update optimistically
   where safe, show a toast after an action, and attach inline errors to the field that caused them.
6. **Accessible by default.** Meet WCAG 2.2 AA contrast, keep focus visible, make touch targets at least
   44 × 44 px, never rely on color alone (pair status colors with a label or icon), and honor
   `prefers-reduced-motion`.
7. **Honest states.** Every screen designs its empty, error, offline and no-permission states.

## Visual language

| Element | Rule |
|---|---|
| Palette | Neutral grayscale base (zinc). One accent color for primary actions: BILO Navy in the light theme and a cyan-blue in the dark theme (BRD-01, 2026-12-08). The Balanced brand colors (cyan, silver, orange, coral) belong to BILO and small highlights only ([bilo.md](bilo.md#palette--balanced)). The company brand color appears only as a small identity cue (avatar ring and switcher dot), never as a full theme. |
| Status colors | Success = green, warning = amber, danger = red, info = blue. Always paired with text. |
| Themes | Light and dark. Light is the default; the person can switch to dark, or to follow the system (see [Themes](#themes)). All colors are semantic tokens (`--background`, `--foreground`, `--primary`, `--muted`, …). |
| Typography | Inter (or the system UI font as fallback). Use tabular numbers for times and amounts. Scale: 12 / 14 / 16 / 20 / 24 / 30. Body text is 16 px on mobile so iOS does not zoom into inputs. |
| Spacing | 4 px base scale. Pages use 16 px side padding on mobile and 24–32 px on desktop. |
| Radius | 8 px for inputs and buttons, 12–16 px for cards and sheets. |
| Elevation | Mostly flat. Use subtle borders and one soft shadow level for floating layers (sheets, popovers). |
| Icons | lucide, outline style. 20 px in lists, the sidebar and icon-only buttons, 16 px next to a text label inside a button, 24 px in the tab bar. |
| Motion | 150–250 ms ease-out. Sheets slide up and pages slide in on mobile. No gratuitous animation. (Page transitions are not built yet; sheets are.) |

## Design tokens

Tokens are CSS variables in `erp-web/src/index.css`, mapped to Tailwind utilities through `@theme`
(`bg-primary`, `text-muted-foreground`, `border-input`, …). Components use only these tokens, never raw
palette colors. Each color token has a `-foreground` partner for text on top of it.

### Colors

Values are OKLCH (as in the CSS), with the sRGB hex for reference. Ratios are WCAG contrast ratios,
measured for the pairing that matters most for each token.

| Token | Light | Dark | Use |
|---|---|---|---|
| `--background` / `--foreground` | `#ffffff` / `#09090b` (19.9:1) | `#1e1e21` / `#dfdfe2` (12.5:1) | Page and body text |
| `--card` | `#ffffff` | `#262629` (text 11.4:1) | Cards and lists |
| `--popover` | `#ffffff` | `#2c2c30` (text 10.5:1) | Sheets, dialogs, menus, popovers |
| `--primary` / `--primary-foreground` | BILO Navy `#102D68` / white (13.15:1) | `#57b8e3` (oklch 0.74 0.11 230) / `#1e1e21` (7.41:1) | **The accent**: primary buttons, active navigation, links, focus ring (BRD-01; blue-600 before 2026-12-08) |
| `--secondary` / `--secondary-foreground` | `#f4f4f5` / `#18181b` (16.1:1) | `#343438` / `#dfdfe2` (9.3:1) | Secondary buttons |
| `--muted` / `--muted-foreground` | `#f4f4f5` / `#62626c` (6.0:1 on white, 5.5:1 on muted) | `#343438` / `#b5b5be` (8.2:1 on background, 6.8:1 on popover, 6.1:1 on muted) | Quiet surfaces and secondary text |
| `--accent` / `--accent-foreground` | `#f4f4f5` / `#18181b` | `#343438` / `#dfdfe2` | Neutral hover and selected surfaces (shadcn's name; not the brand accent) |
| `--success` | `#007532` | `#5fcf83` | Approved, present, done |
| `--warning` | `#a74300` | `#efb146` | Pending, late, offline |
| `--destructive` | `#c10007` red-700 | `#fb8482` | Rejected, errors, destructive actions |
| `--info` | `#0069a8` sky-700 | `#5cbcf3` | Neutral information |
| `--border` | `#e4e4e7` zinc-200 | white at 10% | Decorative dividers only |
| `--input` | `#8e8e98` (3.2:1 on white) | `#7f7f88` (4.2:1 on background, 3.8:1 on card, 3.5:1 on popover) | Field outlines (meet the 3:1 non-text minimum) |
| `--ring` | same as `--primary` | same as `--primary` | Focus indicator (13.15:1 light; 7.41:1 dark on the background, 6.17:1 on a popover) |

**The dark theme is a soft dark gray, not black** (owner decision, 2026-12-02): near-black surfaces and
near-white text tired the eyes. Surfaces step up in lightness, so elevation shows without heavy shadows:
background `#1e1e21` < card `#262629` < popover `#2c2c30` < muted `#343438`. Body text is an off-white
(`#dfdfe2`, between zinc-200 and zinc-300) at 10–12.5:1 on every surface, which is comfortable rather
than glaring. The accent and status colors have less chroma than Tailwind's 400 shades so they do not
glow on gray. Field fills in dark mode are `--input` at 30%; the placeholder (`--muted-foreground`) on
that fill inside a sheet is 4.7:1.

Status colors and the accent work in three ways, and each passes AA in both themes:

| Pairing | Light (worst case) | Dark (worst case) |
|---|---|---|
| `-foreground` text on a solid fill | 13.15:1 (primary) | 6.91:1 (destructive) |
| Colored text on the background, a card or a sheet | 13.15:1 (primary) | 5.78:1 (destructive on popover) |
| Colored text on its own tint (12% for status, 10% for the accent), as in `StatusBadge` and the active nav item | 10.91:1 (primary at 10%) | 4.69:1 (destructive on popover) |

Use tints at **12% or less** (10% for the accent) behind colored text, in both themes, or contrast drops
below AA. A Navy panel that holds status badges uses **4%** (`bg-primary/4`): at 5% the success badge text
drops to 4.49:1. Do not use shadcn's darker `dark:bg-*/20` tints behind colored text.
The Playwright suite runs axe (WCAG 2.2 AA, including color contrast) on every route in both themes at
360, 768 and 1280 px.

**Changing the accent.** Edit `--primary` and `--ring` in both `:root` and `.dark`, pick a
`--primary-foreground` with at least 4.5:1 on it, and check the accent as text on its 10% tint. The app
icon is BILO's head on Navy (BRD-01): if the mark changes, update `public/favicon.svg` and run
`pnpm gen:pwa-assets`.

**Brand tokens** (BRD-01): `--brand-navy`, `--brand-cyan`, `--brand-silver`, `--brand-orange` and
`--brand-coral` are for BILO, brand surfaces and highlights only, never for text below AA. See
[bilo.md](bilo.md).

### Typography

| Size | Tailwind | Use |
|---|---|---|
| 12 px | `text-xs` | Tab bar labels, badges, captions |
| 14 px | `text-sm` | Secondary text, buttons, labels, desktop form fields |
| 16 px | `text-base` | Body text; form fields on mobile and tablet (no iOS zoom) |
| 20 px | `text-xl` | Sheet and dialog titles, section titles |
| 24 px | `text-2xl` | Page titles on mobile, stat values |
| 30 px | `text-3xl` | Page titles from 768 px |

- Font: **Inter Variable**, self-hosted from `@fontsource-variable/inter` (no Google Fonts request), with
  the system UI stack as fallback. The service worker precaches the Latin and Latin Extended subsets,
  so the font works offline. Other subsets load only if a page needs them.
- Weights: 400 for text, 500 for labels and navigation, 600 for titles.
- Numbers: use Tailwind's `tabular-nums` for times, durations, amounts and stat values.

### Spacing, radius, elevation and motion

| Token | Value |
|---|---|
| Spacing | Tailwind's 4 px scale (`--spacing: 0.25rem`). The `px-page` utility gives 16 px side padding on mobile (or the safe-area inset, if larger), 24 px from 768 px and 32 px from 1024 px. |
| Radius | `rounded-sm` 6 px, `rounded-md` **8 px** (buttons, inputs), `rounded-lg` 10 px, `rounded-xl` **12 px** (cards, lists), `rounded-2xl` **16 px** (sheets, dialogs) |
| Elevation | Cards: a hairline ring and `shadow-xs`. Floating layers (sheets, dialogs, the expanded tablet rail): `shadow-lg`/`shadow-xl` over a 40% black overlay. |
| Motion | Transitions default to 150 ms ease-out (`cubic-bezier(0, 0, 0.2, 1)`). Sheets and dialogs animate for 200 ms. With `prefers-reduced-motion: reduce`, all animations and transitions are cut to near zero. |
| Touch targets | Controls are 44 px tall below 1024 px (buttons, inputs, selects, tab bar items, segmented options) and 36 px on desktop. |
| Focus | A 2 px solid ring in `--ring` (13.15:1 light; 7.41:1 dark on the background, 6.17:1 on a sheet), offset from buttons so it stays visible on Navy. |

## Themes

- Three choices: **Terang** (light, the default), **Gelap** (dark) and **Sistem** (follow the operating
  system). Every device starts light, even on a dark system, until the person picks another theme
  (owner decision, 2026-12-09). The choice is stored in the browser (`erp.theme`): it belongs to the
  device, not the account.
- Three places set it:
  - "Akun saya" (`/account`, PPL-05) shows all three choices;
  - on phones, **"Mode gelap"** in the user menu is a quick on/off switch. On saves "Gelap", off saves
    "Terang", and it shows on whenever the theme on screen is dark;
  - from 768 px, the **theme button** in the content header, next to the bell, switches between light
    and dark in one tap, and the user menu leaves "Mode gelap" out (2026-12-09).
- "Sistem" follows changes live, for example when the phone switches to dark mode at sunset.
- **No flash of the wrong theme.** `public/theme-init.js` runs as a blocking script in `<head>`, before
  the stylesheet paints, and sets the `dark` class, `color-scheme` and the `theme-color` meta. It is an
  external file rather than inline code, so a strict Content-Security-Policy (`script-src 'self'`) needs
  no hash. The React `ThemeProvider` takes over once the app loads.
- The browser UI color (`theme-color`, used for the Android status bar and the installed app's title
  bar) follows the theme: `#ffffff` light, `#1e1e21` dark (the `--background` token).

## Copy

- The UI is in Bahasa Indonesia by default, with English available. The tone is **friendly
  professional**, and the Indonesian UI addresses people as **"kamu"** (owner decision, 2026-12-08,
  BRD-02). This replaces the earlier rule "Anda, never kamu" (2026-12-01). The full guide is
  [voice-and-tone.md](voice-and-tone.md).
- **Which language shows** (PPL-05): signed in, the user's own language (`users.locale`, changed in
  "Akun saya", in the user menu on phones or with the language button in the content header from
  768 px, and applied as soon as it is saved). On the public pages (sign in, password reset,
  activation), the language picked on that device (`erp.language`), else the group's default.
- Buttons use verbs: "Absen Masuk", "Ajukan Cuti", "Setujui".
- Dates and times use the user's locale and the employee's timezone, with the zone shown when it differs
  from the device (for example "08:02 WITA").
