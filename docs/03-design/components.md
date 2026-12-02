# Component Inventory

Shared components live in `erp-web/src/components/`. Primitives come from shadcn/ui in
`components/ui/`. The foundation set landed in FND-08 (status `done`); the rest is built as features need
it. Update the status column when a component lands. The dev-only gallery at `/dev/components` shows
every component (it is on in `pnpm dev` and in the e2e build, and off in production builds).

| Component | Purpose | Mobile behavior | Desktop behavior | Status |
|---|---|---|---|---|
| AppShell | Layout frame per breakpoint | Top bar + bottom tabs | Sidebar (rail on tablet) | done |
| TopAppBar | Title, back, actions | Compact, with back arrow on detail pages | Hidden (identity is in the sidebar; the title is in PageHeader) | done |
| BottomTabBar | Primary navigation | Fixed bottom, safe-area aware, badges | Hidden | done (badges later, with Approvals) |
| Sidebar / IconRail | Primary navigation | Hidden | Grouped links, collapsible | done |
| CompanySwitcher | Change active company | Bottom sheet list | Popover list | planned |
| PageHeader | Title, description, actions | Title and description; actions wrap below (an overflow menu comes with the first page that needs one) | Title + toolbar | done |
| ResponsiveDialog | Dialog that adapts | Bottom sheet | Centered dialog | done |
| ResponsiveList / DataTable | Collections | Card list with infinite scroll | TanStack Table with sort, filter, pagination | planned |
| List / ListItem | Rows in a card-style list | Avatar/icon, title, meta, trailing status; link or button rows get a chevron | Same | done |
| Card / StatCard | Grouped content, KPIs | Full width | Grid | done |
| StatusBadge | Status with color + label + icon (success, warning, danger, info, neutral) | Same | Same | done |
| FormField set | Input, select, date, time, textarea, file | Large touch targets, native pickers where good | Standard sizes | partial: FormField (label, help text, error attached to the control), Input (incl. native date/time), NativeSelect, Textarea, Label. File input comes with PLT-02. |
| DateRangePicker | Leave dates, report ranges | Full-screen sheet calendar | Popover calendar | planned |
| FilterSheet / FilterBar | Filtering lists | Sheet with chips | Inline bar | planned |
| StickyActionBar | Primary action on forms and details | Fixed above the tab bar | Inline at the end of the content, right-aligned | done |
| EmptyState / ErrorState / OfflineBanner | System states | Same | Same | done |
| Skeleton | Loading placeholders | Same | Same | done |
| Toast | Feedback (sonner) | Top, below the app bar | Bottom right | done |
| ConfirmSheet | Destructive confirmation | Bottom sheet | Alert dialog | done |
| MapPreview | Show clock-in location | Static-height map card | Same, larger | planned |
| Avatar / CompanyBadge | Person and company identity | Same | Same | planned |
| ClockButton | Large clock-in/out action with GPS status | Full-width hero button on Home | Card button | planned |
| SegmentedControl | A few mutually exclusive options (theme, language) on native radios | Full width, 44 px options | Fits its content | done |
| BrandMark | App mark next to the app or company name (decorative) | Top app bar | Sidebar header | done (placeholder artwork) |

## Primitives and adaptations

The shadcn/ui primitives (Radix base, "vega" style) are copied into `components/ui/` and adapted to the
rules above:

| Primitive | Adaptation |
|---|---|
| Button | 44 px tall below 1024 px, 36 px on desktop (`sm` is 36/32 px, for dense desktop areas only). Solid 2 px focus ring with an offset. Hover darkens or lightens towards the foreground, so text contrast never drops. `destructive` is a solid red fill. |
| Input, Textarea, NativeSelect | 44 px tall and 16 px text below 1024 px (no iOS zoom), outlines in `--input` (3:1), a solid ring on focus, a red outline when `aria-invalid`. Selects are native for the best picker on phones. |
| Dialog, AlertDialog | Bottom sheet below 768 px, centered dialog from 768 px (see [responsive-layout.md](responsive-layout.md)). Close labels are translated. |
| Sonner | Wired to the app theme (no `next-themes`) and to the responsive position. |
| Card, Badge, Label, Skeleton, Tooltip | As generated, with the solid focus ring. |

There is no drawer library: bottom sheets are Radix dialogs styled per breakpoint, so they have no
drag-to-dismiss gesture. They close with the close button, a tap on the overlay or Escape.
