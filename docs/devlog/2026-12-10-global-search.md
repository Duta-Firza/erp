# 2026-12-10 — The global search

- **Phase:** Cross-cutting (brand and experience)
- **Features:** PLT-05: done (approved on 2026-12-10 with every recommendation).
- **Repos touched:** erp / erp-web

## Done
- **The owner approved PLT-05** with the three recommended answers:
  - the sources are pages, colleagues and Bantuan;
  - on phones, a search icon sits in the top app bar;
  - there are no recent searches.
- **erp-web #75: the global search.**
  - From 768 px a field fills the content header's free space: "Cari menu, rekan, atau bantuan", with
    the ⌘K or Ctrl K hint.
  - On phones a search icon sits before the bell.
  - ⌘K / Ctrl+K opens and closes it on every signed-in page.
  - It opens as a dialog near the top from 768 px, and as a full-screen sheet with "Batal" on phones.
  - Before anything is typed, the main menu shows. Typing shows up to five results each for:
    - **Menu**: the role-aware navigation, "Notifikasi" and the account pages, with synonyms in both
      languages, so "izin" finds Cuti and "leave" works in Indonesian too;
    - **Rekan kerja**: the directory endpoint after a 250 ms pause, with "Lihat semua di Direktori";
    - **Bantuan**: the existing article search.
  - ↑/↓ moves across the groups and Enter opens.
  - With no result, BILO's `search` pose shows "Hmm, belum ketemu …".
- **Bantuan:** "Mengenal BILO" gains a step for the search.
- **Docs:** the PLT-05 implementation notes, `responsive-layout.md` (the shell table and the content
  header), `components.md` and PROGRESS.

## Decisions
- **Options are links with `role="option"`.** The input keeps focus and points at the active option,
  as the WAI-ARIA combobox pattern asks. Enter clicks the active link, so the keyboard, a click and a
  tap all go through the same router link. No command-palette library was added.
- **A colleague group with nothing to show disappears** when the other groups have results, rather
  than saying "nobody". When nothing matches anywhere, the empty state offers Bantuan and Direktori.
- **"Coba lagi" after a failed colleague search is an option** of that group. A button inside the
  listbox would break its structure and be out of the keyboard's reach.
- **Each menu result names its sidebar group** ("Pengaturan · Pengaturan perusahaan"). Several pages
  share short labels such as "Pengaturan" or "Hari libur", and the group tells them apart.

## Open questions
- None. Records by number (a leave request, an attendance day) stay out of scope until the owner asks
  for them, since they need a new API and a permission review.

## Problems and notes
- **The first CI run failed Lighthouse.** The search was bundled with the signed-in shell, so every
  page loaded the dialog, the menu index and Bantuan's article index with its content. `/df/leave`
  scored 51 against its floor of 55, with 1.19 s of TBT. The dialog now loads on first use, and the
  shell keeps 3 KB gzip, so a new shell feature should stay lazy in the same way.
- The first full unit run after adding the search had 14 failures. They did not come back in three
  later runs, nor when the failing files ran on their own, so they look like a cold-cache timing
  hiccup. Watch for them in CI.

## Next step
- OPS-08 (page data preloading): specify it, then build it.
- OPS-01 (staging), once a VPS and a domain are available.
