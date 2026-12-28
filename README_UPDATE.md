# DrivePro update package

> **Latest update:** see `docs/CHANGES_AND_SETUP.md` (Blaze-free: local emulator → Spark).

This is an overlay package based on the exact source paths supplied in the uploaded ZIP. It contains the updated `lib/`, `functions/`, `firestore.rules`, `firebase.json`, `pubspec.yaml` and documentation.

It does not include Android/Web/iOS platform folders, build output, local Firebase CLI state or Git history. Merge these files into the existing `C:\drivingschool` project; do not replace or delete the rest of that project.

Start with:
- `docs/DEVELOPMENT_PRODUCTION_GUIDE.md`
- `docs/WORKFLOW_TEST_CHECKLIST.md`

The TypeScript source passed a syntax-transpilation check. A complete Flutter/Dart analysis, Firebase Functions typecheck, emulator test and deployment could not be run in this environment because Flutter/Dart and the Firebase Functions dependencies/CLI are not installed here. Run the validation commands in the guide on the development PC before production deployment.


## Latest feature package
See `docs/DEVELOPMENT_WEEKLY_PICKUP_GUIDE.md` for the Weekly Schedule view, mandatory pickup address, local emulator run steps, and validation checklist.

---
## Fix round: instructor dialog, forgot password, login field, theme

1. **Add/Edit instructor "Assertion failed ... _dependents.isEmpty"** - the dialog controllers were disposed
   while the dialog was still fading out. Instructors dialog is now its own StatefulWidget; every other
   function-level dialog (admin accounts, booking requests, enquiries, lessons, reminders, vehicles) uses
   `disposeLater()` (lib/core/utils/dispose_later.dart).
2. **Forgot password** - after the 3 security answers are correct the password is SHOWN on screen
   (copy / hide buttons). No reset e-mail / link is sent any more.
   * The password copy is stored encrypted with a key made from the 3 answers (recovery/{uid}.pw).
   * It is saved when the user sets security questions (first-login setup page or the shield icon).
     Both now ask for the current password. Accounts that saved questions earlier must re-save them once.
   * Demo build: user `admin`, answers `greenfield` / `tommy` / `warangal` -> shows `Admin@12345`.
3. **Login: password box not editable after a wrong password** - the box is cleared, focus returns to it,
   and the autofill context is reset after every failed attempt.
4. **Look & feel** - rounded dialogs, focus/error borders, floating snackbars, popup/chip/button themes.

---
## Fix round 2
* Side menu: replaced the non-scrolling NavigationRail (overflowed by 473 px) with a scrollable `_SideNav`.
* Attendance page: big "Mark attendance" button in a header card.
* Add student / Add instructor now also create the login (email = login) and show the temporary password
  (`credentials_dialog.dart`: show/hide, Copy, WhatsApp). Email is required when adding.
* Profile is now a live stream (`appUserProvider`): if the admin's `users/{uid}` document is deleted or
  deactivated while the app is open, the app shows the "profile inactive - sign out" screen at once.
* permission-denied on Students/Vehicles lists: the rules need `users/{uid}` with role "admin" and active == true.

---
## Slot display: compact table with hover details
`lib/features/schedule/presentation/slot_board.dart` - the big per-slot cards are replaced by a table
(rows = dates, columns = time ranges). Each cell is a small green "Available" / grey "Booked" chip made from the
slots the admin entered. Hover (desktop) or long-press (phone) shows status, date, time, duration, vehicle,
instructor, location, course and fee. Click an available chip to book; a booked chip opens its details.
Used on the public website and in the student portal. Admin slot entry is unchanged.

---
## Locations, location admins, expenses, instructor fees, member tracking
See docs/ADMIN_LOCATIONS_GUIDE.md. Run `flutter pub get` (new package: cloud_functions).

---
## Bright look + full School Settings
* Colourful gradient background behind every panel, gradient title bars, colour-coded side menu buttons, pill tabs, bordered cards.
* School Settings (main admin): school name, app name, tagline, registration no., logo and banner image links (with preview), address, phones, WhatsApp, email, map link,
  weekly timings (per day open/closed + from/to), timings note, and social links (Facebook, Instagram, YouTube, X, LinkedIn, Telegram, website).
  The app name and logo appear in the title bar of every panel; everything appears on the public website (header and footer).
