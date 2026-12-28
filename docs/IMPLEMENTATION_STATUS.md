# DrivePro implementation status — follow-up patch

## Implemented in this follow-up

- Admin Success Stories CRUD (student, course, instructor, achievement, photo); public website queries and displays the latest six active stories.
- Student and instructor profile photo upload to Firebase Storage from admin forms and from each person's own portal. Owner photo-only Firestore updates are explicitly constrained by rules; instructor public mirror photo is synchronized.
- Attendance authorization is enforced by Firestore rules, not only by UI filters: instructor creates are limited to their own assigned, real, elapsed, non-cancelled lessons; admin corrections are constrained to real lessons and the admin's location. Existing rule set was retained and integrated with the supplied rules.
- Dashboard recent activity now reads an append-only activity feed populated by Functions for student/instructor registrations, payments and attendance. Location admins query only their own location.
- Student and instructor edit/archive/restore/permanent-delete actions. Archiving disables the corresponding login; restore re-enables it. Permanent deletion removes Auth login and profile/recovery records and owned UID-keyed profile photos, while historical payment/attendance/payout records remain for audit.
- Vehicle archive/restore action available in the admin list.
- Security question save flow already persists the recovery record and account setup flags; the responsive dialog and current-password verification remain in place. Runtime persistence testing still requires a deployed test account.
- Responsive dashboard metrics grid and constrained mobile forms retained; profile-photo controls are available on mobile layouts.
- Main-admin Backup & Restore page and callable Functions: versioned Firestore backup, timestamp-safe restore, Storage object copy/restore, backup audit log, confirmation before restore.
- Firestore-to-Firestore migration CLI exports/imports the versioned JSON format and Storage objects. Detailed commands are in `DRIVEPRO_BACKUP_RESTORE_AND_MIGRATION.md`.

## Important scope limits

- Migration tooling currently supports Firebase/Firestore project-to-project data migration. A switch to a non-Firebase database or storage vendor is **not configuration-only yet**: repositories and security rules use Firebase SDKs directly and require a provider adapter plus authorization-parity tests. Do not switch to an unrelated database by changing only an endpoint.
- Firebase Authentication password hashes are not exported by the migration script. Use Firebase-supported Auth migration or require password resets; never copy plaintext passwords.
- Backup caps are 5,000 documents per collection and 3,000 Storage objects per backup. Larger installations need paginated/chunked backup expansion.
- Restore is a merge by document ID; it does not delete newer records. Test restore in a separate Firebase project before production recovery.
- The profile photo and success story upload paths use Firebase Storage download URLs. Keep Storage rules deployed and do not expose the private `backups/` prefix.

## Verification performed in this workspace

- `functions/`: `npm run build` — passed.
- `functions/`: `npm run typecheck` — passed.
- `functions/scripts/migrate-firestore.mjs`: `node --check` — passed.
- `firebase.json` and `firestore.indexes.json`: JSON parsing — passed.
- Flutter SDK, Firebase CLI and emulator were not available here. Flutter analyze/build, Firestore/Storage Rules emulator tests, deployment, email/SMS delivery, browser UI tests and phone tests have not been run. Do not treat this patch as production-tested until those checks pass.
