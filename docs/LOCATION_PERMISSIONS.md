# DrivePro location permissions

- `admin` is the **Super Admin** role created during first application setup.
- `location_admin` is an office operator assigned to exactly one location.
- Super Admin can create/edit/delete students, instructors, vehicles and payments across all locations.
- Location Admin can view records and book/confirm schedule bookings for their own location, but cannot create/edit/delete students, instructors, vehicles or payments.
- Reports and location-scoped streams use the signed-in location.
- A Super Admin can reset another administrator's password through the server-side `adminResetPassword` callable. Passwords are reset, not exposed in plaintext from Firebase Authentication.
- The existing security-question recovery remains available for accounts that have saved recovery data.

## First setup

The first-run bootstrap creates the initial `admin` account. In the UI this account is labelled **Super Admin**.

## Deploy

```powershell
firebase deploy --only firestore:rules,functions
```

- Schedule slots and booking confirmations are location-scoped for location admins.
- New lessons and attendance records are stamped with `locationId` so reports can be filtered safely.
- Existing legacy lessons/attendance documents created before this change may need a one-time locationId backfill before they appear in a location-admin report.
