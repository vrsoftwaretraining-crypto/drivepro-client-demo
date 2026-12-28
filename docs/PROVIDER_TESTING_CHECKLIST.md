# Provider switching verification checklist

This patch's provider foundation was statically checked, but live cloud tests have not been run.

## Automated/local checks

- [ ] `npm install` in `functions`
- [ ] `npm run typecheck`
- [ ] `npm run build`
- [ ] `node --check scripts/migrate-database.mjs`
- [ ] `node --check scripts/set-user-claims.mjs`
- [ ] `flutter pub get`
- [ ] `flutter analyze`

## Staging integration checks before PostgreSQL cutover

- [ ] Admin, instructor and student Firebase ID tokens contain correct `role` and `schoolId` claims.
- [ ] `/health` reports the selected database provider.
- [ ] Admin can list only records for the correct school.
- [ ] Instructor cannot list all students or mark attendance for another instructor's student.
- [ ] Student can only read their own permitted records.
- [ ] Student/instructor registration, payments and course completion still generate notifications exactly once.
- [ ] Profile photo upload signature works with selected storage provider.
- [ ] Private certificate/document download is authenticated and never public.
- [ ] Firestore and PostgreSQL collection counts and sample records match after migration.
- [ ] Rollback from PostgreSQL to Firestore is tested on staging.
- [ ] Backup is copied to an independent account/provider and restore is verified.

## Known incomplete integration

The existing Flutter repositories still use Firebase SDK directly. They must be migrated one by one to `DriveProApiClient` before database/auth/storage provider selectors can switch the entire app without source changes. The current API also needs feature-specific validation and end-to-end authorization tests before public production use.
