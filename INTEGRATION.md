# Running the app against the real backend

By default the app runs entirely on `MockRepository` — no network, no
backend, no GPU. It switches to the real services only when both URLs are
defined at build time, so a teammate can always demo the UI as-is.

## The three pieces

```
  Flutter app ─┬─ photos ──> engine   (GPU host, over ngrok)  OCR + extraction
               └─ everything else ──> backend (FastAPI + Supabase Postgres)
```

The app talks to the engine **directly** rather than through the backend:
routing multi-megabyte photos through the backend first would double the
upload for no benefit.

## Run it

```bash
flutter run \
  --dart-define=API_BASE_URL=http://192.168.1.20:8080 \
  --dart-define=ENGINE_BASE_URL=https://mycents-engine.ngrok.app \
  --dart-define=ENGINE_API_KEY=<the engine key>
```

`API_BASE_URL` must be an address the **phone** can reach. `localhost` is the
phone itself, so on a physical device use your machine's LAN IP and start the
backend with `--host 0.0.0.0`:

```bash
cd server && uv run uvicorn app.main:app --host 0.0.0.0 --port 8080
```

Omit all three defines and you get mocks. Define only `API_BASE_URL` and the
app still uses mocks — scanning needs the engine, so `useRealBackend`
requires both.

### On the engine key

Anything compiled into a mobile binary is extractable. The key stops a
stranger who finds the tunnel URL from burning GPU time; it does not protect
against someone holding the APK. If the engine is ever exposed beyond a demo,
put it behind the backend instead of calling it from the client.

## What each screen calls

| Flow | Calls |
|---|---|
| Sign in | `GET /api/v1/me` — upserts the user; the first authenticated call after Google sign-in *is* registration |
| Scan | engine `POST /v1/extract` → user confirms → backend `POST /api/v1/receipts/categorize` |
| Review & confirm | `PATCH /receipts/{id}/items/{iid}` per user-set item → `POST /receipts/{id}/confirm` |
| History | `GET /api/v1/expenses` |
| Analytics | `GET /api/v1/analytics/{by-category,by-subcategory,trend,summary}` |
| Splits | `POST /api/v1/splits`, `GET /receipts/{id}/split`, `GET /assignments/{id}`, `PATCH .../respond\|insist\|reassign\|discard\|amount` |
| Notifications | `GET /api/v1/notifications` |

## Behaviour worth knowing

**Only user-set categories are sent back.** `confirmReceipt` PATCHes an item
only when `isUserSet` is true. Re-sending an item the pipeline resolved on its
own would flag it `is_user_corrected` and feed the learning loop a
"correction" the user never made, polluting the product table with the
pipeline's own guesses.

**A 409 on confirm is not a bug.** It means an item still has no category —
the backend refusing to let an unreviewed guess into the user's spending
totals. Surface it as "you still have items to categorize".

**Items needing review carry a placeholder category.** The backend sends
`category: null` for stage-6 items, but `ExpenseItem.category` is
non-nullable. The mapper substitutes a placeholder AND forces
`matchStep: 6, confidence: 0`, so `needsInput` is true and the review screen
demands a real choice. The placeholder is never sent back as a decision.

**Money crosses the wire as a string** (`"18.00"`), because Postgres
`numeric(12,2)` serializes that way and binary floats cannot represent 0.1 —
item prices would stop summing to the receipt total. `Mappers.money` is the
only place it becomes a double.

**Page order is load-bearing.** The engine concatenates per-page OCR text in
the order received, so an item split across a page tear rejoins. Never
reorder `imagePaths`.

## Not wired yet

- **FCM push.** Notifications are stored and readable; nothing pushes to the
  device. Needs `firebase_messaging` plus a device-token column.
- **RAG insight.** No server endpoint (it needs an LLM key and a decision
  about the "no API in production" rule). `getInsight` returns a true
  statement derived from the user's real category totals rather than a
  fabricated one.
- **Health score.** Computed client-side from `/analytics/summary` and the
  user's budget. `progress.md` flags it as beyond the written spec.
- **`createSplit` / `assignItem`** throw. The backend creates a split and its
  assignments in one call, so use `shareItems`. The two-step interface methods
  are a MockRepository shape with no server equivalent.

## Bill splitting, as it actually works (3 Sep 2026)

| | |
|---|---|
| Share an item | `POST /splits`. `receiptId` is optional — a manual expense has no receipt. |
| Part of an item | Send `shareAmount`. **Omit it** to let the server divide evenly (`_even_share`) — do not compute that in Dart or the rounding rule forks. |
| Share with a non-user | Omit `assigneeEmail` entirely. The server stores it with a null assignee, already `discarded`. |
| Change an amount | `PATCH .../amount`. Returns the row to `pending` and re-notifies. **Never** re-POST — unique is per *split*, not per item, so that creates a second assignment and double-counts. |
| Write a share off | `PATCH .../discard`, owner only, from `rejectedOnce` or `rejectedTwice`. |
| Read one assignment | `GET /assignments/{id}` — **not** `/splits/shared-with-me`, which only lists rows where the caller is the assignee and is therefore empty for the assigner. |
| Existing split for a receipt | `GET /receipts/{id}/split`. `BillSplitScreen` calls this on open; without it the screen shows "Not assigned" for an already-split receipt. |

**Over-assignment is a 422, not a bug.** Shares may not exceed the item price:
`user_expense_lines` computes the payer's line as `price - sum(shares)` with no
clamp, so more would give the payer a negative line.

**An accepted share is frozen.** No amount edit, no discard, no withdrawal —
the money is already in the other person's history.

## Verified so far

`flutter analyze` clean, 13 tests pass.

**Verified on the Pixel 10 Pro against the live backend and engine:** Google
sign-in with a real Firebase ID token (`AUTH_DEV_BYPASS=0`), scanning a Thai
receipt end to end, history, analytics, and — as of 3 Sep 2026 — bill
splitting between two real accounts including partial amounts, rejection and
discarding.

**Still not exercised:** the full two-round exchange (reject → insist → reject
→ `rejectedTwice`), `reassign`, and a long receipt captured as two photos.

**The app's 13 tests drive no screens.** They cover mappers and config only.
Every UI bug this session — a controller disposed during a sheet's exit
animation, a `?? true` that locked every unshared row — passed `flutter
analyze` and the full suite. A widget test that opens the assign sheet, types
an amount and taps Done is the highest-value gap; `MockRepository` needs no
network, so it is cheap.
