# DrivePro consolidated source — 25 December 2026

## What is included
- Latest uploaded source merged with the existing provider/API migration work.
- Shared REST API foundation for Render and Firebase HTTPS Functions.
- Firestore and PostgreSQL JSONB database adapters.
- Firebase ID-token and preliminary HS256 JWT verification adapters.
- Public catalogue API and lessons API tranche.
- Certificate issue/history/download flow (private Firebase Storage download only).
- Database-record backup/restore API and updated Backup & Restore screen wording.
- GBP/UK and English-only requirements retained in the source.

## Important: not a completed provider migration
Do not switch production to PostgreSQL or JWT yet. Student, Instructor, Admin, Attendance, Payments, Bookings/Schedule, Auth/Profile, and parts of Certificates still have direct Firebase SDK dependencies or incomplete API workflows. Generic CRUD is not a safe substitute for transactional payments, booking concurrency, or feature-level authorization.

## Backup limitations
The current backup contains database records only. It does not include photos, documents, or other binary objects; it is stored in the same configured database provider, not an independent off-site destination. Create a separate provider-level backup before migration or production changes.

## Provider limitations
- Flutter API authentication currently uses Firebase ID tokens.
- JWT verification exists, but JWT issuance/login/refresh/revocation and issuer/audience/key-rotation controls are not complete.
- Cloudinary authenticated certificate download is not implemented; the certificate download endpoint currently supports Firebase Storage only.
- Notification delivery requires production provider credentials and has not been live-tested.

## Validation performed for this ZIP
- Backend TypeScript `tsc --noEmit`: PASS.
- Flutter `flutter analyze` / `flutter build`: NOT RUN (Flutter SDK unavailable in the build environment).
- Live Firebase/Render/PostgreSQL/storage/email/SMS and end-to-end role tests: NOT RUN.
- ZIP integrity: checked after archive creation.

## Fresh setup (Windows PowerShell)
1. Extract this ZIP so the project folder is `C:\drivingschool`.
2. Open PowerShell in `C:\drivingschool`.
3. Run:
   ```powershell
   flutter pub get
   cd functions
   npm install
   npm run build
   cd ..
   flutter analyze
   ```
4. Configure Firebase and Render secrets only in their respective secure environment settings. Do not put service-account JSON, database passwords, email API keys, or SMS secrets in Flutter `--dart-define` values.
5. Keep `DATABASE_PROVIDER=firestore` and `AUTH_PROVIDER=firebase` until the remaining modules and live integration tests are completed.
