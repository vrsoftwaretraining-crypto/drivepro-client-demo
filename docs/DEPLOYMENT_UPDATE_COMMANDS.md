# DrivePro deployment update commands

Run these commands from the existing Windows project folder. Keep the existing `.git` folder; do not replace it with a source ZIP that contains no Git metadata.

## 1. Verify and commit the updated source

```powershell
cd C:\drivingschool
flutter pub get
flutter analyze
flutter test
npm --prefix functions ci
npm --prefix functions run build

git status
git add functions/.env.example functions/src/api/handler.ts functions/lib/api/handler.js render.yaml .gitignore docs/DEPLOYMENT_UPDATE_COMMANDS.md test/contact_validators_test.dart lib/core/demo/demo_backend.dart lib/core/utils/contact_validators.dart lib/core/widgets/details_dialog.dart lib/core/services/payment_receipt_service.dart lib/features/admin/presentation/admin_accounts_page.dart lib/features/admin/presentation/credentials_dialog.dart lib/features/auth/presentation/account_profile_page.dart lib/features/booking/presentation/booking_requests_page.dart lib/features/booking/presentation/public_booking_page.dart lib/features/call_automation/presentation/call_autoreply_page.dart lib/features/dashboard/presentation/dashboard_page.dart lib/features/dashboard/presentation/role_portal_page.dart lib/features/finance/presentation/instructor_fees_page.dart lib/features/instructors/presentation/instructors_page.dart lib/features/locations/presentation/locations_page.dart lib/features/payments/presentation/payments_page.dart "lib/features/schedule/presentation/schedule_page - Copy.dart" lib/features/schedule/presentation/schedule_page.dart lib/features/schedule/presentation/slot_board.dart lib/features/settings/presentation/school_settings_page.dart lib/features/students/presentation/students_page.dart lib/features/students/presentation/student_form_dialog.dart lib/features/vehicles/presentation/vehicles_page.dart
git status
git commit -m "Complete DrivePro UI, receipts and UK validation updates"
git push origin main
```

Review `git status` before committing. The command stages only the changed project files. Do not stage local secrets, service-account JSON files, `android/local.properties`, generated build folders, or separate backup files.

## 2. Build and deploy Firebase Hosting (Spark-compatible)

```powershell
cd C:\drivingschool
flutter build web --release --dart-define=API_BASE_URL=https://drivepro-api.onrender.com --dart-define=REQUIRE_API=true --dart-define=AUTH_PROVIDER=firebase
firebase deploy --only hosting
```

This deploys the Flutter web client only. Do not run `firebase deploy --only functions`; the API is hosted on Render and Firebase Functions deployment may require Blaze billing.

## 3. Deploy the Render API

The repository contains `render.yaml`. If the Render service is connected to this GitHub repository with Auto Deploy enabled, the `git push origin main` above triggers a Render deployment. Confirm the deploy finishes successfully in the Render dashboard and check:

```text
https://drivepro-api.onrender.com/ping
```

Expected response includes `"status":"ok"`.

If Auto Deploy is disabled, open the existing `drivepro-api` service in Render and choose **Manual Deploy → Deploy latest commit**. Keep the existing private environment variables in Render; never add service-account JSON, Cloudinary secrets, Brevo keys, Twilio keys, or other secrets to GitHub.

## 4. One-time school ID initialization

After the new Hosting deployment is live, sign in with the main Admin account, open **School Settings**, and click **Verify / initialize** beside `mentor-driving-london`. If it succeeds, sign out and sign in again so Firebase refreshes the Admin custom claims.

## 5. Post-deployment smoke checks

- Admin, Student and Instructor sign-in.
- Student / Instructor / Vehicle detail popup photos.
- Student and Instructor photo upload from their own panels.
- Admin photo upload for Student / Instructor / Vehicle.
- Student payment and Instructor fee receipt downloads.
- UK mobile examples: `07123 456789`, `+44 7123 456789`.
- School logo/banner and Success Stories image upload.
- Certificates: issue, preview and download.
- Check the Render `/ping` endpoint and browser network errors.
