# MyCents Flutter App — Progress

> Purpose: read this file first to get full context on the app without re-reading
> the whole codebase. Update it whenever a milestone changes state.

## What this app is

**MyCents** — AI-powered expense tracker. Scan a receipt → items get
auto-extracted and auto-categorized → user reviews/corrects → dashboard shows
spending analytics, a financial health score, and an AI (RAG) insight. Also
supports splitting a scanned receipt's bill among friends (visibility only, no
payments).

Full product spec lives in `../instructions.md` (one level up, in `App/`) —
that file is the source of truth for intended behavior; this file tracks what's
actually built against it.

## Current stage: UI-only prototype, fully mocked, no backend

This is deliberate, per `instructions.md` §0: **no network calls, no Firebase,
no real OCR/ML**. Everything runs offline against an in-memory mock store. The
real backend (FastAPI + Surya OCR + ByT5 extraction + MongoDB + RAG engine)
does not exist yet in this repo. The whole point of the architecture is that
the UI only ever talks to `MyCentsRepository` (an abstract interface), so a
`RestApiRepository` can later be dropped in without touching any screen.

Not yet a git repo (`git init` hasn't been run in `mycents_app/`).

## Tech stack (as built)

- Flutter + Dart, `flutter_riverpod` for state, `go_router` for routing
  (`StatefulShellRoute` for the bottom-nav shell).
- `fl_chart` for donut + trend charts, `google_fonts` (Inter), `image_picker`,
  `uuid`, `intl` (THB formatting).
- Light theme only, Thai Baht (฿) currency throughout, 8 fixed spending
  categories — all matches spec.

## Architecture

```
lib/
  data/
    repository.dart       — abstract MyCentsRepository (the backend seam)
    mock_repository.dart  — in-memory implementation (454 lines)
    seed_data.dart         — seeded users/receipts/items/friends/insights (389 lines)
    mock_scan.dart          — fake OCR/extraction result per sample receipt (276 lines)
  models/                — plain Dart models mirroring the future DB schema
  providers/              — Riverpod providers wrapping the repository
  routing/                — go_router config + bottom-nav shell
  theme/                  — palette tokens + ThemeData (Inter)
  features/                — one folder per screen/flow (see below)
  widgets/                — shared UI: category badge, amount text, confidence tag, etc.
assets/receipts/           — 4 sample receipt images (7-Eleven, Café Amazon,
                              Lotus's, McDonald's) used by the fake scan flow
```

`lib/` total: ~5,800 lines across 40 files.

### Repository interface (`data/repository.dart`)

Covers auth, receipts/expenses (CRUD), the fake scan pipeline
(`processReceipt` / `confirmReceipt`), analytics (`spendingByCategory`,
`spendingBySubcategory`, `spendingTrend`, `getInsight`, `getHealthScore`),
bill splitting (`createSplit`, `assignItem`, `getSplit`, `getSplitForReceipt`,
`searchUsers`), and notifications. This is a superset of the original spec in
`instructions.md` §6 — two things were added beyond spec during implementation:

- **Financial Health Score** (`getHealthScore`) — a weighted 0–100 composite
  score (model: `FinancialHealthScore` + `HealthScoreMetric`, tiers
  Excellent/Good/Fair/Needs Attention). Not in the original instructions doc;
  built as an extra analytics feature.
- **Subcategories** — every `Category` now has a `subcategories` list (e.g.
  Food & Dining → Restaurants, Fast food, Coffee & café, …) and
  `ExpenseItem.subCategory`, used for the Analytics drill-down. Also beyond
  the original spec, which only asked for top-level category drill-down.

### Models (`models/`)

`AppUser`, `Receipt` (+ `ReceiptStatus`: processing/needsReview/confirmed),
`ExpenseItem` (+ `matchStep` 1–6, `confidence`, `isManual`, `isCorrected`,
`subCategory`), `Category` (8-value enum with label/icon/color/subcategories
extension), `RagInsight`, `Friend`, `BillSplit` + `Assignment` (+
`SplitStatus`: draft/pending/settled, `ResponseStatus`: pending/accepted/
rejected), `AppNotification` (+ `NotificationType`), `HealthScoreMetric` +
`FinancialHealthScore`, `DateRange` (with `thisWeek`/`thisMonth` factories).

All match the spec's field lists; no gaps found.

### Seed data (`data/seed_data.dart`)

4 full receipts (matching the 4 sample images), ~17 standalone expense items
plus receipt line items, 5 mock friends, canned RAG insights. Spans the 8
categories with the "edibles → Food & Dining, never Groceries" rule respected.

## Screens built — status vs. spec (`instructions.md` §7)

All screens listed in the spec exist and are wired into `app_router.dart`.
Spot-checked for stubs/TODOs — codebase is clean; only two intentionally
disabled affordances exist ("Coming soon" snackbar on Login's forgot-password
link, and on Account Settings' edit-details action), both explicitly called
for by the spec rather than accidental gaps.

| # | Screen / flow | File(s) | Status |
|---|---|---|---|
| 7.1 | Nav shell (Home/History/Analytics/Profile + FAB) | `routing/app_shell.dart` | Built |
| 7.2 | Auth — Login / Register | `features/auth/*` | Built (mock: any non-empty email+password) |
| 7.3 | Home dashboard | `features/home/home_screen.dart` | Built |
| 7.4 | Capture → Confirm → Processing → Review | `features/capture/*`, `features/review/review_screen.dart` | Built, fake timer + staged status text per spec |
| 7.5 | Manual expense entry/edit | `features/manual_entry/manual_entry_screen.dart` | Built |
| 7.6 | Review & Categorize (auto vs needs-input) | `features/review/review_screen.dart` | Built |
| 7.7 | Transaction History (search/filter) | `features/history/history_screen.dart` | Built |
| 7.8 | Expense/Receipt Detail | `features/detail/receipt_detail_screen.dart` | Built |
| 7.9 | Analytics (donut, trend, RAG card, drill-down) | `features/analytics/analytics_screen.dart` | Built + health score extra (525 lines, largest screen file) |
| 7.10 | Bill Splitting | `features/bill_split/bill_split_screen.dart`, `split_summary_screen.dart` | Built |
| 7.11 | Notifications | `features/notifications/notifications_screen.dart` | Built |
| 7.12 | Profile & Settings | `features/profile/*` (profile, account_settings, category_tags, friends) | Built |

## What's NOT done / next steps

1. **No real backend.** Nothing here talks to FastAPI/MongoDB/Firebase. Next
   real milestone is building `RestApiRepository` against the actual API once
   it exists, and swapping it in via the Riverpod provider
   (`providers/repository_providers.dart`) — should be a small, contained
   change if the interface stays stable.
2. **No real OCR/ML.** `mock_scan.dart` returns pre-baked extraction results
   keyed by sample receipt id. Swapping in Surya OCR + ByT5 extraction is
   backend work, not Flutter work, but the Processing screen's staged-status
   UI will need to handle real (variable-length, failure-prone) timing instead
   of a fixed fake timer.
3. **No automated tests.** Only the default `test/widget_test.dart` scaffold
   exists — no real widget/unit tests written yet for any screen or the mock
   repository's logic.
4. **Not yet a git repo.** `mycents_app/` has no `.git` — needs `git init` +
   remote + push (mirroring what was just done for `db-data`) once the client
   repo on GitHub is ready.
5. **Account editing is a stub** ("coming soon") — intentional for now per
   spec, but will need real implementation eventually (editing display name,
   avatar, etc.) once there's a backend to persist it to.
6. **Not visually verified against `prototype.html`.** Spec §4/§9 milestone 9
   calls for a final pass comparing the palette/spacing against the team's
   original HTML mockup (`App/MyCents-Prototype-_standalone_3.html`) — hasn't
   been explicitly checked off.
7. Health Score and Subcategory drill-down are implemented but are additions
   beyond the written spec — worth confirming with the team/report that these
   are wanted features before they're documented as final, in case the
   capstone report needs to be updated to describe them.

## Quick orientation for next session

- Start at `data/repository.dart` to see the full contract, then
  `data/mock_repository.dart` for how it's currently backed.
- `providers/repository_providers.dart` is where the repository gets swapped
  (currently only binds `MockRepository`).
- Each `features/<name>/` folder is self-contained per screen; `app_router.dart`
  is the map of how they connect.
- Category rules (8 fixed categories, edibles→Food&Dining) are centralized in
  `models/category.dart` — don't duplicate that logic elsewhere.
