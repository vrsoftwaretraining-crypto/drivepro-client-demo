# Locations, location admins, finance and member tracking

Developed by @Ramana Code Softwares

## Who can do what
| | Main admin | Location admin (office operator) |
|---|---|---|
| Locations, location-admin logins, default password | yes | no |
| Reset a location admin's password | yes | no |
| Students, instructors, vehicles, payments, expenses, instructor fees | all locations (or pick one in the top bar) | own location only |
| Reset password / delete / mark course completed for students and instructors | yes | own location only |
| School settings, admin accounts, auto SMS | yes | no |

## New menu items
Members & tracking, Expenses, Instructor fees, Income & expense (all admins) and Locations & team (main admin).

* **Members & tracking** - tabs: Students, Course completed, Instructors. Open a person to see lessons done, fees paid, receipts,
  then Mark course completed / Reset password / Delete / Pay fee.
* **Expenses** - petrol, vehicle repair, service, rent, ... per location.
* **Instructor fees** - pay an instructor (cash/UPI/bank), full history. The instructor sees "My fee payments" in their own login.
* **Income & expense** - student fees against expenses + instructor fees, for one location or all, by month / year / custom dates, with a location-wise table.

## Default password
Locations & team -> "Default password for new members" (built-in fallback: `DrivePro@123`).
Every student/instructor created by an admin signs in with their e-mail + this password and must set a new password and 3 security questions at first login.
Anyone who knows a member's e-mail can sign in until the member's first login, so pass the login on privately and change the default now and then.

## Location admin
Locations & team -> New location admin: pick the location, name, username and password (the main admin chooses it). Sign in with the username.
First login forces a new password + security questions. Forgot it? Main admin -> Reset password.

## Password reset and deleting a login need Cloud Functions (Blaze plan)
Firebase lets only the Admin SDK change another person's password. `functions/src/index.ts` has `adminResetPassword` and `adminDeleteUser`.
```
cd functions && npm install && cd ..
flutter pub get
firebase deploy --only functions,firestore:rules --project drivingschool-3fc49
```
Without the functions: delete still removes the profile (the person can no longer use the app, but the e-mail stays registered in Firebase Authentication),
and Reset password shows a clear "functions not deployed" message. The demo build simulates both.

## Existing data
Records saved before this update have no location. The main admin sees them under "All locations" (shown as "Not assigned"); a location admin does not see them.
New records get the location chosen in the top bar (location admin: always their own).

## Not split by location yet
Lessons, attendance, schedule slots, booking requests, call enquiries and reminders are shared by all admins.

## Also in this update
* `expireBookingHolds` now commits in chunks of 200 holds (max 400 writes per batch) so it can no longer exceed Firestore's 500-write limit.
* `firebase.json` now has the `functions` block (source, predeploy build) and the functions emulator port, so `firebase deploy --only functions` works.

## Not verified here
`flutter analyze`, running the app and the new Firestore rules were not run in this environment (no Flutter SDK). The Cloud Functions passed `tsc --noEmit`.
Run `flutter pub get && flutter analyze`, then `firebase emulators:start` (rule syntax errors print at start-up) before release.
