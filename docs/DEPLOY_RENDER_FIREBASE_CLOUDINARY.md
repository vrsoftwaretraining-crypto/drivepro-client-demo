# DrivePro deployment using the Nari Shakthi hosting pattern

This deployment mirrors the architecture visible in the supplied `firebase.zip`:

- Flutter Web: Firebase Hosting
- API: Node.js service on Render
- Authentication: Firebase Authentication (Flutter obtains Firebase ID tokens; Render verifies them with Firebase Admin)
- Database: Cloud Firestore
- Images/files: Cloudinary by default; optional S3-compatible storage such as Cloudflare R2 through server-side configuration
- Secrets: Render Environment, never Flutter `--dart-define` and never Git

## Important provider boundary

The supplied Nari Shakthi project uses Firestore as its database and Cloudinary as its media store. It does **not** demonstrate switching its database to PostgreSQL. To reproduce its initial deployment pattern, deploy DrivePro with:

```env
DATABASE_PROVIDER=firestore
AUTH_PROVIDER=firebase
STORAGE_PROVIDER=cloudinary
```

DrivePro routes its business data through the Render API whenever the web build has `API_BASE_URL` configured. `REQUIRE_API=true` makes a missing API URL fail fast rather than silently using direct Firestore fallbacks. Firestore is the Nari-style default. The PostgreSQL JSONB adapter creates its schema automatically for a fresh database and preserves the same collection/record API contract; use a new empty database if you do not want legacy data. Still run the full staging smoke-test list before production cutover because this environment could not run the complete dependency install or live provider tests. Keep `AUTH_PROVIDER=firebase` to match Nari Shakthi; JWT token verification exists, but JWT login/refresh/issuance is not a finished client flow. Cloudinary and S3/R2 adapters support new uploads; existing asset URLs are not automatically copied when changing storage providers.

## A. Prepare the Firebase project

1. Open Firebase Console and select project `drivingschool-3fc49`.
2. Authentication -> Sign-in method -> enable Email/Password.
3. Firestore Database -> create database in Production mode.
4. Storage -> initialize Firebase Storage only if you intend to use `STORAGE_PROVIDER=firebase_storage`. For the Nari-style configuration, use Cloudinary.
5. Project settings -> Service accounts -> Generate new private key. Save it outside the source tree, e.g. `C:\secure\drivepro-firebase-admin.json`.
6. Project settings -> General -> confirm the Web and Android app entries match `lib/firebase_options.dart`.
7. Upgrade to Blaze if you use Firebase Storage or any Firebase feature that requires billing. Render + Firestore Admin access still needs correct Firebase project/billing/quota configuration.

## B. Prepare Cloudinary

1. Sign in to Cloudinary.
2. Open Dashboard -> Product Environment -> API Keys.
3. Copy Cloud name, API Key, API Secret.
4. Add these three values to Render Environment later.
5. Keep certificates/documents as authenticated/private assets. Do not change them to public delivery.

## C. Deploy the API to Render

The repository root now contains `render.yaml` with `rootDir: functions`, Node 20, `/ping` health check and the Nari-style provider selectors.

1. Push this project repository to GitHub (do not commit `.env`, service-account JSON, API secrets, `functions/node_modules`, or `functions/lib`).
2. In Render, choose New -> Blueprint and connect the repository.
3. Render reads `render.yaml` and creates `drivepro-api`.
4. In Render -> drivepro-api -> Environment, fill these required values:

| Key | Value |
| --- | --- |
| `FIREBASE_PROJECT_ID` | `drivingschool-3fc49` |
| `FIREBASE_STORAGE_BUCKET` | `drivingschool-3fc49.firebasestorage.app` |
| `FIREBASE_SERVICE_ACCOUNT_BASE64` | Base64 of the service-account JSON (PowerShell command below) |
| `DATABASE_PROVIDER` | `firestore` (or `postgresql` with `DATABASE_URL`) |
| `AUTH_PROVIDER` | `firebase` |
| `STORAGE_PROVIDER` | `cloudinary` |
| `CLOUDINARY_CLOUD_NAME` | Cloudinary cloud name |
| `CLOUDINARY_API_KEY` | Cloudinary API key |
| `CLOUDINARY_API_SECRET` | Cloudinary API secret (only when `STORAGE_PROVIDER=cloudinary`) |
| `CORS_ORIGINS` | `https://drivingschool-3fc49.web.app,https://drivingschool-3fc49.firebaseapp.com` |
| `PUBLIC_SCHOOL_ID` | Firestore school document ID used by the app |

Create Base64 on your Windows computer (never paste the JSON into source code):

```powershell
$bytes = [System.IO.File]::ReadAllBytes("C:\secure\drivepro-firebase-admin.json")
[Convert]::ToBase64String($bytes) | Set-Clipboard
```

Paste the clipboard into Render's `FIREBASE_SERVICE_ACCOUNT_BASE64` value. Do not add quotes or line breaks.

5. Optional notifications: configure `EMAIL_PROVIDER=brevo`, `EMAIL_API_KEY`, `EMAIL_FROM_EMAIL`, `EMAIL_FROM_NAME`; configure `SMS_PROVIDER=twilio`, `TWILIO_ACCOUNT_SID`, `TWILIO_AUTH_TOKEN`, `TWILIO_FROM_NUMBER`. Use verified email sender and a Twilio-enabled sender number. Do not put credentials in Flutter.
6. Save changes and wait for Render deployment to finish.
7. Copy the service URL, e.g. `https://drivepro-api.onrender.com`. Do not add `/api` unless you explicitly configured a sub-path.

## D. Verify Render before building Flutter

Open:

```text
https://YOUR-RENDER-SERVICE.onrender.com/ping
https://YOUR-RENDER-SERVICE.onrender.com/health
```

Expected:
- `/ping`: HTTP 200 JSON with `status: "ok"`; this confirms the Node service is awake.
- `/health`: HTTP 200 JSON with `ok: true` and `provider: "firestore"`; this also checks Firestore connectivity.

If `/ping` fails, check Render Deploy Logs. If `/ping` passes but `/health` returns 503, check `FIREBASE_PROJECT_ID`, service-account Base64, Firestore enabled, and Render logs. Never expose service-account JSON in screenshots or chat.

## E. Deploy Firestore rules and Firebase Hosting

Install tools on Windows:

```powershell
npm install -g firebase-tools
firebase login
flutter doctor -v
```

From the project root:

```powershell
cd C:\DrivePro
firebase use drivingschool-3fc49
firebase deploy --only firestore:rules,firestore:indexes,storage
```

If the Firebase CLI reports that Storage is not configured, initialize Firebase Storage first or deploy only `firestore:rules,firestore:indexes`.

Build the Flutter web app using the actual Render URL:

```powershell
flutter pub get
flutter analyze
flutter build web --release --dart-define=API_BASE_URL=https://YOUR-RENDER-SERVICE.onrender.com --dart-define=REQUIRE_API=true
firebase deploy --only hosting
```

Firebase Hosting site remains `https://drivingschool-3fc49.web.app`. For a custom domain, add it in Firebase Hosting and add the exact HTTPS origin to Render `CORS_ORIGINS`, then redeploy the API.

## F. Android APK

```powershell
cd C:\DrivePro
flutter build apk --release --dart-define=API_BASE_URL=https://YOUR-RENDER-SERVICE.onrender.com --dart-define=REQUIRE_API=true
```

APK output:

```text
build\app\outputs\flutter-apk\app-release.apk
```

For Play Store release, configure an Android upload/release signing key separately. Do not commit the keystore or passwords.

## G. First admin and school bootstrap

1. Use the project's trusted admin provisioning process from `functions/scripts` and `npm run set:claims` as documented in `docs/PROVIDER_INDEPENDENT_ARCHITECTURE.md`. Do not create an admin by editing a client-side role field.
2. Ensure the Firebase Auth user's custom claims include `role=admin` and the correct `schoolId`.
3. Ensure the admin/user record and school public-info record use the same school ID.
4. Sign out and sign in again so the ID token contains the latest claims.
5. Complete school settings, locations, instructors, vehicles and course catalogue from the admin UI.

## H. Production smoke tests

Do these in a staging project first, then repeat in production with test accounts:

- Admin sign-in and `/v1/me`.
- Student and instructor create/edit/archive.
- Vehicle create/edit and public catalogue.
- Location admin cannot read/write another location's records.
- Schedule slot creation, overlap prevention, booking request, confirm, cancel and completion.
- Attendance create/edit under instructor assignment rules.
- Partial payment and overpayment/duplicate payment rejection.
- Certificate issue, private Cloudinary upload and authorized download.
- Profile image and success-story image upload/read/delete.
- Registration, payment and course-completion email/SMS delivery.
- Backup create/list/restore, with counts checked after restore.
- Firebase Rules and Storage Rules reject unauthorized direct access.
- Render logs show no repeated 4xx/5xx errors; set billing alerts for Firebase and Cloudinary.

## I. Backup and provider switching

The Backup & Restore feature is retained. The current DrivePro API backup is a database-record backup in the selected database provider; it does not include binary Cloudinary assets/photos/certificates and it is not an independent off-site disaster-recovery backup. Keep a separate Cloudinary asset retention/export policy and an independent Firestore export.

For a fresh deployment, switch the database provider by changing Render Environment values (no old data migration is needed when using a new empty PostgreSQL database):

```env
DATABASE_PROVIDER=postgresql
DATABASE_URL=<Render PostgreSQL internal connection string>
PGSSLMODE=require
PG_SSL_REJECT_UNAUTHORIZED=true
```

The API creates the generic `drivepro_records` schema on startup. Keep `AUTH_PROVIDER=firebase`; Firebase Auth remains the identity provider. Re-run the staging smoke tests before changing production.

DrivePro also includes an S3-compatible SigV4 storage adapter. To use Cloudflare R2 for a fresh deployment, create two buckets: a private bucket for certificates/documents and a public-media bucket for profile/story/logo/banner images. Configure the Render environment:

```env
STORAGE_PROVIDER=s3
S3_ENDPOINT=https://<ACCOUNT_ID>.r2.cloudflarestorage.com
S3_BUCKET=drivepro-private
S3_PUBLIC_BUCKET=drivepro-public-media
S3_PUBLIC_ENDPOINT=https://<ACCOUNT_ID>.r2.cloudflarestorage.com
S3_REGION=auto
S3_ACCESS_KEY_ID=<R2_ACCESS_KEY_ID>
S3_SECRET_ACCESS_KEY=<R2_SECRET_ACCESS_KEY>
S3_PUBLIC_BASE_URL=https://<your-public-media-custom-domain>
```

Configure CORS on both R2 buckets to allow your Firebase Hosting origin, `PUT`, and the `Content-Type` request header. Keep the private bucket private. Only the public-media bucket should be exposed through the public custom domain. Do not put certificate/document objects in that bucket. If you use a single private bucket and omit `S3_PUBLIC_BASE_URL`, image read URLs are signed for up to seven days; a public media bucket/domain is recommended for long-lived public images.

For the first deployment matching Nari Shakthi, use Firestore + Firebase Auth + Cloudinary. The PostgreSQL adapter exists, but a PostgreSQL switch is **not yet certified as a configuration-only production cutover**: remaining direct Firebase paths and unverified end-to-end provider parity are recorded in `docs/PROVIDER_API_MIGRATION_PROGRESS.md`. Do not switch the production database until all listed modules and workflows pass staging tests. Changing storage provider does not migrate existing objects; this is acceptable for a fresh deployment, but existing files require an explicit migration.

## J. Local API development

Create `functions/.env` from `functions/.env.example`, use a local service-account file path, and keep `.env` untracked:

```powershell
cd C:\DrivePro\functions
Copy-Item .env.example .env
$env:GOOGLE_APPLICATION_CREDENTIALS="C:\secure\drivepro-firebase-admin.json"
npm ci
npm run typecheck
npm run build
npm start
```

Then test `http://localhost:10000/ping` and `http://localhost:10000/health`.

## What this deployment configuration changes

- Render runs the API from `functions/`, builds TypeScript during deployment and checks `/ping`.
- Render can read Firebase service-account JSON through Base64, like the Nari Shakthi backend.
- API health checks have both a no-database `/ping` and a database-aware `/health`.
- Firebase project, Cloudinary credentials, CORS, email and SMS are environment-driven.
- Flutter receives only the public API URL through `--dart-define`; secrets remain server-side.
