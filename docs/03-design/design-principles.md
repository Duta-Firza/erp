# Design Principles

The target is **minimal, clean and modern**, and on phones it should feel like a native mobile app.

## Principles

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
| Palette | Neutral grayscale base (zinc). One accent color for primary actions. The company brand color appears only as a small identity cue (avatar ring and switcher dot), never as a full theme. |
| Status colors | Success = green, warning = amber, danger = red, info = blue. Always paired with text. |
| Themes | Light and dark, following the system setting with a manual override. All colors are semantic tokens (`--background`, `--foreground`, `--primary`, `--muted`, …). |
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
| `--background` / `--foreground` | `#ffffff` / `#09090b` (19.9:1) | `#09090b` / `#fafafa` (19.1:1) | Page and body text |
| `--card` / `--popover` | `#ffffff` | `#18181b` (zinc-900; text 17.0:1) | Cards, sheets, menus |
| `--primary` / `--primary-foreground` | `#155dfc` blue-600 / white (5.26:1) | `#51a2ff` blue-400 / `#09090b` (7.54:1) | **The accent**: primary buttons, active navigation, links, focus ring |
| `--secondary` / `--secondary-foreground` | `#f4f4f5` / `#18181b` (16.1:1) | `#27272a` / `#fafafa` (14.3:1) | Secondary buttons |
| `--muted` / `--muted-foreground` | `#f4f4f5` / `#62626c` (6.0:1 on white, 5.5:1 on muted) | `#27272a` / `#adadb7` (8.9:1 on background, 6.7:1 on muted) | Quiet surfaces and secondary text |
| `--accent` / `--accent-foreground` | `#f4f4f5` / `#18181b` | `#27272a` / `#fafafa` | Neutral hover and selected surfaces (shadcn's name; not the brand accent) |
| `--success` | `#007532` | `#05df72` green-400 | Approved, present, done |
| `--warning` | `#a74300` | `#ffb900` amber-400 | Pending, late, offline |
| `--destructive` | `#c10007` red-700 | `#ff6467` red-400 | Rejected, errors, destructive actions |
| `--info` | `#0069a8` sky-700 | `#00bcff` sky-400 | Neutral information |
| `--border` | `#e4e4e7` zinc-200 | white at 10% | Decorative dividers only |
| `--input` | `#8e8e98` (3.2:1 on white) | `#71717b` zinc-500 (3.7:1 on card) | Field outlines (meet the 3:1 non-text minimum) |
| `--ring` | same as `--primary` | same as `--primary` | Focus indicator |

Status colors and the accent work in three ways, and each passes AA in both themes:

| Pairing | Light (worst case) | Dark (worst case) |
|---|---|---|
| `-foreground` text on a solid fill | 5.26:1 (primary) | 6.88:1 (destructive) |
| Colored text on the background or a card | 5.26:1 (primary) | 6.13:1 (destructive on card) |
| Colored text on its own tint (12% for status, 10% for the accent), as in `StatusBadge` and the active nav item | 4.56:1 (primary at 10%) | 5.23:1 (destructive on card) |

Use tints at **12% or less** (10% for the accent) behind colored text, or contrast drops below AA.
The Playwright suite runs axe (WCAG 2.2 AA, including color contrast) on every route in both themes at
360, 768 and 1280 px.

**Changing the accent.** Edit `--primary` and `--ring` in both `:root` and `.dark`, pick a
`--primary-foreground` with at least 4.5:1 on it, and check the accent as text on its 10% tint. The
placeholder app icon uses the light accent: update `public/favicon.svg` and run `pnpm gen:pwa-assets`.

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
| Focus | A 2 px solid ring in `--ring` (5.26:1 light, 7.54:1 dark), offset from buttons so it stays visible on blue. |

## Themes

- Three choices: **Terang** (light), **Gelap** (dark) and **Sistem** (follow the operating system, the
  default). The choice is set on the More page and stored in the browser (`erp.theme`).
- "Sistem" follows changes live, for example when the phone switches to dark mode at sunset.
- **No flash of the wrong theme.** `public/theme-init.js` runs as a blocking script in `<head>`, before
  the stylesheet paints, and sets the `dark` class, `color-scheme` and the `theme-color` meta. It is an
  external file rather than inline code, so a strict Content-Security-Policy (`script-src 'self'`) needs
  no hash. The React `ThemeProvider` takes over once the app loads.
- The browser UI color (`theme-color`, used for the Android status bar and the installed app's title
  bar) follows the theme: `#ffffff` light, `#09090b` dark.

## Copy

- The UI is in Bahasa Indonesia by default, with English available. The Indonesian tone is formal,
  polite and concise: address the user as "Anda", never "kamu" (owner decision, 2026-12-01).
- Buttons use verbs: "Absen Masuk", "Ajukan Cuti", "Setujui".
- Dates and times use the user's locale and the employee's timezone, with the zone shown when it differs
  from the device (for example "08:02 WITA").
