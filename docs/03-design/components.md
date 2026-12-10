# Component Inventory

Shared components live in `erp-web/src/components/`. Primitives come from shadcn/ui in
`components/ui/`. The foundation set landed in FND-08 (status `done`); the rest is built as features need
it. Update the status column when a component lands. The dev-only gallery at `/dev/components` shows
every component (it is on in `pnpm dev` and in the e2e build, and off in production builds).

| Component | Purpose | Mobile behavior | Desktop behavior | Status |
|---|---|---|---|---|
| AppShell | Layout frame per breakpoint | Top bar + bottom tabs | Sidebar (rail on tablet) | done |
| TopAppBar | Title, back, actions | Compact, with back arrow on detail pages | Hidden (identity is in the sidebar; the title is in PageHeader) | done |
| BottomTabBar | Primary navigation | Fixed bottom, safe-area aware, badges; an item may set a shorter `tabLabel` (for example "Hari libur") | Hidden | done (badges: the waiting count on "Persetujuan", APR-02) |
| Sidebar / IconRail | Primary navigation | Hidden | Grouped links, collapsible | done |
| CompanySwitcher | Change active company | Bottom sheet list | Popover list | done: bottom sheet from the top app bar on mobile; popover from the rail or sidebar header |
| PageHeader | Title, description, actions; `help` adds a "?" (HelpButton) that opens the page's guide | Title and description; actions wrap below (an overflow menu comes with the first page that needs one) | Title + toolbar | done (`help`: OPS-06) |
| ResponsiveDialog | Dialog that adapts | Bottom sheet | Centered dialog | done |
| ResponsiveList / DataTable | Collections | Card list with infinite scroll | TanStack Table with sort, filter, pagination | partial: card lists below 1024 px, shadcn table with fixed columns on desktop, cursor pagination via `useCursorList`; no sorting yet |
| List / ListItem / ListCheckboxItem | Rows in a card-style list | Avatar/icon, title, description, an optional row of badges (`meta`), trailing status; link or button rows get a chevron. ListCheckboxItem is the row of a select mode: the whole row labels a native checkbox, 56 px tall, disabled rows dimmed | Same | done (checkbox rows and `meta`: IAM-03) |
| Card / StatCard | Grouped content, KPIs | Full width | Grid | done |
| StatusBadge | Status with color + label + icon (success, warning, danger, info, neutral) | Same | Same | done |
| AccountStatusBadge | Whether a person can sign in: Belum diundang, Undangan terkirim (with the date), Kedaluwarsa, Aktif, Nonaktif (disabled by a Group Super Admin) | In the card's badge row and the detail header | A table column (the date under the badge) | done (IAM-03; Nonaktif: IAM-04) |
| DirectoryProfile | A colleague's profile (PPL-03): photo, name, position and department, "Kirim email" and "Telepon" (when shown), then Jabatan, Atasan & tim (people link to their profiles) and Kepegawaian (only when the API sends it) | Its own full-screen page | Beside the list (tablet split) or as a side panel next to the table (desktop); the open row has an accent edge | done (PPL-03) |
| UserStatusBadge | A group user's account status: Aktif or Nonaktif | Card badge row | Table column | done (IAM-04) |
| SessionRow (DeviceIcon) | One active session: a device icon by kind (desktop, phone, tablet, unknown), "Browser · system" or "Perangkat tidak dikenal", IP and last activity, the sign-in time, "Perangkat ini" on the current one, and "Keluar" on the others | A row of a card list; "Keluar dari semua perangkat lain" is sticky above the tab bar | Same, inline | done (IAM-04) |
| FormField set | Input, select, date, time, textarea, file | Large touch targets, native pickers where good | Standard sizes | partial: FormField (label, help text, error attached to the control, extra `describedBy`), Input (incl. native date/time), NativeSelect, Textarea, Label. Files: LogoField (below). |
| DateRangePicker | Leave dates, report ranges | Full-screen sheet calendar | Popover calendar | planned (attendance reports use two native date fields in the filter sheet) |
| SubNav | Sub-tabs inside a section (Absensi: Saya, Tim, Laporan) | Scrollable row of 44 px tabs under the top app bar | Tabs under the page header | done (ATT-08) |
| DaySwitcher / MonthSwitcher | Previous/next day or month with the label in between | 44 px buttons | 36 px buttons | done (ATT-08, ATT-09) |
| Calendar / DayList | A month of attendance days: a 7-column grid with Monday first, status dots, a legend, today outlined and future holiday names; or day cards newest first | Fits 360 px without scrolling | Calendar with the day detail in a side panel | done (ATT-08) |
| MonthSummary | Summary tiles for a month (Hadir, Terlambat, Pulang cepat, Tidak hadir, Tidak lengkap, Total jam kerja, Libur, and Cuti in steps of 0.5 from ATT-13) | Two columns | Four columns on tablet, one row on desktop | done (ATT-08) |
| DayDetailView | A day's status, schedule, events, minutes and a lazy map of the day's coordinates | Bottom sheet | Side panel | done (ATT-08) |
| ClockEventRow / FlagBadges | One clock event: time, kind, place label or address (coordinates as the fallback), flag badges including Offline and "Dicatat oleh HR", and the note. GeocodingAttribution adds the provider line when an address shows | Same | Same | done (ATT-05, ATT-06, ATT-11) |
| HrClockOutSheet | Record a missing clock-out: local time and a reason of at least 10 characters | Bottom sheet | Dialog | done (ATT-11) |
| CountBadge | A small count on an icon or a link ("9+" above nine), named in words for screen readers ("Notifikasi, 3 belum dibaca") | Same | Same | done (PLT-04) |
| LoadMore | Infinite scroll: loads the next page when it comes into view, with a "Muat lagi" button as the fallback | Same | Same | done (PLT-04) |
| NotificationBell / NotificationList / NotificationItem | The unread count, and the list of notifications: icon by category, title, text, time, the company code for people in several companies, unread rows marked | The bell links to `/notifications`, a full page with "Semua"/"Belum dibaca" | The bell opens a panel (at most 400 px wide and 70dvh) with the latest 20 and "Lihat semua" | done (PLT-04) |
| PushDeviceCard / PushPromptCard / InstallGuideSheet | Push on this device: on, off, blocked, unsupported, not configured, and iOS outside the Home Screen with the install guide; the prompt card on Home and in "Menunggu" ("Nanti saja" hides it for 30 days) | Cards; the guide is a bottom sheet | Cards; the guide is a dialog | done (PLT-04) |
| ApprovalCard | One request waiting for a decision: the requester's photo, name and position, the type, the card's title, subtitle and period, "Langkah 1 dari 2", "Menunggu 2 hari", "Tolak" and "Setujui" (44 px) | Card list | Table row with a checkbox (bulk approval) | done (APR-02) |
| DecisionSheet | Approve with an optional note, or reject with a required reason (5–500 characters, with a counter); explains a decision someone made first | Bottom sheet | Dialog | done (APR-01) |
| ApprovalTimeline (ApprovalSteps, ApprovalHistory) | A request's steps with their approvers and statuses, and its history: submitted, approved with the note, rejected with the reason, skipped with why, reassigned, withdrawn, cancelled | Same | Same | done (APR-01), used by the leave and correction detail pages |
| ReassignSheet | Move a step to up to five other members, with a reason | Bottom sheet | Dialog | done (APR-01) |
| BulkApproveDialog / BulkResults | Approve up to 50 selected requests with one shared note, then the summary ("2 disetujui, 1 gagal") with each failure's reason | — (desktop only) | Dialog | done (APR-02) |
| TypeChips | Filter chips by request type with counts ("Cuti (3)", "Semua (5)") | Scrollable row | Same | done (APR-02) |
| LeaveColorDot | A leave type's colour, always next to its name | Same | Same | done (LEV-01) |
| LeaveTypeForm | A leave type and its policy in sections (Jenis, Saldo, Sisa cuti, Pengajuan, Lampiran, Yang berhak); fields that do not apply are hidden | Full-screen page, "Simpan" sticky | Full page with the sections in a column | done (LEV-01, LEV-02) |
| LedgerList | Balance entries grouped by month: entry icon, label, date, "+12"/"−3" and the running balance | Card list | Table | done (LEV-03) |
| AttachmentField | Attach a file to a request: camera or files, the upload progress, replace and remove | Same | Same | done (LEV-04) |
| TypePicker | Pick a leave type: grouped by category, with the colour, rule line, description and "Berhak mulai …" | Bottom sheet | Dialog | done (LEV-04) |
| ColleaguePicker | Pick a colleague from the directory (the leave handover) | Bottom sheet | Dialog | done (LEV-04) |
| HalfLeaveMarker / HalfLeaveBadge / DayLeaveLine | Leave on attendance days: a half-filled marker in the calendar and legend, the "½ cuti" badge, and a line with the leave type's colour dot, name and portion | Same | Same | done (ATT-13) |
| CorrectionEditor | The changes of a correction: "Ubah jam", "Hapus" and "Tambah absen masuk/pulang" (a time sheet with "Hari berikutnya"), at most six | Same | Same | done (ATT-12) |
| BeforeAfter (CorrectionDayCard) / CorrectionStatusBadge | A day before and after a correction (status, worked minutes, events with voided ones struck through), and the correction's status | Stacked cards | Side by side | done (ATT-12) |
| BalanceCard | One leave type's balance: available days, balance and pending, entitlement and carry-over, days about to expire, the next grant or eligibility | Card list | Grid | done (LEV-06) |
| LeaveRequestRows | A person's leave requests: type with colour, dates, days, status | Card list | Table | done (LEV-06) |
| NewLeaveButton | "Ajukan cuti", disabled offline | Sticky action | In the "Cuti" layout's header from 1024 px | done (LEV-06) |
| HomeLeaveCard | The leave entry on Home: the main balance and upcoming leave, linking to "Cuti" | Card | Card in the Home grid | done (LEV-06) |
| DayStrip / WeekGrid / MonthGrid / EntrySheet | The team leave calendar: day chips for a week, people by day, a month grid, and one entry's details | Day chips and month grid; entry in a bottom sheet | People-by-day grid from 768 px; entry in a dialog | done (LEV-07) |
| LeaveExport | The XLSX or CSV export of a Kelola view, with the view's filters | Overflow menu action | Toolbar button | done (LEV-08) |
| AdjustSheet / HrCancelSheet | Adjust a balance (type, leave year, days, reason, note; confirms before going below the negative limit), and cancel a leave as HR with a reason | Bottom sheets | Dialogs | done (LEV-08) |
| FilterSheet / FilterBar | Filtering lists | Sheet with chips | Inline bar | done: FilterSheet with FilterChips on mobile; inline filter bar on desktop |
| StickyActionBar | Primary action on forms and details | Fixed above the tab bar | Inline at the end of the content, right-aligned | done |
| SelectionBar | Bulk actions for the selected rows of a list (for example "Undang") | Fixed above the tab bar like StickyActionBar: clear button, live "N dipilih" count, actions | Floats at the bottom of the content (sticky) while the list scrolls | done (IAM-03) |
| EmptyState / ErrorState / OfflineBanner | System states. `EmptyState` takes `illustration` (a BILO pose) and `illustrationSize`; without them it shows the icon. `ErrorState` shows BILO `error` at `sm` unless `compact`; it takes `error`, and for signed-in people adds "Laporkan masalah", which opens the feedback form with the failed request's ID | Same | Same | done (BILO: BRD-01; report: OPS-06) |
| Skeleton | Loading placeholders | Same | Same | done |
| Toast | Feedback (sonner) | Top, below the app bar | Bottom right | done |
| ConfirmSheet | Destructive confirmation | Bottom sheet | Alert dialog | done |
| LocationMap (MapPreview) | A map with a pin and radius circle, or the circles of several locations; tap to pick a point | Fluid width, 224 px tall, 44 px zoom buttons | 288 px tall, 36 px zoom buttons | done (ORG-04): Leaflet + react-leaflet with OpenStreetMap tiles and attribution, lazy loaded; an offline notice replaces the map, and tile errors are explained. The clock-in preview (ATT-04) and the team map (ATT-09) reuse it. `markers` (with a tone) show people; they stay out of the tab order, and a list next to the map always carries the same information |
| WeekdayPicker | Choose working days (ISO 1–7) | Toggle chips on native checkboxes, 44 px, four per row | Seven in a row from 640 px | done (ORG-07) |
| DepartmentTree | A collapsible tree as an indented list | Indents at most four levels, then shows the path; detail in a bottom sheet | Tree with a detail panel | done (ORG-05) |
| Avatar / CompanyBadge | Person and company identity | Same | Same | done: Avatar (24/32/40/56/64 px) with initials fallback, an optional brand ring, and `onImageError` (presigned image URLs expire: refetch, then the new URL is tried); CompanyAvatar shows the logo or the code; CompanyMark is the logo, or the BrandDot when there is none. People's photos (`avatarUrl`, PPL-05) show in the shell's user menu, the More page, employee lists, details and pickers |
| LogoField | Upload, replace or remove a logo in a form (group settings, company form) | Avatar-style preview, "Unggah logo"/"Ganti" and "Hapus" (44 px); picking opens the photo library or files; a progress bar with cancel (UploadProgress) while the file goes straight to storage; type and size checked before uploading; errors under the field | Same | done (PLT-02) |
| FormDialog | Create and edit forms | Full-screen form with a pinned footer | Dialog from 768 px; with `layout="panel"`, a full-height side panel on the right from 1024 px (forms with a map or many sections) | done |
| QueryStates / NoAccessState / OfflineState | Standard loading, error, no-permission and offline handling for a query. `NoAccessState` shows BILO `security` and `OfflineState` BILO `offline`, at `sm`; `compact` (passed on by `QueryStates`) keeps the icon inside cards, panels and pickers | Same | Same | done (BILO: BRD-01) |
| UserSearchDialog | Pick a user by name or email | Bottom sheet | Dialog | done |
| EmployeePickerField | Pick one active employee of the company (manager, department head, new manager for reports) | A field with the chosen person and Choose/Change/Clear (44 px); the search opens in a bottom sheet | Dialog | done (PPL-01) |
| PasswordInput | Password field with show/hide | Same | Same | done |
| OtpInput | A six-digit one-time code: one field (not six boxes) so paste and one-time-code autofill work, a numeric keyboard, and `onComplete` at six digits | 44 px tall | Same | done (OPS-05) |
| QrCodeImage | The API's QR code SVG for the authenticator app, on a white tile in both themes | Same | Same | done (OPS-05) |
| RecoveryCodeList | Ten recovery codes shown once, in two columns, with "Salin" and "Unduh (.txt)"; the file is built in the browser | Same | Same | done (OPS-05) |
| PasswordConfirmSheet | Asks for the current password before a sensitive change when the sign-in is older than 10 minutes (2FA setup, new recovery codes, turning 2FA off) | Bottom sheet | Dialog | done (OPS-05) |
| NewPasswordFields / PasswordPolicyHints | Choose a new password (reset, change, activation) | New password with a live checklist under it (length, not the email, not a common password; each item says in words whether it is met), then "type it again"; both `autocomplete="new-password"` | Same | done (IAM-02) |
| PublicPage | Frame of the pages used without a session (sign in, forgot and reset password, activate) and of the forced 2FA setup. `hero` adds BILO; `wide` gives a card of at most 560 px from 768 px (the 2FA setup). Every public page's footer links to `/privacy` | Full screen: group logo and name, title, content, language switch at the bottom; scrolls with the keyboard open | Centred card on a muted background from 768 px | done (IAM-02, BRD-01, OPS-05) |
| Long-form public page | `/privacy`: the public frame with a readable column of headed sections, signed in or not | Full width with the 16 px gutter | A centred text column | done (OPS-05) |
| SignedInShell | The app shell of a signed-in person (search, user menu, notification bell), shared by the `_app` routes and Bantuan, which sits outside `_app` | Top bar (search icon, bell, user menu) + bottom tabs | Sidebar and the sticky content header (toggle, search field, language, theme, bell, user menu) | done (OPS-06; content header 2026-12-09; search 2026-12-10) |
| GlobalSearch / SearchField / SearchButton | One combobox for pages ("Menu"), colleagues ("Rekan kerja") and Bantuan articles, at most five per group, with ↑↓, Enter, Esc and ⌘K / Ctrl+K; BILO `search` when nothing matches | Full-screen sheet from the top bar's icon, with "Batal" | Dialog near the top from the header's field | done (PLT-05) |
| RouteErrorPage | The router's default error page: BILO's ErrorState with a retry, and the error reported to Sentry when it is on | Same | Same | done (OPS-04) |
| HelpButton / HelpSheet | The "?" in PageHeader, and the guide it opens over the page so a form in progress keeps its state, with "Buka di Bantuan" | Bottom sheet (90dvh); a dialog on tablets | Side panel of at most 480 px from 1024 px | done (OPS-06) |
| UiHintChip | A non-interactive look-alike of the control a guide step names (button, tab, menu item, field, switch), with its icon and real label; its kind is read out for screen readers | Same | Same | done (OPS-06) |
| FeedbackSheet / useFeedback | "Kirim masukan": category, message with a counter, optional screenshot, and "Info yang ikut terkirim"; disabled offline. `useFeedback().open()` opens it from anywhere (Bantuan, user menu, ErrorState) | Bottom sheet | Dialog | done (OPS-06) |
| System status cards | "Status sistem": the overall state, then the services, worker, versions and integrations, the queues and the scheduled jobs, each with a status badge; a queue's failures open in a sheet | Cards | From 1024 px, two columns (services, worker and versions; the queues table), then the scheduled jobs table at full width | done (OPS-04) |
| Steps | Where a multi-step flow is (the employee import): numbered steps, done ones ticked, the current one marked | Wraps; numbers and labels | One row with connectors | done (PPL-04) |
| ImportRows | The rows of an import preview: row number, person, number, status badges ("Siap", "Bermasalah", "Akun terhubung") and each translated `{ field, code }` problem | Card list, problems under the badges; "Hanya yang bermasalah" switch above; Batalkan and Impor sticky above the tab bar | Table with a problems column | done (PPL-04) |
| ClockButton | Large clock-in/out action with GPS status | Full-width hero button, at least 56 px, in the Today card | Card button | done (ATT-04): one tap locates and sends automatically when the accuracy is good; the GPS status line shows the accuracy and the nearest location with its distance |
| TodayCard | Today's attendance on Home: server time, schedule or holiday line, state, ClockButton, GPS status, "Tambah catatan", today's events with place labels and flag badges, and "Lihat peta" (inline LocationMap with the last located event and the work-location circles) | Full width at the top of Home | Card in a 2-column grid from 768 px | done (ATT-04): hidden on `NOT_AN_EMPLOYEE` |
| Clock sheets | ConsentSheet ("Saya mengerti"), LowAccuracySheet ("Coba lagi" / "Tetap kirim"), LocationHelpSheet (steps for Android Chrome and iOS Safari), NoteSheet (a required note resends with the same Idempotency-Key) | Bottom sheets | Dialogs from 768 px | done (ATT-04) |
| YearSwitcher | Previous/next year with the year in between (holiday calendars) | 44 px buttons | 36 px buttons | done (ATT-01) |
| DateChip | A compact day and month block that starts a row (holidays) | Same | Same | done (ATT-01) |
| HolidayMonthList | Holidays grouped by month: DateChip, name, type badge ("Nasional", "Cuti bersama", "Perusahaan"), the "Diliburkan" switch for group holidays, an overflow menu for company holidays | Month groups below 1024 px | Table on desktop | done (ATT-01) |
| EmployeeSelectDialog | Pick several active employees at once (schedule assignment), capped at 200 | Bottom sheet with ListCheckboxItem rows and a live count | Dialog | done (ATT-02) |
| SwitchRow / ChoiceChips | A settings row with a label, help text and a switch; toggle chips for a subset of options (work arrangements) | 44 px rows and chips | Same | done (ATT-03) |
| SegmentedControl | A few mutually exclusive options (theme, language) on native radios | Full width, 44 px options | Fits its content | done |
| Switch | An on/off setting that is saved with its form (for example "Tampilkan nomor telepon di direktori") | A row: label and help text on the left, the switch on the right in a 44 px tall area; the label toggles it too | Same | done (PPL-05) |
| AccountLayout | The account area's frame (`/account/...`: profile, password, devices, companies) | Each section is a full-screen page; the hub lists the sections, and each section has a way back to "Akun saya" | A section menu on the left (active item tinted like the sidebar) and the page on the right | done (PPL-05) |
| ProfilePhoto | The person's own photo in "Akun saya" | Avatar 64 px, name and email, "Tambah foto"/"Ganti foto" and "Hapus foto" (asks first); saved as soon as it is uploaded, with the progress bar and errors of LogoField | Same | done (PPL-05) |
| BrandMark | App mark next to the app or company name (decorative): BILO's head on Navy, identical to `public/favicon.svg` | Top app bar | Sidebar header | done (BRD-01) |
| BiloIllustration | BILO in one of the registry poses (`welcome`, `happy`, `notification`, `empty`, `error`, `loading`, `thinking`, `tip`, `offline`, `security`, `search`, `mark`) at `xs` 40, `sm` 72, `md` 128, `lg` 200 or `xl` 280 px; decorative unless titled ([bilo.md](bilo.md)) | Same | Same | done (BRD-01) |
| BiloHero | The auth pages' greeting with BILO | BILO `sm` in a row beside the greeting, above the title | BILO `xl` beside the form card from 1024 px | done (BRD-01) |
| BiloLoading | Full-screen or inline loading with BILO `loading` and a short line | Same | Same | done (BRD-01): the `_app` pending component |
| BiloSuccess | A result panel with BILO `happy`, a title, a description and actions | Same | Same | done (BRD-01) |
| BiloGreeting | Home's greeting: time of day, first name, one context line, an optional action | Same | Same | done (BRD-01) |

**Wide tables:** a table with more than about eight columns (the attendance recap) starts at the `xl`
breakpoint (1280 px). Below that, it renders as two-column cards. `Table` takes
`containerClassName`, so its header can stick to the page.

**Selected rows** in a list/detail split are marked with an accent edge, not a tinted background,
whenever the row carries badges: a tint lowers the badges' contrast below WCAG AA (ATT-02).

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
| Tabs | 44 px tall below 1024 px, solid focus ring, muted text for inactive tabs. |
| DropdownMenu | 44 px items below 1024 px. |
| Popover, Table | As generated, with the solid focus ring. The table never renders below 1024 px (card lists instead). |

There is no drawer library: bottom sheets are Radix dialogs styled per breakpoint, so they have no
drag-to-dismiss gesture. They close with the close button, a tap on the overlay or Escape.
