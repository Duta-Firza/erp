# Voice and Tone — Friendly Professional (BRD-02)

**Status:** done · **Owner approval:** approved · **Approved on:** 2026-12-08

BILO by Duta Firza speaks like a friendly, competent colleague. It is warm and simple, and it helps
without lecturing. When information matters, it stays clear and professional. The character that
goes with this voice is in [bilo.md](bilo.md).

**Owner decision (2026-12-08):** the Indonesian UI addresses people as **"kamu"** (and "-mu"), not
"Anda". This reverses the earlier rule ("Anda, never kamu", 2026-12-01). It applies to the web app,
notifications and emails.

## Principles

1. **Friendly and close.** Write as you would to a colleague you respect: "kamu", "yuk", "ya", "sip"
   where they fit.
2. **Simple and clear.** Use short sentences and everyday words: "bisa" rather than "dapat", "sudah"
   rather than "telah". Avoid "Silakan" and "Mohon".
3. **Positive, with a way forward.** Every problem comes with what to do next.
4. **A little humour, rarely.** Only in light moments (empty states, success, loading), never in
   errors that cost the user something.
5. **Professional when it matters.** Approvals, leave balances, attendance records, security, and
   later payroll and finance stay plain and precise. Friendly, yes; jokey, no.
6. **No blame.** "Ups, ada kendala", never "Kamu salah memasukkan…".

## Rules by context

| Context | Rule | Example |
|---|---|---|
| Greeting, welcome | Warm, short | "Halo! Senang bertemu lagi. Yuk, mulai aktivitasmu!" |
| Loading (long) | BILO may speak | "Sebentar ya, BILO sedang menyiapkan semuanya." |
| Empty state | Say what is missing, then the next step | "Belum ada data karyawan. Yuk, tambahkan anggota tim pertama!" with the CTA "Tambah Karyawan" |
| Search with no results | Suggest another try | "Hmm, belum ketemu yang kamu cari. Coba kata kunci lain, yuk." |
| Error | What happened, whether data is safe, what to do | "Ups, data belum bisa dimuat. Datamu aman. Coba lagi sebentar lagi, ya." |
| Form validation | Short and inline, no BILO, no jokes | "Email wajib diisi." |
| Success | Clear, can celebrate a little | "Berhasil! Data kamu sudah tersimpan." / "Sip! Pengajuan cuti berhasil dikirim." |
| Notification | The information first, in one sentence | "Ada 3 pengajuan yang menunggu persetujuanmu." |
| Approvals, balances, security | Precise, numbers and dates exact, no humour | "Saldo cuti tahunanmu tidak cukup untuk 3 hari. Sisa: 2 hari." |
| No access | Neutral, with a way out | "Sepertinya kamu belum punya akses ke halaman ini. Hubungi admin perusahaanmu kalau kamu memerlukannya." |
| Offline | Calm and practical | "Koneksi internet sedang bermasalah. Periksa jaringanmu, ya." |
| Session expired | Reassuring | "Sesimu sudah berakhir. Masuk lagi untuk melanjutkan, ya." |

## Before and after

| Context | Avoid | BILO's voice |
|---|---|---|
| Login | Login successful | Halo! Senang bertemu lagi. Yuk, mulai aktivitasmu! |
| Loading | Loading data... | Sebentar ya, BILO sedang menyiapkan semuanya. |
| Empty state | No data available | Belum ada data di sini. Yuk, tambahkan yang pertama! |
| Error | Something went wrong | Ups, sepertinya ada kendala. Yuk, coba sekali lagi. |
| Success | Data saved successfully | Berhasil! Data kamu sudah tersimpan. |
| Notification | You have pending approvals | Ada 3 pengajuan yang menunggu persetujuanmu. |
| Search | No results found | Hmm, belum menemukan yang kamu cari. Coba kata kunci lain, yuk. |
| Permission | Access denied | Sepertinya kamu belum punya akses ke halaman ini. |
| Offline | Network error | Koneksi internet sedang bermasalah. Periksa jaringanmu, ya. |

## Style details

- **Forms of address:**
  - "kamu" as subject or object ("kamu belum punya akses");
  - "-mu" for possession ("akunmu", "persetujuanmu");
  - never mix in "Anda".
- **BILO's name in copy:** only where BILO speaks, such as long loading or the greeting. Never in every
  sentence, and never in notifications or emails, where the product is "BILO" only as a name ("Buka
  BILO").
- **Emoji:** none in the UI, notifications or emails. BILO's face carries the emotion.
- **Buttons:** short verbs in the casing the UI already uses, mostly sentence case: "Ajukan cuti",
  "Setujui", "Coba lagi". The big Home clock button stays "Absen Masuk".
- **Product name:**
  - "BILO" in running text;
  - "BILO by Duta Firza" where the full name is needed (the PWA name, email footers, page titles on the
    public pages).

  Strings use the variables `{{appName}}` and `{{appFullName}}` instead of the literal name.
- **Unchanged:** labels, table headers and field names stay plain nouns ("Tanggal", "Jenis cuti").
- **Notification and email privacy (PLT-04):** no leave type names, reasons, attachments or balances
  in push and email. The friendlier tone does not change this.

## English

English is secondary. It follows the same principles in natural English: "you", contractions where
they read well ("You're offline"), short sentences, and no exclamation marks except in success and
greetings.

## Scope

- **erp-web:** every `id` string in `src/i18n/locales/id/*.json`, with `en` refreshed to match. Keys stay
  stable.
- **erp-api:**
  - notification renderers (full and public variants);
  - email templates and their layout;
  - the push test message;
  - localized problem details and approval card texts;
  - import messages and flow labels.
- **Unchanged:**
  - seeded data already in the database, such as leave type names;
  - API error codes and contracts.
- **Specs:** copy quoted in specs written before 2026-12-08 is historical. The locale files and the
  API's copy tables are the source of truth.

## Implementation notes (2026-12-08)
- **erp-api #57:**
  - **Rewritten copy:** the 13 notification types, both variants; the 6 emails and their layout; the
    push test message; the localized details; the import messages and their instruction sheets.
  - **Unchanged on purpose:** flow step labels, ledger labels, rule lines and "Pengajuan tidak
    tersedia" do not address the user. Email buttons keep sentence case ("Aktifkan akun").
  - **Shared layout:** the email greeting is shared in `layout.ts`. Indonesian keeps "Halo {name},",
    and English uses "Hi".
  - **Email footer:** "Email ini dikirim otomatis oleh {group} melalui BILO by Duta Firza, jadi tidak
    perlu dibalas."
  - **`voice.spec.ts`** renders every notification type and email in both languages. It fails on
    "Anda", "Silakan", "Mohon", "ERP" used as the product name, or private details in a public
    variant.
- **erp-web:**
  - The auth heroes, BiloLoading and the brand page were written in the new voice with BRD-01
    (erp-web #50).
  - #51 rewrote `attendance`, `leave` and `approvals`, and #52 rewrote `common`, `iam`, `platform`,
    `org`, `people` and `dev`. No "Anda", "Silakan", "Mohon", "telah" or "tidak dapat" is left in the
    `id` files. The only hits are "Andal" (a personality trait) and an example in the "avoid" column
    of the brand page.
  - **Recurring patterns:**
    - a search with no hits: "Hmm, belum ketemu {X} yang cocok." with the shared
      `common:states.searchHint`;
    - created and saved toasts: "Sip, {name} sudah ditambahkan." / "Berhasil! … sudah tersimpan.";
    - errors add "datamu aman" where that is true;
    - "lebih dulu" replaces "terlebih dahulu", and "kalau" replaces "jika" and "bila".
  - **Kept on purpose:** "Tidak ada akses" stays as the no-access title (neutral, and shared by many
    tests). Reactivation keeps "kembali" ("Aktifkan kembali {name}?").
  - **Home:** "Ringkasan hari ini." was removed, because the greeting replaces it.

## Acceptance criteria

- [ ] No "Anda", "Silakan" or "Mohon" is left in the Indonesian UI, notifications or emails.
- [ ] Empty states are specific to their module, and errors say what to do next.
- [ ] Important information (approvals, balances, attendance records, security) stays precise.
- [ ] `id` and `en` keep identical keys. Every changed string is updated in the unit and e2e tests.
- [ ] Emails and notifications use the new voice and the product name from one place.
