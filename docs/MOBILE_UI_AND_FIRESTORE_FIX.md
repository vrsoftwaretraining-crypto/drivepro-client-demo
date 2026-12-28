# DrivePro Mobile UI + Firestore Fix

## What changed

1. Admin mobile navigation is now a left-side Drawer instead of the small module popup beside Sign out.
2. The Firestore permission error was addressed at the provider timing point: people/admin streams no longer start an unscoped Firestore query while `appUserProvider` is still loading. This is important for `location_admin`, because the security rules correctly reject an all-location query.
2. Drawer items are clearly visible with icons, borders, selected-state highlighting, and large touch targets.
3. Student and Instructor portals keep the same screen after opening a details dialog and pressing OK.
4. Student bookings, Instructor classes/slots, and assigned students now open bordered detail dialogs on tap.
5. Details dialogs are width/height constrained for phones and keep the existing page underneath.
6. Student/Instructor/Vehicle add, edit, and archive operations explicitly invalidate their Riverpod streams after successful writes so the same page refreshes immediately.
7. Existing Firebase/Firestore architecture is retained.

## Important Firestore permission note

The checked-in `firestore.rules` already contains the intended role/location protection for students, instructors and vehicles. The APK cannot carry Firestore Security Rules. If the deployed Firebase rules are older than this file, deploy the rules before testing the new APK:

```powershell
cd C:\drivingschool
firebase use drivingschool-3fc49
firebase deploy --only firestore:rules
```

Then build the production APK:

```powershell
flutter clean
flutter pub get
flutter build apk --release
```

Do not replace the rules with `allow read, write: if true;`.
