# DrivePro WebP + Cloudflare R2 deployment

## What changed

- Profile, student, instructor, vehicle, success-story, school-logo and school-banner image uploads now call the authenticated Render API when `API_BASE_URL` is configured.
- The Node backend validates JPG/PNG/WebP input, applies EXIF orientation, resizes without enlarging, and encodes WebP (quality 80). Profile/logo images are capped at 800 px; vehicle/story/banner images at 1600 px.
- The optimized WebP is written to the selected storage provider. With `STORAGE_PROVIDER=s3`, the backend writes directly to Cloudflare R2.
- Certificates, licenses, receipts and other documents are not passed through the image converter; keep their original PDF/image format.
- R2 image URLs are stable API media URLs (`/v1/media?...`). The API redirects to the current `S3_PUBLIC_BASE_URL`, so changing the R2 custom media hostname only requires a Render environment-variable update; existing Firestore image URL fields do not need rewriting.

## Provider configuration

Keep these settings in Render Environment, never in Flutter source code:

```env
DATABASE_PROVIDER=firestore
AUTH_PROVIDER=firebase
STORAGE_PROVIDER=s3
FIREBASE_PROJECT_ID=drivingschool-3fc49
FIREBASE_STORAGE_BUCKET=drivingschool-3fc49.firebasestorage.app
FIREBASE_SERVICE_ACCOUNT_BASE64=<service-account-json-base64>
S3_ENDPOINT=https://<ACCOUNT_ID>.r2.cloudflarestorage.com
S3_PUBLIC_ENDPOINT=https://<ACCOUNT_ID>.r2.cloudflarestorage.com
S3_REGION=auto
S3_BUCKET=<private-r2-bucket-for-documents>
S3_PUBLIC_BUCKET=<public-r2-bucket-for-optimized-images>
S3_ACCESS_KEY_ID=<r2-access-key-id>
S3_SECRET_ACCESS_KEY=<r2-secret-access-key>
S3_PUBLIC_BASE_URL=https://media.example.com
MEDIA_BASE_URL=https://drivepro-api.onrender.com
EMAIL_PROVIDER=brevo
EMAIL_API_KEY=<brevo-api-key>
EMAIL_FROM_EMAIL=<verified-sender-email>
EMAIL_FROM_NAME=DrivePro Driving School
CORS_ORIGINS=https://drivingschool-3fc49.web.app,https://drivingschool-3fc49.firebaseapp.com
```

- Create the public R2 bucket and attach the `media.example.com` custom domain to that bucket in Cloudflare.
- Keep the private R2 bucket for documents. Do not attach a public domain to the private bucket.
- `MEDIA_BASE_URL` must be the stable HTTPS Render API URL or, preferably, a custom API domain attached to the Render service. It must not include a trailing slash.
- The Render API service URL used by the Flutter build should be the same stable API domain. Keep the Render service/domain name stable.
- Add any actual production website origin to `CORS_ORIGINS`.

## Deploy backend

1. Push this project to the connected GitHub repository.
2. In Render, create/update the Blueprint using `render.yaml`. The Blueprint uses the free web-service plan; free services can sleep when idle and may have cold-start delay.
3. Add the secret values listed above in Render Environment. Do not commit actual secrets to GitHub.
4. Confirm the build uses Node 20 and runs `npm install && npm run build`; `sharp` is a native dependency and is installed by Render for its Linux runtime.
5. Deploy and test `GET https://<stable-api-domain>/ping`. It should return JSON with `status: ok`.
6. Confirm Render logs show `Storage provider: s3`.

## Build Flutter client

Use the stable API domain in every build. For Flutter Web:

```powershell
flutter pub get
flutter build web --release --dart-define=API_BASE_URL=https://drivepro-api.onrender.com --dart-define=REQUIRE_API=true
firebase deploy --only hosting
```

For Android:

```powershell
flutter build apk --release --dart-define=API_BASE_URL=https://drivepro-api.onrender.com --dart-define=REQUIRE_API=true
```

Replace the example API domain with the real stable Render/custom domain. `REQUIRE_API=true` prevents a production build from silently falling back to direct Firebase Storage uploads.

## URL changes later

- **R2 media custom-domain change:** update `S3_PUBLIC_BASE_URL` in Render. Existing saved image URLs continue to use `/v1/media` and are redirected to the new R2 domain. No Flutter rebuild or Firestore rewrite is required.
- **Render service URL change:** attach a stable custom API domain to the Render service and keep `MEDIA_BASE_URL` and Flutter `API_BASE_URL` on that domain. If the API domain itself must change, update `MEDIA_BASE_URL` and rebuild/redeploy Flutter with the new `API_BASE_URL`; previously saved media URLs still need the old stable domain to remain mapped or be migrated.
- **Firebase Hosting domain change:** add the new origin to `CORS_ORIGINS` and redeploy the backend. No app code change is needed.

## Validation checklist

1. Upload a JPG student profile photo and verify the API response reports `format: webp`.
2. Upload a PNG instructor photo, vehicle photo, school logo and banner; verify the R2 object key ends in `.webp`.
3. Open the returned `/v1/media?...` URL and verify it redirects to the current R2 custom domain and displays.
4. Upload a PDF certificate and verify it remains a PDF and is stored in the private R2 bucket.
5. Test with a non-admin account attempting to upload a vehicle image; the API must reject it.
6. Verify Firebase Firestore stores only image URLs/metadata, not image binary data.

## Important notes

- Existing images are not automatically migrated; this conversion applies to new uploads. Old records continue using their existing URLs until those images are re-uploaded or separately migrated.
- R2 free-tier allowances and Render free-plan limits can change. Render free instances may sleep; this is a low-cost/testing deployment, not an uptime guarantee.
- The current direct-Firebase fallback remains for local development. Production builds should always use `REQUIRE_API=true`.
- The existing storage policy classifies student and instructor profile images as public image objects. Anyone who obtains one of those image URLs may be able to view it. If the school requires private student photos, that policy needs a separate authenticated-media design before production.
