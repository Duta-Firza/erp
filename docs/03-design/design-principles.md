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
| Icons | lucide, 20 px in lists and buttons, 24 px in the tab bar. Outline style. |
| Motion | 150–250 ms ease-out. Sheets slide up and pages slide in on mobile. No gratuitous animation. |

## Copy

- The UI is in Bahasa Indonesia by default, with English available. The Indonesian tone is formal,
  polite and concise: address the user as "Anda", never "kamu" (owner decision, 2026-12-01).
- Buttons use verbs: "Absen Masuk", "Ajukan Cuti", "Setujui".
- Dates and times use the user's locale and the employee's timezone, with the zone shown when it differs
  from the device (for example "08:02 WITA").
