# DrivePro — Production Deployment Guide

This patch targets Firebase project `drivingschool-3fc49` and the Flutter project in `C:\drivingschool`. It uses real Firebase Authentication, Firestore, Storage and Cloud Functions. There is no supported demo/in-memory runtime in this patch.

## 1. Replace the logo later

The app and public website reference `assets/logo.jpg`. A blank placeholder file is included so the Flutter asset bundle can build. Replace it with the final logo using the exact same path and filename:

`C:\drivingschool\assets\logo.jpg`

Do not rename the file unless you also change `pubspec.yaml` and the asset reference in `public_landing_page.dart`.

## 2. Prerequisites

Install Flutter (stable), Node.js 20, Firebase CLI and Git. Open PowerShell:

```powershell
cd C:\drivingschool
flutter --version
node --version
firebase --version
firebase login
firebase use drivingschool-3fc49
```

Confirm the active Firebase project before deploying:

```powershell
firebase projects:list
firebase use
```

## 3. Install dependencies and build Cloud Functions

```powershell
cd C:\drivingschool\functions
npm ci
npm run build
npm run typecheck
```

The TypeScript source is `functions/src/index.ts`; Firebase runs the compiled `functions/lib/index.js`.

## 4. Configure transactional email

The backend supports Brevo, SendGrid, Resend, and a generic HTTPS REST mail adapter. Configure secrets in Firebase; never put provider keys in Flutter, `--dart-define`, Git, or Hosting files.

For Brevo (recommended if its sender/domain is verified):

```powershell
firebase functions:secrets:set DRIVEPRO_MAIL_PROVIDER
# Enter: brevo
firebase functions:secrets:set DRIVEPRO_MAIL_API_KEY
# Enter the Brevo v3 API key
firebase functions:secrets:set DRIVEPRO_MAIL_FROM_EMAIL
# Enter the verified sender address
firebase functions:secrets:set DRIVEPRO_MAIL_FROM_NAME
# Enter: DrivePro Driving School
firebase functions:secrets:set DRIVEPRO_MAIL_API_URL
# Enter: none (Brevo default endpoint is used)
firebase functions:secrets:set DRIVEPRO_EMAIL_ENABLED
# Enter: true
```

Alternative providers: set `DRIVEPRO_MAIL_PROVIDER` to `sendgrid` or `resend`, and put that provider's API key in `DRIVEPRO_MAIL_API_KEY`. For a custom HTTPS REST email provider, set `DRIVEPRO_MAIL_PROVIDER=custom` and `DRIVEPRO_MAIL_API_URL` to its HTTPS endpoint. The current custom adapter expects a bearer-token JSON endpoint accepting `from`, `to`, `subject`, `text`, and `html`.

## 5. Configure transactional SMS

### Twilio

```powershell
firebase functions:secrets:set DRIVEPRO_SMS_PROVIDER
# Enter: twilio
firebase functions:secrets:set DRIVEPRO_TWILIO_ACCOUNT_SID
firebase functions:secrets:set DRIVEPRO_TWILIO_AUTH_TOKEN
firebase functions:secrets:set DRIVEPRO_TWILIO_FROM_NUMBER
# Enter the Twilio sender in E.164 format, e.g. +44...
firebase functions:secrets:set DRIVEPRO_SMS_ENABLED
# Enter: true
```

For Twilio, set the generic REST secrets to `none` because the same functions also expose the generic provider adapter:

```powershell
firebase functions:secrets:set DRIVEPRO_SMS_API_URL
firebase functions:secrets:set DRIVEPRO_SMS_API_KEY
firebase functions:secrets:set DRIVEPRO_SMS_AUTH_HEADER
firebase functions:secrets:set DRIVEPRO_SMS_AUTH_PREFIX
firebase functions:secrets:set DRIVEPRO_SMS_HTTP_METHOD
firebase functions:secrets:set DRIVEPRO_SMS_CONTENT_TYPE
firebase functions:secrets:set DRIVEPRO_SMS_REQUEST_TEMPLATE_JSON
firebase functions:secrets:set DRIVEPRO_SMS_EXTRA_HEADERS_JSON
```

Enter `none` for each optional generic setting. If using a non-Twilio SMS provider, set `DRIVEPRO_SMS_PROVIDER` to its provider label and configure the generic HTTPS REST URL, key, auth header/prefix, method, content type and JSON template. JSON templates can use `{phone}`, `{message}`, `{schoolName}`, `{callId}`, and `{apiKey}` placeholders. Providers requiring custom HMAC/OAuth signing need a dedicated adapter rather than pretending the generic adapter supports them.

Phone numbers should be saved in international format where possible. UK local mobile numbers beginning `07` are normalized to `+44` by this patch. Twilio geographic permissions, sender registration, UK messaging compliance and any required template/consent rules must be enabled in the provider account.

## 6. Deploy Firebase rules and functions

Cloud Functions v2 and scheduled functions require the Firebase Blaze billing plan and an attached billing account. Firebase Authentication, Firestore and Storage can still be used on their free quotas, but this notification automation is not deployable as a true server-side Firebase Function on Spark alone. Do not enter a fake/demo setting to bypass this requirement.

After configuring all secrets:

```powershell
cd C:\drivingschool
firebase deploy --only firestore:rules,firestore:indexes,storage
firebase deploy --only functions
```

If prompted, confirm the deployment. Wait for all four notification triggers and the existing functions to finish deploying. If the project cannot enable Blaze, host the same notification worker in a separately managed HTTPS backend (for example a paid/free-tier server provider that permits persistent webhook/background execution) and configure secrets there; do not put API keys in the Flutter client.

## 7. Build and deploy the website

```powershell
cd C:\drivingschool
flutter pub get
flutter analyze
flutter build web --release
firebase deploy --only hosting
```

The configured Hosting public directory is `build/web` and routes rewrite to `/index.html`.

## 8. Build Android APK (optional)

```powershell
cd C:\drivingschool
flutter pub get
flutter build apk --release
```

APK output:

`build\app\outputs\flutter-apk\app-release.apk`

## 9. Notification behavior

- New Firestore document in `students` → student registration email and SMS.
- New Firestore document in `instructors` → instructor registration email and SMS.
- New Firestore document in `payments` → payment receipt email and SMS to the associated student/payer, using student email/phone.
- Student transitions to `courseCompleted == true` and has a `certificateUrl` → course completion email and SMS with the certificate link.
- Certificate PDF is generated from the Certificates screen only for a student already marked course-completed, uploaded to Firebase Storage, and the resulting URL is saved to the student record. That save completes the notification condition if the course was marked completed first.

Delivery attempts are recorded in `notification_logs`. Email and SMS channel success are tracked separately so a retry after one channel fails does not resend the channel that already succeeded. Check Cloud Functions logs and `notification_logs` for failures.

## 10. Production verification checklist

1. Create a test student with a valid email and UK/international phone; verify both messages and the `student_registration` log.
2. Create a test instructor with email and phone; verify both messages.
3. Record a small test payment; verify the receipt number, amount and method in email/SMS and `payment_received` log.
4. Mark the test student's course completed, issue the certificate from Certificates, and verify the PDF is stored under `certificates/{studentId}/` and both messages contain its link.
5. Temporarily disable one channel with its enabled secret set to `false`, deploy again, and verify the other channel still works.
6. Review Firestore/Storage rules and test with student, instructor, location-admin and main-admin accounts. Never use a main-admin account for routine student testing.

## 11. Important migration notes

- Currency presentation and newly recorded payment currency are GBP (`GBP`, `£`). Existing numeric fee/payment values are not automatically converted: confirm whether existing amounts were entered as GBP or INR and migrate them explicitly before production use.
- Existing Firebase users and records remain in the same project; do not create a new Firebase project for this patch unless you also plan and test a data migration.
- The placeholder `assets/logo.jpg` must be replaced with the actual approved logo before public launch.
- Never commit Firebase service-account keys, Brevo/Twilio keys, or `.env` files.


## 12. Deploy the new administration, story, activity and backup features

The follow-up patch adds new Functions (`createDriveProBackup`, `restoreLatestDriveProBackup`, and activity-feed triggers), new Firestore indexes/rules, and Storage rules for profile/story images. Deploy all of them together:

```powershell
cd C:\drivingschool
cd functions
npm ci
npm run build
npm run typecheck
cd ..
firebase deploy --only firestore:rules,firestore:indexes,storage,functions
```

The public website's latest-six Success Stories section reads active documents from `success_stories`. Main admins manage these from **Success Stories** in the dashboard. Student and instructor profile photos can be uploaded from the admin edit form or from the person's own portal. Image limit is 5 MB; JPG, PNG and WEBP are supported.

Attendance write authorization is enforced by Firestore rules: instructors may create student attendance only for their assigned real lesson, and admins may mark/correct attendance only against lessons in their authorized location. Test with separate main-admin, location-admin, instructor and student accounts after rules deploy.

Student/instructor archive disables the login; restore enables it. Permanent delete removes the login and core profile/recovery records. Historical payment, attendance and instructor payout rows are deliberately retained for audit.

## 13. Backup and restore

1. Deploy Functions, Firestore rules/indexes and Storage rules first. Cloud Functions require Blaze billing.
2. Sign in as the main administrator and open **Backup & Restore**.
3. Click **Create backup now**. The function exports supported Firestore collections and copies up to 3,000 Storage objects into the private `backups/` prefix. It records the result in `backup_logs` and provides a one-hour signed JSON download link.
4. Download and keep the JSON file in a separate secure location. The associated assets are kept in Firebase Storage under `backups/assets/`.
5. Before restoring, create a new backup. Click **Restore latest backup** and confirm. Restore merges documents by ID and restores Storage objects; it does not delete newer records.

See `docs/DRIVEPRO_BACKUP_RESTORE_AND_MIGRATION.md` for limits, off-site handling and migration commands. Test recovery in a staging Firebase project before using it on production.

## 14. Firestore project migration

The `functions/scripts/migrate-firestore.mjs` CLI exports the canonical DrivePro version-1 JSON schema and Storage objects, and imports/merges them into another Firebase project. Set `GOOGLE_APPLICATION_CREDENTIALS`, `FIREBASE_PROJECT_ID` and `FIREBASE_STORAGE_BUCKET` to the correct source/target values. Do not commit service-account files. Firebase Auth users/password hashes need a separate supported migration/reset process.

A non-Firebase database/storage provider is not yet a configuration-only switch; a compatible repository/provider adapter and security-rule parity tests are required first.

## 15. Final validation still required

This workspace did not have Flutter SDK, Firebase CLI or a connected Firebase project. Run `flutter pub get`, `flutter analyze`, `flutter build web --release`, and (if required) `flutter build apk --release` on your Windows development machine. Deploy to a staging Firebase project and test all roles, rules, backup/restore, photos, story publishing, registration/payment/completion notifications and provider delivery before production cutover.
