# Component Inventory

Shared components live in `erp-web/src/components/`. Primitives come from shadcn/ui in
`components/ui/`. This list is **planned** and gets built in FND-08 and as features need it. Update the
status column when a component lands.

| Component | Purpose | Mobile behavior | Desktop behavior | Status |
|---|---|---|---|---|
| AppShell | Layout frame per breakpoint | Top bar + bottom tabs | Sidebar (rail on tablet) | planned |
| TopAppBar | Title, back, actions | Compact, with back arrow on detail pages | Page header row | planned |
| BottomTabBar | Primary navigation | Fixed bottom, safe-area aware, badges | Hidden | planned |
| Sidebar / IconRail | Primary navigation | Hidden | Grouped links, collapsible | planned |
| CompanySwitcher | Change active company | Bottom sheet list | Popover list | planned |
| PageHeader | Title, description, actions | Title only, actions in menu | Title + toolbar | planned |
| ResponsiveDialog | Dialog that adapts | Bottom sheet (drawer) | Centered dialog | planned |
| ResponsiveList / DataTable | Collections | Card list with infinite scroll | TanStack Table with sort, filter, pagination | planned |
| ListItem | Row in lists | Avatar/icon, title, meta, trailing status | Same | planned |
| Card / StatCard | Grouped content, KPIs | Full width | Grid | planned |
| StatusBadge | Status with color + label | Same | Same | planned |
| FormField set | Input, select, date, time, textarea, file | Large touch targets, native pickers where good | Standard sizes | planned |
| DateRangePicker | Leave dates, report ranges | Full-screen sheet calendar | Popover calendar | planned |
| FilterSheet / FilterBar | Filtering lists | Sheet with chips | Inline bar | planned |
| StickyActionBar | Primary action on forms and details | Fixed above the tab bar | Inline in the header | planned |
| EmptyState / ErrorState / OfflineBanner | System states | Same | Same | planned |
| Skeleton | Loading placeholders | Same | Same | planned |
| Toast | Feedback (sonner) | Top, below the app bar | Bottom right | planned |
| ConfirmSheet | Destructive confirmation | Bottom sheet | Alert dialog | planned |
| MapPreview | Show clock-in location | Static-height map card | Same, larger | planned |
| Avatar / CompanyBadge | Person and company identity | Same | Same | planned |
| ClockButton | Large clock-in/out action with GPS status | Full-width hero button on Home | Card button | planned |
