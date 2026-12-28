# DrivePro provider-independent backend foundation

## What this patch adds

- A single versioned REST contract (`/v1/...`) which can be hosted by either the Node service on Render or the Firebase HTTPS Function named `api`.
- Database adapters implementing the same `DatabaseProvider` contract: Firestore and PostgreSQL.
- PostgreSQL JSONB record storage that preserves the existing Firestore document IDs and payloads during migration.
- Firebase ID-token and HS256 JWT verification adapters.
- A storage upload-signature endpoint for Cloudinary and Firebase Storage.
- A Flutter HTTP client and public `API_BASE_URL` build configuration. No provider secrets are compiled into Flutter.
- A Firestore <-> PostgreSQL data migration script.

## Important current integration boundary

This is the provider-independent backend foundation, not yet a completed migration of every existing Flutter screen. The current DrivePro Flutter application still contains direct Firebase SDK access in legacy modules such as `school_service.dart`, `admin_service.dart`, `auth_providers.dart`, the public catalog/booking flow, attendance/schedule modules, locations, certificates and telephony settings. Those screens continue to use Firebase until each repository is moved to `DriveProApiClient`.

Therefore, do **not** switch `DATABASE_PROVIDER=postgresql` for a live app yet. First migrate and test every listed repository against `/v1`, then perform a staging data migration and compare record counts and relationships. This patch deliberately does not pretend that changing a URL alone can replace direct Firestore SDK calls.

## Backend deployment choices

### Render Node service

- Root directory: `functions`
- Build command: `npm install && npm run build`
- Start command: `npm start`
- Health endpoint: `/health`
- API base URL: `https://<render-service>.onrender.com`

### Firebase HTTPS Function

- Function name: `api`
- Region: `asia-south1`
- API base URL: `https://asia-south1-<firebase-project-id>.cloudfunctions.net/api`
- Deploy with `firebase deploy --only functions:api`

Both hosts expose the same `/v1` API contract. Select one host with the Flutter `API_BASE_URL` build define after the Flutter repositories have been migrated to the API client.

## Backend environment variables

Non-secret selectors/configuration:

```env
DATABASE_PROVIDER=firestore
AUTH_PROVIDER=firebase
STORAGE_PROVIDER=cloudinary
EMAIL_PROVIDER=brevo
SMS_PROVIDER=twilio
CORS_ORIGINS=https://drivingschool-3fc49.web.app
FIREBASE_PROJECT_ID=drivingschool-3fc49
FIREBASE_SERVICE_ACCOUNT_JSON={...service-account-json...}
FIREBASE_STORAGE_BUCKET=drivingschool-3fc49.appspot.com
CLOUDINARY_CLOUD_NAME=your-cloud
CLOUDINARY_API_KEY=your-api-key
```

Secrets (Render environment variables or Firebase Functions Secrets; never commit). For Render, provide the complete service-account JSON in `FIREBASE_SERVICE_ACCOUNT_JSON` if Firebase Auth/Firestore/Storage is selected. Keep it in Render secret environment variables only:

```env
DATABASE_URL=postgresql://...
JWT_SECRET=long-random-secret
CLOUDINARY_API_SECRET=...
```

For Firebase Functions, set secrets with `firebase functions:secrets:set DATABASE_URL`, `JWT_SECRET`, and `CLOUDINARY_API_SECRET`. The `api` function declares these secrets. For Firestore mode, `DATABASE_URL` is not required.

## PostgreSQL preparation and migration

1. Create a PostgreSQL database with SSL enabled.
2. Set `DATABASE_PROVIDER=postgresql` and `DATABASE_URL` on the backend host.
3. Deploy the API to a staging environment first. The adapter creates `drivepro_records` and its school/owner indexes automatically.
4. Configure Firebase Admin Application Default Credentials for the migration operator and set `FIREBASE_PROJECT_ID` plus `DATABASE_URL`.
5. Run from the `functions` directory:

```bash
npm install
npm run build
npm run migrate:db -- firestore-to-postgresql
```

6. Verify document counts by collection and compare representative students, instructors, vehicles, payments, bookings, attendance, certificates and audit records.
7. For a rollback/staging restore:

```bash
npm run migrate:db -- postgresql-to-firestore
```

The migration script upserts by the original Firestore document ID. Take an independent backup before either direction. Run migration during a write freeze or implement dual-write/change capture before production cutover; this script alone is a one-time bulk copy, not continuous replication.

## Authentication requirements

The API validates Firebase ID tokens and expects custom claims `role` (`admin`, `instructor`, `student`) and `schoolId`. New student/instructor accounts created through `createSchoolAccount` now receive these claims. Existing accounts must be assigned claims once by a trusted administrator:

```bash
npm run set:claims -- <FIREBASE_AUTH_UID> admin <SCHOOL_ID>
```

The user must refresh their ID token by signing out/in. Never accept role or schoolId from Flutter request bodies. JWT mode verifies HS256 tokens, but a trusted token issuer/login integration must be deployed before switching `AUTH_PROVIDER=jwt`.

## Storage signing endpoint

Authenticated API endpoint:

`POST /v1/storage/upload-signature`

Example body:

```json
{"purpose":"student-profile","extension":"jpg","contentType":"image/jpeg"}
```

Supported purposes: `student-profile`, `instructor-profile`, `success-story`, `certificate`, `document`. Success story uploads are admin-only; student/instructor profile uploads are role-limited. Cloudinary credentials remain server-side. The endpoint currently returns upload credentials/signature only; client upload and secure download URL handling must be connected in the corresponding Flutter profile/certificate repositories before treating those screens as provider-independent.

## API surface in this foundation

- `GET /health`
- `GET /v1/<allowlisted-collection>/<id>`
- `GET /v1/<allowlisted-collection>` (admin only)
- `POST /v1/<allowlisted-collection>` (admin; instructor attendance create is scoped)
- `PATCH /v1/<allowlisted-collection>/<id>`
- `DELETE /v1/<allowlisted-collection>/<id>` (admin)
- `POST /v1/storage/upload-signature`

Collections: students, instructors, vehicles, payments, attendance, bookings, lessons, certificates, success_stories, locations, expenses, notifications, audit_logs, school_settings.

This is a generic compatibility API foundation. Before exposing each route to the client, add collection-specific schema validation, field-level access checks, audit logging and integration tests. The current generic API intentionally restricts list access to admins and applies ownership checks to single-record reads.

## Client build define

After the feature repositories have been migrated to `DriveProApiClient`, build with one backend URL:

```powershell
flutter build web --release --dart-define=API_BASE_URL=https://<backend-host>
```

For Android, use the same `--dart-define=API_BASE_URL=...` value in the APK build. API URLs are public configuration, not secrets. Do not put Cloudinary API secret, database URL/password, email API key or SMS auth token into `--dart-define`.

## Production safety notes

- Render Free may sleep and has cold starts; it is for client testing, not a production availability guarantee.
- Firebase Cloud Functions and Firebase Storage have plan/billing requirements. Switching to PostgreSQL does not remove Firebase Auth dependencies unless the auth migration is completed too.
- Cloudinary private/authenticated assets need a secure signed-download flow before using it for certificates or identity documents. Do not expose private documents with public URLs.
- A PostgreSQL database switch requires the migration script and a controlled cutover; configuration alone is not data migration.
- Keep a separate off-provider backup. A backup in the same storage account is not disaster recovery.
