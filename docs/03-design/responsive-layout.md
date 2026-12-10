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

## Shell implementation

The shell is `AppShell` in `erp-web/src/components/shell/`, used by the pathless `_app` layout route.
Breakpoints match Tailwind's `md` (768 px) and `lg` (1024 px).

| Part | Mobile (< 768 px) | Tablet (768–1023 px) | Desktop (≥ 1024 px) |
|---|---|---|---|
| Identity | `TopAppBar`: sticky, 56 px plus the top safe area, app mark and name (the company switcher replaces the name in ORG-03). Detail pages pass `title` and `backTo` for a back arrow. | Top of the rail: app mark | Top of the sidebar: app mark and name |
| Navigation | `BottomTabBar`: fixed, 64 px plus the bottom safe area, one column per item (four or five), 24 px icons with 12 px labels, the active tab tinted with the accent | Icon rail, 72 px, with tooltips. The toggle at the start of the content header expands it to 256 px **over** the content with a scrim; the drawer, which covers the content header, has its own toggle beside the logo. It closes on navigation, on Escape or on a tap outside. | Grouped sidebar, 256 px, with group labels ("Menu utama", "Akun"). The toggle at the start of the content header collapses it to the 72 px rail and expands it again, from the same place. The choice is remembered (`erp.sidebar.collapsed`). |
| Content | Single column, 16 px side padding, bottom padding equal to the tab bar so nothing hides behind it | Offset by the rail, 24 px padding | Offset by the sidebar or rail, 32 px padding, max width 1152 px |
| Page title | `PageHeader` h1 at the top of the content (24 px) | `PageHeader` (30 px) | `PageHeader` (30 px), with actions inline at the right |
| Sticky action | `StickyActionBar` fixed directly above the tab bar, full-width buttons, with a spacer so content can scroll clear of it | Inline at the end of the content, right-aligned | Same as tablet |
| Dialogs | Bottom sheet: full width, anchored to the bottom, rounded top corners (16 px), slides up, max 90% of the dynamic viewport height, bottom safe area respected | Centered dialog, max 512 px wide | Same as tablet |
| Global search (PLT-05) | A search icon in the top app bar, before the bell. The search is a full-screen sheet: the input with "Batal" on top, results below | The field in the content header. The search is a dialog 12% from the top, at most 576 px wide, with results scrolling inside | Same as tablet, with the ↑↓ ↵ Esc hints in its footer. ⌘K or Ctrl+K opens and closes it everywhere |
| Toasts | Top center, below the app bar | Bottom right | Bottom right |
| Offline | `OfflineBanner` under the app bar | Top of the content | Top of the content |

Shared rules:

- Layout heights use `dvh` (`min-h-dvh`, sheets `max-h-[90dvh]`). Safe areas come from
  `env(safe-area-inset-*)`, exposed as `--safe-top`, `--safe-bottom`, `--safe-left` and
  `--safe-right`. `index.html` sets `viewport-fit=cover`.
- Shell metrics are CSS variables: `--app-bar-height` (56 px), `--tab-bar-height` (64 px, border
  included), `--action-bar-height` (76 px), `--rail-width` (72 px) and `--sidebar-width` (256 px).
- Landmarks: a skip link ("Lewati ke konten utama") is the first focusable element and moves focus to
  `<main>`. Both navigation variants are `<nav aria-label="Navigasi utama">`, and the active link has
  `aria-current="page"`. Only one variant is displayed at a time.
- Unknown URLs render the not-found page inside the shell, so navigation stays available.
- **Seams for later features.** The navigation items live in one list (`erp-web/src/app/navigation.ts`).
  Role-aware tabs (IAM-05) filter that list in `useNavItems`, and the company prefix (ORG-03) changes
  each item's `to` there. The auth guard (IAM-01) goes into the `_app` layout route's `beforeLoad`.

### Phase 1 seams

- The company switcher replaces the app name in the top app bar and the sidebar header (ORG-03).
- The user menu sits at the end of the mobile top app bar and, from 768 px, at the end of the content
  header, after the bell (owner decision, 2026-12-09). It used to sit at the bottom of the rail or
  sidebar. On phones its menu also holds "Mode gelap" and the language ("Bahasa"); from 768 px it
  leaves both to the header's buttons beside it (PPL-05 change, 2026-12-09).
- **The content header** (owner decisions, 2026-12-09) shows on every signed-in page from 768 px. It
  continues the sidebar header's 56 px row and **stays at the top while the page scrolls**, like the
  phone's top app bar. In order:
  - the sidebar toggle, an icon button with a tooltip ("Ciutkan menu", "Perluas menu"). It sits in the
    same place whether the sidebar is open or the rail, right after the sidebar's edge. On tablet, the
    expanded drawer covers it, so the drawer has its own "Ciutkan menu" beside the logo;
  - the search field (PLT-05, 2026-12-10), in the free space, up to 448 px wide from 1024 px. It
    shows "Cari menu, rekan, atau bantuan" and the ⌘K or Ctrl K hint, and opens the global search;
  - the language switch, the theme switch, the bell, then the profile (the avatar with the name and,
    under it, the roles, cut with "…"), at the top right (PPL-05 change, 2026-12-09).

  The toggle is a control, not a destination, so it never sits among the menu items. It first sat at
  the bottom of the sidebar, then beside the logo with the rail's copy right below it, where it read
  as one more menu item.
- **Sticky offsets.** `--header-height` is the sticky header's height (56 px plus the top safe area).
  Side panels and section menus stick at `--sticky-top` (32 px below it), table headers that stick to
  the page at `--header-height`, and anchors and focused fields scroll into view below it
  (`scroll-padding-top`). Inside the shell, never stick at a fixed offset such as `top-8`: the header
  would cover it (fixed in erp-web #73). Only the public pages, which have no sticky header, do.
- Sidebar groups: Menu utama, Pengaturan perusahaan, Administrasi, Kelola grup, Akun.
- Company routes live under `/$company`. The group area lives under `/group`, with its own navigation.
- The account area lives under `/account` (PPL-05), outside any company: "Akun saya" is the hub, and
  its sections (password, devices and sessions, my companies) share AccountLayout, with a section
  menu on desktop and full-screen pages with a way back to the hub below 1024 px. It is reached from
  the user menu and the More page.
- "Direktori" and "Tim saya" (PPL-03) sit in the sidebar's main group on tablet and desktop and in
  More on mobile; the bottom tab bar is unchanged. "Tim saya" shows only with an active employment.
- **Administration entries** (Pegawai and the company pages: profile, settings, work locations,
  departments, positions, access, audit) are listed, in the sidebar and in More's "Administrasi",
  only for an admin of the active company (`company_admin` or `hr_admin` there, or any group role)
  or a holder of that page's manage or update permission (lead decision, 2026-12-03). The implicit
  `employee` role alone never lists them, although it reads some of their data. The exception is
  "Lokasi kerja" (ORG-04): other members who may read it see it read-only with the company
  information, after "Direktori" and "Tim saya". Navigation is display only: a page opened by URL
  still renders, read-only, when the API allows it.
- **Attendance administration** (ATT-01 to ATT-03): "Hari libur", "Jadwal kerja" and "Kebijakan
  absensi" follow the same rule. The group area adds "Hari libur nasional" for
  `attendance.national_holiday.manage`.
- **Work schedules** (`/$company/settings/schedules`):
  - phones: cards that open `/$company/settings/schedules/$scheduleId`;
  - tablets: a list/detail split;
  - desktop: a table with a side panel and tabs.
  
  The employee detail gains a "Jadwal kerja" tab (`?tab=schedule`).
- **Absensi** (`/$company/attendance`, ATT-08 to ATT-10) is a layout with the sub-tabs Saya, Tim (for
  managers and holders of `attendance.record.read`) and Laporan (for holders of
  `attendance.report.read`). The bottom tab stays one "Absensi" tab.
- **The group area on mobile** shows four tabs plus "Lainnya" (`/group/more`). Navigation items can be
  `mobileOnly` or `desktopOnly`, which keeps every tab bar at five items or fewer.

### Public pages (BRD-01)

Sign in, forgot password, reset password and activation share `PublicPage`, with BILO as the greeting
(`BiloHero`):
- **Below 1024 px:** one column with the group logo, then BILO `sm` in a left-aligned row beside the
  greeting, then the title and the form. On 360 × 640 the form ends above the fold.
- **From 1024 px:** two columns. BILO `xl` and the greeting are on the left, and the form card on the
  right.

### Phase 3 navigation

- **The bell** (PLT-04):
  - phones: in the top app bar, between the company switcher and the avatar. It links to
    `/notifications`;
  - from 768 px: in the **content header** at the top right of the content (`AppShell.headerActions`),
    before the user menu. It opens a panel with the latest 20 notifications. The content header first
    scrolled with the page; since 2026-12-09 it stays at the top, and side panels stick below it.
- **Notifications** live at `/notifications`, outside any company, and the notification settings at
  `/account/notifications`, an AccountLayout section. The list is "Notifikasi" and the settings are
  "Pengaturan notifikasi", so the two never share a name; the list links to the settings (2026-12-09).
- **"Persetujuan"** (APR-02) shows when `/me` says `canApprove` for the company. The tab and the sidebar
  link carry the waiting count. The company switcher shows the waiting count next to each other
  company.
- **"Pengajuan"** (`/$company/requests`) shows for members with an active employment. It lists a
  person's requests of every type, and its "Ajukan" button opens a sheet with "Cuti" and "Koreksi
  absensi".
- **Administration:** "Alur persetujuan" (`/$company/settings/approvals`) and "Pengaturan cuti"
  (`/$company/settings/leave`) follow the administration rule above. The leave settings are named
  "Pengaturan cuti", so the sidebar never shows two "Cuti" entries.
- **"Cuti"** (`/$company/leave`, LEV-06 to LEV-08) is a layout with the sub-tabs Saya, Tim and
  Kelola (for holders of `leave.balance.read` or `leave.record.read`). It sits in the sidebar's main
  group on tablet and desktop. On phones it is reached from a Home card, an entry in "Lainnya" and the
  "Saldo dan riwayat cuti" link on "Pengajuan", so the tab bar keeps five items.
- **Absensi** gains the sub-tab "Koreksi" for HR (ATT-12).
- **Persetujuan layouts:**
  - phones: cards with "Tolak" and "Setujui", and decisions in bottom sheets;
  - tablets: a list/detail split (`?instance=`);
  - desktop: a table with a checkbox column for bulk approval, and the detail in a side panel.

### Phase 4 navigation

- **Two-step verification** (OPS-05):
  - the sign-in step 2 replaces the form inside the same `PublicPage`;
  - the forced setup `/two-factor-setup` is shell-less, in a `wide` `PublicPage` (a card of at most
    560 px from 768 px), with BILO `security` as its hero;
  - "Keamanan" (`/account/security`, with `/account/security/setup`) is an AccountLayout section. Its
    password prompts are bottom sheets on phones and dialogs from 768 px.
- **"Kebijakan privasi"** (`/privacy`, OPS-05) is public, outside `_app`: a long-form variant of the
  public frame with a readable text column, the same signed in or out.
- **"Bantuan"** (OPS-06): `/help`, `/help/$articleId` and "Masukan saya" (`/help/feedback`) sit outside
  `_app` and outside any company, in the shared `SignedInShell`, so they open offline from the
  precache. Entries: the user menu, the More page and the sidebar's Akun group.
  - **The "?" in PageHeader** opens the page's guide over the page, so a form in progress keeps its
    state: a bottom sheet (90dvh) on phones, a dialog on tablets, a side panel of at most 480 px from
    1024 px.
  - **"Kirim masukan"** is a bottom sheet on phones and a dialog from 768 px, opened from Bantuan, the
    user menu and "Laporkan masalah" on error states.
- **Group pages** (Group Super Admin):
  - "Masukan" (`/group/feedback`): cards below 1024 px and a table from 1024 px, with the filters in
    FilterSheet. An item opens on its own page (`/group/feedback/$feedbackId`) at every width;
  - "Status sistem" (`/group/system`): cards on phones and tablets. From 1024 px, two columns (services,
    worker and versions on the left, the queues table on the right), then the scheduled jobs table at
    full width. A queue's failures open in a sheet.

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
7. **Printing shows the page content only** (owner request, 2026-12-09, for saving `/dev/brand` as a
   PDF). The sidebar, rail, top app bar, tab bar, content header, banners, toasts and the development
   devtools are hidden in print (`print:hidden`). The content takes the whole page, and colors print
   as on screen without the browser's "Background graphics" option. Anything new that floats over the
   page gets `print:hidden`, and cards that should not split across pages get `break-inside-avoid`.

## Verification

Playwright checks every route at **360 × 780**, **768 × 1024** and **1280 × 800** and asserts
`document.documentElement.scrollWidth <= window.innerWidth`. Visual screenshots for these three sizes
are attached to PRs that change the UI.

In `erp-web`, the route list is `e2e/routes.ts`: every new route is added there. The responsive spec
saves screenshots to `test-results/screenshots/<viewport>/<route>.png`. The shell spec also checks the
44 px tab targets, the sticky action bar sitting above the tab bar, bottom sheets on mobile and centered
dialogs on desktop, the rail and sidebar behavior, keyboard reachability with a visible focus ring, the
theme without a flash, and the offline banner. An axe scan checks WCAG 2.2 AA on every route in both
themes.
