# DrivePro API migration progress (incremental)

This patch adds a shared authenticated Flutter API gateway and routes the public catalogue through the API when `API_BASE_URL` is configured. It also adds read-only public catalogue and public booking-request endpoints, and registers the schedule/booking collections in the API allowlist.

## Important status

This is **not** a complete migration of the Flutter application. Existing Admin, Student, Instructor, Attendance, Payments, Lessons, Schedule, Certificates, Backup/Restore, Auth/profile, settings and other screens still contain direct Firebase SDK usage. The API handler's generic CRUD routes are not a substitute for feature-specific validation, transactional payment/booking logic, or a complete backup/restore implementation. Do not switch `DATABASE_PROVIDER=postgresql` for production until those modules and tests are complete.

## Current API additions

- `GET /v1/public/catalog`: returns active public vehicles/instructors, school info and occupied slots.
- `POST /v1/public/booking-requests`: validates required contact/course fields and stores a pending enquiry.
- Added `schedule_slots`, `slot_bookings`, `booking_requests`, `booking_slots`, `public_vehicles`, `public_instructors`, `public_info`, `users`, `notification_logs`, and `backup_manifests` to the allowlist.
- Added `DriveProApi` shared Flutter gateway using Firebase ID token authentication.
- `PublicCatalog.load()` uses the API when `API_BASE_URL` is configured; legacy Firestore mode remains when it is not.

## Validation performed

- Backend TypeScript `tsc --noEmit`: passed.
- Flutter analyze/build: not run in this environment.
- Live API/database, authorization, booking concurrency, payment consistency, storage access, backup/restore and notification delivery: not tested.


## Follow-up tranche: Lessons API migration

- `LessonRepository` now uses the shared `DriveProApi` for list/create/status updates whenever `API_BASE_URL` is configured; Firebase remains the fallback when it is not.
- API list polling is every 20 seconds because REST does not provide Firestore snapshot streams.
- Lesson timestamps are serialized as ISO-8601 for REST and parsed from either Firestore Timestamp or ISO-8601 values.
- API list access now scopes instructor lesson/attendance/slot/student rows and student lesson/attendance/payment/booking/certificate rows to the authenticated UID. Admin list behavior remains school-scoped.
- Backend TypeScript `tsc --noEmit` and build completed successfully for this tranche. Flutter analyze/build and live API role tests remain outstanding.

## Follow-up tranche: private certificate issuance API

- Certificate PDF generation now uses the provider-neutral API when `API_BASE_URL` is configured; Firebase mode remains as the compatibility fallback.
- The API requests a school/user-scoped upload signature, uploads the PDF to the selected storage provider as a private/authenticated object, then creates a `certificates` record through the API.
- The API only allows admins to request certificate/document upload signatures and issue certificate records. It verifies that the student belongs to the admin's school and has `courseCompleted=true`, and checks that the private object path is scoped to that school.
- Certificate issuance creates a notification event for the student's email/phone through the configured notification provider. Provider notification delivery still depends on the server environment being correctly configured.
- Important limitation: this tranche stores the private object path and certificate metadata; a complete authenticated certificate download/preview endpoint and UI history/retrieval workflow are still outstanding. Do not make the Cloudinary authenticated object public or expose its raw storage path as a download URL.
- Validation: TypeScript `tsc --noEmit` and compiled build passed. Flutter analyze/build and live storage/provider tests were not run in this environment.

## Backup/restore and certificate access follow-up tranche

- Added authenticated `POST /v1/backups`, `GET /v1/backups`, and `POST /v1/backups/:id/restore` routes. They use the selected `DatabaseProvider`, require an admin with a school claim, isolate snapshots by `schoolId`, preserve source record IDs, and restore by merge without deleting newer records.
- Backup snapshots are stored as individual `backup_records` rows plus a `backup_manifests` record, avoiding a single oversized Firestore document. The current safety cap is 500 total records per backup; the manifest reports collections that may be truncated.
- The Flutter Backup & Restore screen now uses the REST API and shows backup history, creation status, and per-backup restore actions. It no longer invokes the Firebase callable functions in API mode.
- Added `GET /v1/certificates/:id/download`, which checks school ownership and student ownership, then issues a five-minute Firebase Storage signed read URL. Certificate history is displayed in the Certificates screen and can be previewed through that endpoint.
- Important limitations: binary photos/documents are not included in database snapshots; the current backup cap is 500 records; backup rows are persisted in the selected database rather than copied to independent object storage. Cloudinary authenticated certificate download is not yet implemented and returns HTTP 501 rather than exposing a public URL. These features must not be described as complete disaster-recovery backups until asset copying, pagination/unbounded export, independent storage, and restore validation are implemented and tested.
- Validation: backend TypeScript `tsc --noEmit` and compilation pass. Flutter analyze/build and live Firestore/PostgreSQL/Storage tests were not available in this environment.

## Backup pagination hardening tranche (2026-12-25)

- Added offset pagination to the provider-neutral database contract and both Firestore/PostgreSQL adapters.
- Backup now iterates every school-scoped collection in pages of 500, rather than silently stopping at 500 records across the entire school.
- Added configurable `BACKUP_MAX_RECORDS` safety ceiling (default 100,000; hard cap 500,000), a `running` manifest before snapshot work, and `completed`/`failed` manifest status.
- Restore now paginates the backup-record collection and refuses incomplete/failed backups.
- Restore remains an ID-preserving merge; it does not delete records that were created after the backup.
- Binary assets/photos/documents are still excluded. Backups are stored in the selected database, not yet an independent object-storage target. This is not sufficient by itself for disaster recovery.
- Verification: TypeScript typecheck and compilation pass. No live Firestore/PostgreSQL test, load test, Flutter build, or end-to-end restore test was available in this environment.
