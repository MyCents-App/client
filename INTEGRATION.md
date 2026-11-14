# Running the app against the real backend

By default the app runs entirely on `MockRepository` — no network, no
backend, no GPU. It switches to the real services only when both URLs are
defined at build time, so a teammate can always demo the UI as-is.

## The three pieces

```
  Flutter app ──> backend (FastAPI + Supabase Postgres) ─┬─> engine (GPU host, over ngrok)
                                                          └─> backup: DeepSeek via OpenRouter,
                                                              only when the GPU engine is down
```

The app talks **only to the backend**. Since 22 Sep 2026 photos go through
it to the engine, so the engine key never ships in the APK (see "On the
engine key"). The cost — the photo crossing the network twice — is a few MB
against a 3-6 s extraction. When the GPU box is off, the backend serves the
same request from a hosted vision model in the same contract; see "Backup
engine" below.

## Run it

```bash
adb reverse tcp:8080 tcp:8080          # see below — prefer this to a LAN IP

flutter run --dart-define=API_BASE_URL=http://127.0.0.1:8080
```

That is the only define. The engine's URL and key live in `server/.env`
(`ENGINE_URL`, `ENGINE_API_KEY`); the app reaches the engine through the
backend. See "On the engine key" below for why.

**Use `adb reverse` and `127.0.0.1`, not the machine's LAN IP.** Two failures
cost an afternoon between them:

- A LAN IP fails outright on campus WiFi, which isolates clients from each
  other — the phone gets `No route to host` and the backend never sees the
  request. `adb reverse tcp:8080 tcp:8080` carries it over the USB cable
  instead and does not care what network either device is on. Re-run it after
  unplugging or restarting the adb server.
- `localhost` fails when the phone has **no** network at all: Android resolves
  even loopback names through the network stack, so it returns
  `Failed host lookup: 'localhost'` while the USB tunnel underneath is
  perfectly healthy. A literal `127.0.0.1` needs no DNS and always works.

`adb reverse` carries everything: the phone only talks to the backend, and
the backend reaches the engine tunnel over the Mac's own internet.

`API_BASE_URL` must be an address the **phone** can reach — with
`adb reverse`, that is `127.0.0.1` on the reversed port. Start the backend
with `--host 0.0.0.0 --reload`:

```bash
cd server && uv run uvicorn app.main:app --host 0.0.0.0 --port 8080 --reload
```

If 8080 is taken, any port works as long as the uvicorn port, the
`adb reverse` pair and `API_BASE_URL` all agree (23 Oct ran on 8081).

Omit the define and you get mocks. With it, everything is real; if
`ENGINE_URL` is empty on the backend, scanning alone reports itself
unavailable (`/api/v1/engine/ready` → `ok: false`) and the rest works.

### The release APK (14 Nov 2026)

The deployed backend is https://mycents-api.onrender.com
(`server/docs/deploy_render.md`). The APK people install is built against it:

```bash
flutter build apk --release --dart-define=API_BASE_URL=https://mycents-api.onrender.com
```

- **Without the define it builds the mock app**, silently. Check before
  sharing a build.
- **Build on the Mac whose debug key Firebase knows.** Release is signed
  with the debug key (`android/app/build.gradle.kts`), and the only SHA-1 in
  `google-services.json` is that Mac's (`4b0bd7af…`). From another machine
  Google sign-in fails until its SHA-1 is added in the Firebase console and
  `google-services.json` is downloaded again.
- **Phones only:** the release variant leaves `lib/x86_64` out at
  packaging (`androidComponents` block in `build.gradle.kts`). x86_64 is the
  emulator and some Chromebooks, and was 37 MB of a 105 MB APK — plugins
  package it whatever `--target-platform` says, ML Kit's translator 16.6 MB
  of it, and an `ndk.abiFilters` is overridden by the Flutter plugin. Debug
  builds keep every ABI, so the emulator still runs them. Result: 67 MB.
- The IDEN client id is built in; see "Continue with IDEN".
- Icon and name: the launcher icon and the login logo come from the team
  sticker (`assets/branding/mycents_logo.png`, mipmaps generated from it, an
  adaptive icon in `mipmap-anydpi-v26/` on white); the label is "MyCents".

### On the engine key

Anything compiled into a mobile binary is extractable, and the engine key
used to be. Since 22 Sep 2026 the app never holds it: `EngineClient` calls
`/api/v1/engine/*` on the backend with the same Firebase bearer token as
every other request, and the backend adds the key when it forwards to the
GPU box. Responses come back verbatim (the backend forwards, it does not
interpret), plus two of its own: **503** when `ENGINE_URL` is unset, **502**
when the tunnel does not answer — both surface as `EngineUnreachableException`
so the capture screen's offline messaging is unchanged. Extracts are rate
limited to 10/min per account.

## What each screen calls

| Flow | Calls |
|---|---|
| Sign in | `GET /api/v1/me` — upserts the user; the first authenticated call after Google sign-in *is* registration |
| Scan | `POST /api/v1/engine/extract` (backend → engine) → user confirms → `POST /api/v1/receipts/categorize` |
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

## Backup engine (23 Oct 2026)

With the GPU box off, `/api/v1/engine/*` is served by DeepSeek V4.1 Flash
through OpenRouter (`server/app/services/vision_backup.py`) — **same response
shape, same status codes**, so nothing here changed. `/engine/ready` answers
`ok: true` with `backup: true`, so the capture screen offers scanning. Two
differences worth knowing:

- Items arrive with a **subcategory** as well as a category, validated
  against the app's lists. `DraftItem.subcategory` already carried it.
- ~~A **HEIC** photo is refused (415).~~ Since 23 Oct the server converts
  HEIC/AVIF to JPEG (pillow-heif) before a hosted model sees it.

`engine.provider == "openrouter"` in the extract response says which engine
read the receipt. Full account, costs and limits in the root HANDOVER §3k.

## Category suggestions on the review screen (23 Oct 2026)

Each item from `/receipts/categorize` carries `categoryAlternatives`: up to
two `{category, subcategory}` the backend ranks next after the item's own
category. `Mappers.suggestions()` turns them into `ExpenseItem.suggestions`
— the item's own category **first**, then the alternatives — and only when
there is at least one real alternative. The review screen renders them as
chips (`_suggestionChips`): the current category filled, the rest dimmed.

- Often empty, by design: the backend offers a runner-up only at ≥ 25% of
  its classifier score **and** only among Food & Dining, Groceries,
  Shopping and Health & Wellness. Restaurant receipts rarely get any.
- **Why the first entry is kept, not read off `category`:** tapping it sets
  `isCorrected = false`. Going back to the pipeline's answer is not a
  correction, and must not be PATCHed — a PATCH feeds the shared catalog.
  Tapping any other chip sets `isCorrected = true`.
- No percentages: the backend sends none. Its scores are a margin, not a
  probability.
- Items awaiting review get no suggestions — the full picker only.
- An unknown category label is skipped; an off-list subcategory becomes
  "Other". `test/review_suggestions_test.dart` drives the real screen.

## Guidance on screen

Three places tell the user what the app needs from them, and each says it where
it applies rather than all at once:

- **Home** — a dismissible "How MyCents works" card, four steps, **one line
  each**. Dismissal is remembered in `shared_preferences`. A walkthrough people
  finish is one they can read at a glance.
- **Capture** — a "For a good scan" card that swaps to page-specific advice
  when adding a page. Every line comes from a real failure: a capture that
  ended between a product's name and its price line made the model invent a
  price, and one that stopped short of the bottom made it invent the total.
- **Extraction review** — "Please check every line before continuing", naming
  what to check (names, prices, the date, shop and total). Stated plainly
  because extraction is exactly right about two thirds of the time, so
  reviewing is load-bearing rather than politeness.

## Duplicate flags on the review screen

A multi-photo capture can return the same purchase twice. The backend deletes
only what it can prove and **flags what it cannot** — where the names match but
the prices disagree, which happens when a photo cuts between a name and its
price line. `ExpenseItem.isDuplicateSuspect` carries that flag, and the review
screen leads with an amber card naming those lines plus a `possible duplicate`
badge on the rows. Both copies are flagged, never just one: marking one leaves
the user comparing a flagged line against an unflagged one.

## When the engine is offline

The engine runs on a GPU workstation behind a tunnel that is regularly off,
and only scanning depends on it. Two things make that legible rather than
mysterious:

- **The readiness check sends the same headers as everything else.** It used to
  be a bare `GET /ready` with none, so it never carried
  `ngrok-skip-browser-warning` — and an HTML interstitial where JSON was
  expected made a healthy engine report itself offline. Its timeout also went
  8s -> 20s: a slow tunnelled answer from a phone is not the same as no answer.
- **Both failure paths log.** `ready()` swallowed everything in `catch (_)` and
  the extraction error state set a message without logging it, so neither a
  false "offline" nor a genuinely failed scan left any trace at all. Debugging
  blind cost an hour.
- **`EngineUnreachableException`** — raised on a socket error, a timeout, and
  on a non-JSON reply. That last one matters: ngrok answers with an HTML page
  (`ERR_NGROK_3200`) when no agent is connected, so HTML where JSON was
  expected means offline, not malformed. Its message says the scanner is
  offline and everything else still works, rather than the old "check your
  connection", which sent a user hunting through their own WiFi while the
  tunnel was simply down.
- **The capture screen asks `/ready` when it opens** and shows a banner with
  an "Add by hand" button if the engine cannot serve. It does not block the
  camera; it just means you find out before framing two pages of a long
  receipt rather than after.

`ProcessingScreen` also handles failure now. It previously had no `catch` at
all, so any error left the spinner turning forever with the ✕ as the only
escape; it shows the message with **Try again** / **Back**, and retrying does
not re-take the photos.

## A provider that reads user data must watch `dataRevisionProvider`

This has now caused two bugs, so it is worth stating as a rule rather than a
note. Every mutation screen bumps `dataRevisionProvider`; a provider that does
not watch it keeps serving whatever it computed first.

- **Sign-out showed one account's history to another** (HANDOVER §3b) — the
  long-lived expense/receipt/notification providers were not invalidated.
- **The Analytics insight card froze.** `insightProvider` was the only
  analytics provider without `ref.watch(dataRevisionProvider)`, so after
  expenses were added to the previous month it went on reporting
  "1388% more than last month" — a figure that had been correct when it was
  computed and described data that no longer existed. Its twelve neighbours
  all watch the revision; this one did not.

**`autoDispose` is not a substitute.** It disposes only when nothing is
watching, and a screen watches its providers for exactly as long as the user is
looking at them — which is when staleness is visible.

**Verifying a caching fix needs a hot RESTART, not a reload.** Hot reload
preserves state, including every Riverpod cache, so a stale value survives the
fix that was meant to clear it. That cost a round of "it's still wrong".

## Not wired yet

- ~~**FCM push.**~~ Built 23 Oct 2026 — see "Push notifications" below.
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
| Part of an item | Send `shareAmount`. Omitting it divides evenly **among the people the share is sent to — never the payer**. So when the payer keeps a part, send the amount: `evenShare()` in `models/bill_split.dart` reproduces the server's half-up rounding. Manual entry always sends one; the review screen sends one when "Me" is ticked (both fixed 23 Oct — one friend used to be asked for the whole bill). |
| Share with a non-user | Omit `assigneeEmail` entirely. The server stores it with a null assignee, already `discarded`. |
| Change an amount | `PATCH .../amount`. Returns the row to `pending` and re-notifies. **Never** re-POST — unique is per *split*, not per item, so that creates a second assignment and double-counts. |
| Write a share off | `PATCH .../discard`, owner only, from `rejectedOnce` or `rejectedTwice`. |
| Reassign | `PATCH .../reassign` with `assigneeEmail` (an EMAIL — sending the member id made every reassign fail until 23 Oct) and optional `shareAmount`, applied in the same step so the new person is notified once. The sheet lists every friend, not just the split's members. |
| Several items to one person | ONE notification naming them all; the detail screen lists every item in that split that is yours, each with Accept/Reject, plus "Accept all". |
| Read one assignment | `GET /assignments/{id}` — **not** `/splits/shared-with-me`, which only lists rows where the caller is the assignee and is therefore empty for the assigner. |
| Existing split for a receipt | `GET /receipts/{id}/split`. `BillSplitScreen` calls this on open; without it the screen shows "Not assigned" for an already-split receipt. |

**Over-assignment is a 422, not a bug.** Shares may not exceed the item price:
`user_expense_lines` computes the payer's line as `price - sum(shares)` with no
clamp, so more would give the payer a negative line.

**An accepted share is frozen — except its category.** No amount edit, no
discard, no withdrawal: the money is already in the other person's history.
But the assignee may set their **own** category on it (migration `0009`), so
opening a share in the editor shows a banner, leaves name/amount/date
read-only, hides Delete, and saves through `updateShareCategory` — a separate
call because the ordinary update sends name/price/date, which the server
refuses on a share with a 422.

`ExpenseItem.isShare` is what distinguishes one. The backend has always sent
`isShare`; the app simply had no such field, so it offered the full editor for
a share and then swallowed the resulting 404.

## Theming

The app has a **dark theme** with a toggle in the Home app bar (next to the
bell) and a three-way Follow system / Light / Dark choice under
Profile → Appearance. The choice persists in `shared_preferences` and is
deliberately device-local: `PATCH /me` carries displayName, avatarUrl and
monthlyBudget only, and it survives sign-out unlike anything in
`resetSessionCaches`.

Colours come from `AppPalette`, a `ThemeExtension` read as `context.palette`.
A theme extension rather than a provider so bottom sheets and dialogs, which
open on their own routes, inherit it without being told. **Do not reach for
`AppColors` in a widget** — those are the light tokens, and a screen using
them directly will be unreadable in dark mode. Category accents have lifted
dark variants via `category.colorIn(context)`.

`prefer_const_constructors` is enabled: the palette migration stripped ~97
`const` tokens and nothing flagged it.

## Translation (16 Sep 2026)

Names come from the engine in the language the receipt printed — Thai,
almost always — and the app can now show English beside or instead of them.
Translation is a **display layer**: `name` is what the engine read and what
the backend categorized, and it is never replaced. English rides along in
`nameEn` / `shopNameEn` (`DraftItem`, `ExtractionDraft`, `ExpenseItem`,
`Receipt`), all nullable.

Where the English comes from, in order:

1. **The backend**, when the item is a known product (`products.name_alt`,
   backfilled for the whole catalog). It arrives on `/receipts/categorize`
   and every list endpoint and wins over anything the phone produced.
2. **The phone**, via `google_mlkit_translation` — Google Translate's offline
   models, free, no key. `TranslationService` (`lib/data/translation_service.dart`)
   memoizes per string and returns null for anything with no Thai script, a
   missing pack, or an error. The capture screen kicks off the ~30 MB Thai +
   English pack download (Wi-Fi only, once). The extraction review screen
   fills `nameEn` for the draft and lets the user edit it; that is what gets
   POSTed, and the learning loop caches it in the catalog for everyone.
3. **Nothing** — the UI shows the Thai.

Rendering goes through one widget, `ItemNameText`. The two review screens
pass `asPrinted: true` — Thai on top, English underneath, always, because the
user is checking against the paper in their hand. History, receipt detail
and analytics follow **Profile → Account settings → Item names** ("As
printed" / "English"), a `shared_preferences` choice like the theme; the
default is English unless the phone's locale is Thai. History search matches
both languages.

**Where an English name comes from**, best first: the backend's product
catalog (a retailer wrote it, or a user corrected it) → Azure on the server
→ ML Kit on the phone → nothing, and the Thai is shown. The app sends
`nameEnEdited: true` when the user actually types in the English field, and
only then does the backend promote that name into the shared catalog —
a machine translation nobody looked at must not become the name every other
account sees (migration 0014).

ML Kit is Android/iOS only, so `translationServiceProvider` swaps in a no-op
translator on web; the mock build compiles everywhere. iOS deployment target
went 13.0 → 15.5 for the plugin. Tests use a fake `Translator`; the widget
tree never touches ML Kit directly.

## Analytics

- The **trend chart** labels both axes — "Spending (THB)" against round tick
  values with gridlines, and dates along the bottom, spaced so a year does not
  print 365 of them. The tooltip carries the date as well as the amount, and
  is constrained with `fitInsideVertically/Horizontally` so the highest point
  is not clipped by the chart's own edge.
- The **donuts** put each slice's amount on the slice when it fits, and on an
  outside label with a leader line when it does not. Underneath, a legend row
  per entry carries the exact amount and share — the on-chart labels are
  abbreviated and geometry-dependent, so that is where the real number lives.
- The **insight card** is rule-based, not RAG and not an LLM (the advisor's
  "no API in production" rule is the same constraint that drove the
  self-hosted engine). It states budget pace, this period against the same
  stage of the last, and which category moved most in money. Logic lives in
  `data/insight_builder.dart` as a pure function with 16 tests.

  It shows **nothing at all for a Week**: a single rent or utility payment
  lands inside one week and none of the next, so both the pace and the
  week-on-week comparison would report a spike that says nothing about how
  someone actually spends.
- **Budget per period** — `DateRange.budgetFor(monthly)`, the one rule both
  the health score and the insight card use: a calendar month is the monthly
  figure, a calendar year is ×12, a week has **no budget** (its row is left
  out of the health score, which is then the trend alone). Until 23 Oct the
  health score compared every period against one month's budget.
- **Home and History** are lazy lists (`widgets/grouped_expense_list.dart`):
  they used to build every row up front and stuttered on scroll. Demo in
  `--profile`; debug builds are janky regardless.

## Push notifications (23 Oct 2026)

`data/push_service.dart`. On every sign-in the app asks for notification
permission (Android 13+), registers its FCM token (`PUT /me/device-token`)
and re-registers on token refresh; sign-out unregisters BEFORE the Firebase
sign-out, because the call is authenticated. The server sends a visible
notification on channel `mycents_default` (created in `MainActivity.kt`), so
the tray shows it with the app closed. In the foreground Android draws
nothing: `app.dart` shows a SnackBar with "View" and bumps
`dataRevisionProvider` so the bell updates. A tap opens the assignment, or
`/notifications`; a tap that cold-starts the app waits for the session to
be restored, then opens on top of home.

Pixel quirks seen while testing: Do Not Disturb suppresses the heads-up, and
Android's notification organizer may file a generic-looking push under
"Recommendations" at low importance.

**"Don't allow" at the prompt (fixed 14 Nov 2026).** Found with two phones:
a tester refused the permission, then allowed it in system Settings.
Android tells the app nothing about that, and registration only ran at
sign-in, so the account had no device and every push to it was skipped —
and the bell, which reloads on a foreground push, went stale with it. Now:

- `app.dart` observes the lifecycle. On every return to the foreground it
  calls `PushService.refresh` — no prompt; registers only when the
  permission allows it and the token is not the one already sent — and
  invalidates `notificationsProvider` (only that: returning from the camera
  lands here too, mid-capture).
- The notifications screen pulls to refresh, and shows a banner while the
  phone blocks notifications (`notificationsAllowedProvider`), saying where
  to turn them on.
- The server logs each push as `push sent` or `push skipped` (no device), so
  `render logs` answers "did it go out?".

## Your own Gemini key (23 Oct 2026)

Account settings → "Your own Gemini key". Stored only on the phone
(`data/gemini_key_store.dart`, flutter_secure_storage), checked through
`/engine/ready` before it is kept (no quota spent), and cleared on sign-out.
`EngineClient` sends it on every engine call as `X-Gemini-Key`, plus
`X-Gemini-Primary: 1` when "Use Gemini as my main scanner" is on. Order:
primary → Gemini, GPU engine, DeepSeek; otherwise GPU engine, Gemini,
DeepSeek. Over its quota Gemini answers 503 and the next one serves, so a key
only ever adds capacity. The screen warns that Google may train on and
human-review free-tier input. Full account in the root HANDOVER §3l.

## Continue with IDEN (8 Nov 2026, optional)

A second sign-in button beside Google, for accounts on an IDEN identity
provider (https://iden.live).

**The client id is built in** (14 Nov 2026): `mycents-ab87c7846d63f849`, the
default of `IDEN_CLIENT_ID` in `lib/config/app_config.dart`. It is public —
PKCE, no client secret — and a build that forgot the define used to lose the
button silently. It must equal the server's `IDEN_CLIENT_ID` (`server/.env`,
`render.yaml` and the Render dashboard), or the backend refuses the tokens.
Override it, or blank it to hide the button:

```bash
flutter run --dart-define=API_BASE_URL=http://127.0.0.1:8080 \
            --dart-define=IDEN_CLIENT_ID=<another client id, or empty>
# optional: --dart-define=IDEN_ISSUER=https://iden.live   (the default)
```

- The IDEN app is a **public** client with redirect URI
  `com.mycents:/oauthredirect` (registered in IDEN, wired in
  `android/app/build.gradle.kts` and `ios/Runner/Info.plist`).
- Sign-in is OpenID Connect + PKCE in the system browser (`flutter_appauth`).
  Tokens live in `flutter_secure_storage`; `lib/data/iden_auth.dart` refreshes
  the 10-minute access token with the rotating refresh token.
- `ApiClient` sends the IDEN **access token** when an IDEN session exists,
  otherwise the Firebase ID token as always. The backend tells them apart by
  `iss` and verifies IDEN tokens offline (`server/app/core/iden.py`).
- IDEN users are separate accounts: `users.id = "iden_<sub>"`. An address that
  already belongs to a Google account answers 409 on `/me`, shown on the
  login screen. Unverified IDEN emails are not stored (placeholder instead).
- `android:taskAffinity=""` was removed from MainActivity: with it, AppAuth's
  redirect does not return to the app (flutter_appauth README).

## Verified so far

`flutter analyze` clean, **59 tests pass** (23 Oct 2026) — including the
expense editor driven end to end through a real router with
`MockRepository`, and the review screen's suggestion chips. Those close the
gap this file used to flag: every editor bug had been a field the user changes
on screen that never reaches the repository, which nothing below the widget
layer can catch.

**Verified 14 Nov 2026 with two phones on the release APK against the
deployed backend:** sign-in, splits between the two accounts, and push to
both — including the phone that had first refused the permission. 73 tests
pass.

**Verified on the Pixel 10 Pro against the live backend and engine:** Google
sign-in with a real Firebase ID token (`AUTH_DEV_BYPASS=0`), scanning a Thai
receipt end to end, history, analytics, and — as of 3 Sep 2026 — bill
splitting between two real accounts including partial amounts, rejection and
discarding.

**Still not exercised:** the full two-round exchange (reject → insist → reject
→ `rejectedTwice`), `reassign`, and a long receipt captured as two photos.

**The bill-split sheet is still not driven by any test.** Its bugs on 3 Sep
— a controller disposed during a sheet's exit animation, a `?? true` that
locked every unshared row — passed `flutter analyze` and the full suite. A
widget test that opens the assign sheet, types an amount and taps Done is
the highest-value remaining gap; `MockRepository` needs no network, so it is
cheap.
