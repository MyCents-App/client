# MyCents

MyCents turns a receipt photo into a list of expenses you can check before saving. This guide runs the Flutter app on an Android emulator, connects it to a local FastAPI server, and verifies a purchase against the monthly total.

## 1. Understand the setup

```text
Android emulator                         Windows workstation
Flutter ── ADB reverse, port 8080 ──► FastAPI ──► extraction API, port 8000
   │                                    │                │
   └── Google sign-in / Firebase Auth   │         Surya OCR, port 8001
                                        │         Qwen3.5-2B on CUDA
                                        └──► Supabase Postgres
```

Flutter signs in with Google. FastAPI verifies the Firebase token, forwards the photo to the local engine and stores reviewed expenses. Surya reads the text. The trained Qwen adapter extracts the items and suggests categories. The backend can use those suggestions when its reference data leaves a category unresolved.

**Before starting**, arrange access to the following.

- Windows PowerShell, Git, Python 3.12, uv, Flutter 3.44.9 stable, Android Studio with a working JDK, Android SDK, Platform Tools and Emulator. The reference setup uses API 36 and an RTX 5070.
- An existing [MyCents engine](https://github.com/MyCents-App/engine) installation with its two environments, CUDA, the joint adapter, ngrok and a private engine key.
- A configured [MyCents backend](https://github.com/MyCents-App/server) environment file, a matching Firebase Admin service account and Android `google-services.json`. The existing Firebase project must support Google sign-in for `com.mycents.mycents` with this computer's debug signing SHA-1.
- An already provisioned demo environment, a dedicated Google account and an anonymized one-page receipt from the month you want to verify. Use an unsplit purchase with a legible date and total. Confirm the environment permits account, receipt and shared catalog writes.

Use existing Firebase and Supabase resources. No engine training, database migration or [dataset import](https://github.com/MyCents-App/db-data) is required. Keep credentials, account pickers and private logs off camera.

## 2. Clone the two repositories

Start in a clean parent folder. Open each subsequent PowerShell terminal in that same folder unless a step says otherwise.

```powershell
git clone https://github.com/MyCents-App/client.git client
git clone https://github.com/MyCents-App/server.git server
```

The client currently defaults to `shine` and the server to `main`. Use the same revisions throughout a run.

When the team has published the guides only on `docs/installation-guide`, substitute this pair of commands for the two above. First check that both branches exist on GitHub.

```powershell
git clone --branch docs/installation-guide https://github.com/MyCents-App/client.git client
git clone --branch docs/installation-guide https://github.com/MyCents-App/server.git server
```

## 3. Start the existing engine

In the engine terminal, use the installed engine folder. Substitute its path if necessary.

```powershell
Set-Location D:\Documents\MyCentEngine
.\train\run_demo.bat
```

The launcher opens Surya, the extraction API and a public ngrok tunnel. Use it only where tunneling is authorized and the engine key is configured. Keep those windows private. The local backend connects over loopback. Wait for model warm-up to finish.

If the API logs a warm-up failure involving `inductor::_alloc_from_pool`, close the three demo windows. Apply these process-local settings in the launcher terminal and start the same batch file again. This keeps CUDA and the trained weights in use while disabling compilation for the session.

```powershell
$env:TORCH_COMPILE_DISABLE = '1'
$env:UNSLOTH_COMPILE_DISABLE = '1'
.\train\run_demo.bat
```

## 4. Check the model and GPU

In a second terminal run the checks below. The first request can return HTTP 503 while the model loads. Retry after warm-up.

```powershell
$engine = Invoke-RestMethod http://127.0.0.1:8000/ready
$engine | Select-Object model_loaded, ocr_reachable, auth_enabled, ok
$engine.checkpoint -replace '^.*[\\/]checkpoints[\\/]', ''
Invoke-RestMethod http://127.0.0.1:8001/health | Select-Object ok, device
nvidia-smi --query-gpu=name,utilization.gpu,memory.used,memory.total --format=csv -l 1
```

All four engine fields must be `True`. Confirm the path ends in `qwen3.5-2b-joint/checkpoint-125`, OCR reports `ok=True` and `device=cuda`, and the RTX 5070 has allocated GPU memory. Keep the monitor running for step 10. Press Ctrl+C to stop monitoring.

## 5. Configure and start FastAPI

Open the backend terminal and enter the server folder.

```powershell
Set-Location .\server
git check-ignore .env secrets/firebase-service-account.json
```

Both paths should be listed. In private, copy the supplied backend environment file to `server/.env` and the matching service account to `server/secrets/firebase-service-account.json`. Preserve the existing database and Firebase settings. Apply these values in the **copy**. Replace the placeholder privately and keep a single entry per setting.

```dotenv
GOOGLE_APPLICATION_CREDENTIALS=./secrets/firebase-service-account.json
ENGINE_URL=http://127.0.0.1:8000
ENGINE_API_KEY=<same private value as the engine>
ENGINE_TIMEOUT_S=300
BACKUP_ENGINE=off
BACKUP_ENGINE_DELAY_S=0
CATEGORIZE_WITH_ENGINE=1
AUTH_DEV_BYPASS=0
```

Use the **Local configuration** and **Install and verify the configuration** sections of the matching `server/README.md`. The public [server guide](https://github.com/MyCents-App/server#local-configuration) follows the server default branch. If you cloned a documentation branch, use its local copy. Install the dependencies once in the backend terminal.

```powershell
uv sync --locked --python 3.12
uv pip check
```

Run the private configuration check in `server/README.md` now. Continue only after it passes and you have confirmed the backend targets the approved environment.

```powershell
uv run uvicorn app.main:app --host 127.0.0.1 --port 8080
```

In a separate verification terminal, check the service and database.

```powershell
$api = 'http://127.0.0.1:8080'
Invoke-RestMethod "$api/health"
$ready = Invoke-RestMethod "$api/health/ready"
$ready | Select-Object ok, auth_dev_bypass
$ready.database | Select-Object pg_trgm_resolves
```

Require `ok=True` on both endpoints, `auth_dev_bypass=False` and `pg_trgm_resolves=True`. Then verify that a request without a token is rejected.

```powershell
try {
    Invoke-RestMethod "$api/api/v1/me" -ErrorAction Stop | Out-Null
    throw 'Unexpected anonymous access'
} catch {
    if ([int]$_.Exception.Response.StatusCode -ne 401) { throw }
    'Anonymous request rejected (401)'
}
```

## 6. Install Flutter dependencies

In the app terminal, enter the client folder. The Android JSON belongs only in this checkout. Keep the Firebase Admin private key on the server.

```powershell
Set-Location .\client
git check-ignore android/app/google-services.json
```

After the path is listed, privately place the supplied Android file at `android/app/google-services.json`. Confirm the package and signing certificate match the existing project. On Windows you can inspect the debug certificate privately with `keytool -list -v -keystore "$env:USERPROFILE\.android\debug.keystore" -alias androiddebugkey`.

```powershell
flutter doctor -v
flutter pub get
```

Resolve Android toolchain errors first. Flutter 3.44.9 can re-resolve SDK-pinned test dependencies and change `pubspec.lock`. Keep generated changes out of documentation commits.

## 7. Build and launch on Android

In Android Studio's Device Manager, boot a Google Play emulator. If needed, create a Pixel 7 with an API 36 Google Play x86_64 image. Complete Google Play setup privately with the demonstration account. Check internet access and keep only one Android target connected.

In the same app terminal, verify that ADB reports `device`, Flutter lists Android and the reverse rule maps TCP 8080 to TCP 8080.

```powershell
adb devices
flutter devices
adb reverse tcp:8080 tcp:8080
adb reverse --list
flutter run --dart-define=API_BASE_URL=http://127.0.0.1:8080
```

Choose the Android emulator if prompted. Use the debug build for emulator support and local HTTP. The app has no Flutter `.env` file. This single define selects the real backend and keeps the existing IDEN defaults. Omitting the define selects mock data. A changed define requires a new run.

## 8. Sign in and establish a baseline

Choose **Continue with Google**. Complete account selection in private. Verify that Home loads and the local backend handles `GET /api/v1/me` successfully. Sign-in can create or update the user record.

Under **Profile → Account settings → Your own Gemini key**, verify that the dedicated installation has no key saved. A stored key can provide a separate route even when backend backup is off. For a current purchase, note **Home → This month** before scanning. For a past receipt, open **Analytics → Month** and use **Previous** to select the printed month and year. Record **Total**, or zero if the app says **No spending in this period.**

## 9. Upload a real receipt

Use a redacted JPEG under 25 MiB with no location metadata, account numbers, payment references, loyalty IDs, QR codes or barcodes. Keep its genuine item descriptions, date and prices. If it is not already in the emulator gallery, use a separate terminal with the approved image named `receipt-demo.jpg` in the current folder.

```powershell
adb push .\receipt-demo.jpg /sdcard/Pictures/mycents-demo.jpg
adb shell am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file:///sdcard/Pictures/mycents-demo.jpg
```

Tap **+ → Upload a receipt → Short receipt** and select the photo. If the picker closes, tap **Upload from gallery**. Inspect **Confirm Photo** before continuing.

## 10. Verify local extraction

Tap **Submit** once. Watch the GPU monitor while the app processes the photo. Correlate a successful `POST /api/v1/engine/extract` on FastAPI with `POST /v1/extract` on the local engine and GPU activity in that interval. Use private logs to check the requests. A spinner or allocated memory alone cannot establish where inference ran.

Wait for **Confirm Extracted Details**. The client allows 180 seconds even though the backend allows 300. Stop if the local service fails, the scanner is offline or the request cannot be traced.

## 11. Review and confirm

Compare the merchant, date, item names, quantities, prices and total against the printed receipt. Correct any real discrepancies. Choose **Looks good — Categorize** to save a draft. Check every item under **Review & Categorize**. Resolve any **Select Category** prompts, then tap **Confirm** once.

Confirming manually assigned categories can update the shared product catalog. Use only the approved demo environment. Avoid sharing or splitting the purchase.

## 12. Verify the saved expense

Open **History** and inspect the saved items. Return to the same month and view used in step 8. For a past purchase, use **Analytics → Month → Previous** until that month appears. For a current purchase, use **Home → This month**. An unsplit purchase should increase that period’s total by the sum of the saved items. Reopen MyCents and verify the same expense persists exactly once.

## 13. Complete the installation check

The run passes when real authentication, verified local inference, reviewed items, persistent history and the dashboard change all agree. Keep a private record of the tested revisions and check outcomes. Quit Flutter with `q`, stop FastAPI with Ctrl+C, remove the session's reverse rule with `adb reverse --remove tcp:8080` and close the demo engine and tunnel windows.

## Troubleshooting

| Symptom | Check |
|---|---|
| Git cannot access a repository | Authenticate with an authorized GitHub account outside the recording. Never embed a token in a clone URL. |
| Windows reports missing symlink support | Use a Flutter environment with symlink support. In a dedicated Android-only profile, `flutter config --no-enable-windows-desktop` followed by `flutter pub get` avoids generating Windows plugins. Restore the prior setting afterwards. |
| Google sign-in fails | Check Play Services, the debug SHA-1, the Android package and the approved Firebase project. Request the matching configuration from its owner. |
| The app shows sample data or cannot connect | Restart with the full define, check port 8080 and reapply ADB reverse after reconnecting. |
| Scanner offline or timeout | Check both readiness endpoints, warm-up, engine key agreement and GPU load. Keep backup disabled. |
| Confirmation returns HTTP 409 | Resolve every missing category before confirming. Check History before retrying an interrupted save. |
| History changed but the monthly figure did not | Check the genuine receipt date, item totals and current month. Preserve the original purchase date. |
