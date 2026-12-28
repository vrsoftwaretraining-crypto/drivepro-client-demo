# DrivePro Backup, Restore and Database Migration

## In-app backup / restore

1. Deploy Cloud Functions and Storage rules first.
2. Sign in with the main administrator account.
3. Open **Backup & Restore** in the admin navigation.
4. Select **Create backup now**. The callable function exports the supported Firestore collections and copies Storage objects (profile photos, success-story photos, certificates and school assets) into the private `backups/` prefix.
5. Keep a second copy of the JSON backup outside Firebase for disaster recovery. The in-app link is a one-hour signed URL; treat it as a secret.
6. Before restoring, create a fresh backup. Select **Restore latest backup** and confirm.

Restore merges documents by document ID and restores the Storage objects. It does not delete records that were created after the backup. For a full rollback to a historical point, restore into a separate Firebase project first, validate it, then switch the application project configuration.

## Limits and safeguards

- Main administrator only.
- Per collection export cap: 5,000 documents; Storage object cap: 3,000 files per backup. Check Cloud Functions logs for a cap warning and split/extend the process for larger datasets.
- Firestore timestamps are encoded and restored as Firestore `Timestamp` values.
- Provider credentials, Firebase service-account keys, Brevo/SendGrid/Resend keys, Twilio credentials and other runtime secrets are intentionally not exported. Reconfigure them securely in Firebase Functions secrets when moving environments.
- The `backups/` folder must remain private. Do not add public read rules for it.
- Keep Firebase Storage retention/versioning enabled where available; this backup feature is not a replacement for a separate off-site backup policy.

## Firestore project-to-project migration CLI

Run from `functions/` with Node 20 and the installed dependencies. Use a dedicated service account with least-privilege access. Never commit its JSON key.

PowerShell export:

```powershell
$env:GOOGLE_APPLICATION_CREDENTIALS='C:\secure\drivepro-source-service-account.json'
$env:FIREBASE_PROJECT_ID='source-project-id'
$env:FIREBASE_STORAGE_BUCKET='source-project-id.firebasestorage.app'
node .\scripts\migrate-firestore.mjs export .\drivepro-migration.json
```

PowerShell import into a target Firebase project:

```powershell
$env:GOOGLE_APPLICATION_CREDENTIALS='C:\secure\drivepro-target-service-account.json'
$env:FIREBASE_PROJECT_ID='target-project-id'
$env:FIREBASE_STORAGE_BUCKET='target-project-id.firebasestorage.app'
node .\scripts\migrate-firestore.mjs import .\drivepro-migration.json
```

The CLI exports/imports the canonical version-1 Firestore JSON schema and merges by document ID. It preserves Firestore timestamps and copies Firebase Storage objects into a sibling `.assets` folder for transfer. It does not migrate Firebase Authentication password hashes; export/import Auth user profiles separately and require password resets or a supported Auth migration procedure. Validate counts, security rules, indexes, Auth users, Storage URLs and role-based access in the target project before changing production `firebase_options.dart`/project configuration.

## Switching to a non-Firebase database or storage vendor

This codebase currently uses Firebase Auth, Firestore and Firebase Storage SDKs directly in several repositories and security rules. The included migration format provides a portable data handoff, but switching to an unrelated database/storage vendor is **not yet configuration-only**. That change requires a provider adapter implementing the same repository contracts, equivalent authorization enforcement, and a tested data import. Do not switch providers by changing only a URL until those adapters and parity tests exist.
