# Responsive Layout

## Breakpoints

| Name | Width | Navigation | Content pattern |
|---|---|---|---|
| Mobile | < 768 px | Top app bar + **bottom tab bar** | Single column, cards and lists, bottom sheets, full-screen detail pages |
| Tablet | 768–1023 px | Collapsible **icon rail** (left) | List/detail split where useful, dialogs |
| Desktop | ≥ 1024 px | Grouped **sidebar** (left) | Data tables with filters, detail in a side panel, dialogs |

## App shell

```
Mobile                         Tablet                         Desktop
┌──────────────────────┐       ┌──┬──────────────────────┐   ┌────────┬───────────────────────────┐
│ [DF18 ▾]   🔔  (avatar)│      │▣ │ Page title      🔔 ◯ │   │ DF18 ▾ │ Page title        🔔  ◯    │
├──────────────────────┤       │▣ ├──────────────────────┤   │ Home   ├───────────────────────────┤
│                      │       │▣ │                      │   │ Attend.│                           │
│   page content       │       │▣ │   list   │  detail   │   │ Leave  │   table / content         │
│   (cards, lists)     │       │▣ │          │           │   │ Approv.│                 ┌─────────┤
│                      │       │  │          │           │   │ People │                 │ detail  │
│ [ sticky action ]    │       │  │          │           │   │ Org    │                 │ panel   │
├──────────────────────┤       └──┴──────────────────────┘   │ Settings                 │         │
│ ⌂   ◷   ✎   ✓   ☰    │                                      └────────┴─────────────────┴─────────┘
└──────────────────────┘
```

## Mobile navigation (bottom tab bar)

At most five tabs, role-aware:

| Tab | Employee | Manager | Admin/HR |
|---|---|---|---|
| Home | Today card, clock in/out, quick stats | + team summary | + pending admin tasks |
| Attendance | My history | + Team | + Reports (desktop-optimized) |
| Requests | My leave and corrections | same | same |
| Approvals | — (hidden) | Approvals inbox with a badge | Approvals inbox |
| More | Profile, settings, company switch, logout | same | + admin areas (people, organization, settings) |

When the Approvals tab is hidden, the tab bar shows four tabs. Admin areas live under "More" on mobile
and in the sidebar on tablet and desktop.

## Pattern mapping across breakpoints

| Desktop | Tablet | Mobile |
|---|---|---|
| Data table | Table or list | **Card list** (one card per row, key fields only) |
| Side detail panel | List/detail split | Full-screen detail page |
| Centered dialog | Centered dialog | **Bottom sheet** |
| Filter bar | Filter bar | Filter button → filter sheet, with active filters as chips |
| Row hover actions | Kebab menu | Kebab menu or swipe action |
| Inline form in panel | Dialog | Full-screen form with a sticky submit button |
| Toolbar buttons | Toolbar | Primary action as a sticky bottom button, others in the "⋯" menu |

## Hard rules

1. **No horizontal page scroll at any width.** Long text wraps or truncates with a tooltip or expand.
   Tables never render on mobile.
2. Use `dvh`/`svh` units and `env(safe-area-inset-*)` for the tab bar, sticky actions and sheets.
3. A sticky action bar sits **above** the tab bar, never behind it.
4. Forms must stay usable with the on-screen keyboard open, with the focused field scrolled into view.
5. Use the right input types for touch: `inputmode`, `type=date/time` or a custom picker, and a large
   tap area.
6. Images and maps are fluid (`max-width: 100%`).

## Verification

Playwright checks every route at **360 × 780**, **768 × 1024** and **1280 × 800** and asserts
`document.documentElement.scrollWidth <= window.innerWidth`. Visual screenshots for these three sizes
are attached to PRs that change the UI.
