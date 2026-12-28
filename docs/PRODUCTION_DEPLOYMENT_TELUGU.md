# DrivePro Production Deployment Guide (తెలుగు)

ఈ guide ఈ repositoryలోని ప్రస్తుత setup ఆధారంగా ఉంది: **Flutter Web + Android**, **Firebase Auth + Firestore**, **Render API**, **Cloudinary**. మొదటి production deployment‌కు ఇదే సిఫారసు చేసిన configuration. Render, Cloudinary, Firebase credentials‌ను source codeలో లేదా Flutter build commandలో పెట్టకండి.

## 1. ఎక్కడ ఏది deploy చేయాలి

| భాగం | ఎక్కడ deploy చేయాలి | ఏమి ఉంచాలి |
| --- | --- | --- |
| Flutter website | Firebase Hosting | Web build files (`build/web`) |
| Backend API | Render Web Service | `functions/`లోని Node.js/TypeScript API |
| Login | Firebase Authentication | Email/password users, custom claims |
| Main database | Cloud Firestore | Students, instructors, lessons, payments తదితర records |
| Photos / uploaded media | Cloudinary | Public profile/story/logo images; private documents‌కు authenticated delivery |
| Android app | APK file | Flutter release build; Play Storeకి వేరే signing అవసరం |

**గమనిక:** Firebase Hostingలో website deploy అవుతుంది; Renderలో API మాత్రమే deploy అవుతుంది. Cloudinaryలో photos/files ఉంటాయి; database records కాదు. `firebase_options.dart`లోని Firebase project `drivingschool-3fc49`.

## 2. మొదటి deploy‌కు ముందు

1. Repositoryని GitHubకు push చేయండి. `.env`, Firebase service-account JSON, Cloudinary API secret, Brevo/Twilio secrets, keystore ఏదీ commit చేయకండి.
2. Firebase Consoleలో `drivingschool-3fc49` project తెరవండి.
3. Authentication → Sign-in method → **Email/Password** enable చేయండి.
4. Firestore Database create/enable చేయండి.
5. Project Settings → Service accounts → Generate private key ఎంచుకోండి. JSONను source folder బయట భద్రమైన చోట ఉంచండి; ఉదాహరణ `C:\secure\drivepro-service-account.json`.
6. Firebase Storageను appలో fallback లేదా పాత media కోసం వాడితే enable చేయండి. ప్రధాన image provider Cloudinaryగా ఉంచండి.
7. Cloudinaryలో account సృష్టించి Dashboard నుంచి **Cloud name**, **API Key**, **API Secret** తీసుకోండి.
8. Firebase project billing/quotas, Cloudinary plan/quotas, Render planను మీ అవసరానికి సరిపడేలా ఎంచుకోండి. Free tiersలో usage limits లేదా sleeping behavior ఉండవచ్చు; production traffic‌కు ముందు provider dashboardలో ప్రస్తుత limits చూడండి.

## 3. Render API deploy

1. Render Dashboard → **New → Blueprint** ఎంచుకుని GitHub repository connect చేయండి.
2. Repositoryలోని `render.yaml` serviceని `functions/` root నుంచి deploy చేస్తుంది. Build command `npm ci && npm run build`; start command `npm start`; health check `/ping`.
3. Service → **Environment**లో క్రింది values సెట్ చేయండి:

| Environment key | Value |
| --- | --- |
| `DATABASE_PROVIDER` | `firestore` |
| `AUTH_PROVIDER` | `firebase` |
| `STORAGE_PROVIDER` | `cloudinary` |
| `FIREBASE_PROJECT_ID` | `drivingschool-3fc49` |
| `FIREBASE_STORAGE_BUCKET` | `drivingschool-3fc49.firebasestorage.app` |
| `FIREBASE_SERVICE_ACCOUNT_BASE64` | కింద చూపిన PowerShell command output |
| `CLOUDINARY_CLOUD_NAME` | Cloudinary dashboardలోని Cloud name |
| `CLOUDINARY_API_KEY` | Cloudinary API Key |
| `CLOUDINARY_API_SECRET` | Cloudinary API Secret |
| `CORS_ORIGINS` | `https://drivingschool-3fc49.web.app,https://drivingschool-3fc49.firebaseapp.com` |
| `PUBLIC_SCHOOL_ID` | app/admin dataలో వాడుతున్న school document ID |
| `EMAIL_PROVIDER` | Brevo వాడితే `brevo` |
| `EMAIL_API_KEY` | Brevo API key |
| `EMAIL_FROM_EMAIL` | Brevoలో verify చేసిన sender email |
| `EMAIL_FROM_NAME` | `DrivePro Driving School` |
| `SMS_PROVIDER` | Twilio వాడితే `twilio` |
| `TWILIO_ACCOUNT_SID` | Twilio Account SID |
| `TWILIO_AUTH_TOKEN` | Twilio Auth Token |
| `TWILIO_FROM_NUMBER` | Twilio-enabled sender number, country codeతో |

Firebase service-account JSONను Base64 చేసి clipboardలోకి తీసుకోవడానికి Windows PowerShellలో:

```powershell
$serviceAccountBytes = [System.IO.File]::ReadAllBytes("C:\secure\drivepro-service-account.json")
[Convert]::ToBase64String($serviceAccountBytes) | Set-Clipboard
```

Clipboardలోని valueను Render `FIREBASE_SERVICE_ACCOUNT_BASE64`లో paste చేయండి. JSON contentను chat, GitHub, Flutter `--dart-define` లేదా public docsలో పెట్టవద్దు. Render environment save చేసిన తర్వాత deploy పూర్తయ్యే వరకు వేచి ఉండండి.

`PUBLIC_SCHOOL_ID` అనేది project ID కాదు. Admin records/claims ఉపయోగించే school ID ఇవ్వాలి. తెలియకపోతే ఇప్పటికే వాడుతున్న Firestore school document IDని project owner వద్ద/Firestore Consoleలో నిర్ధారించండి; ఊహించి value పెట్టవద్దు.

### Render deploy చెక్

Render ఇచ్చిన service URLని note చేసుకోండి; ఉదాహరణ `https://drivepro-api.onrender.com`.

```text
https://YOUR-RENDER-SERVICE.onrender.com/ping
https://YOUR-RENDER-SERVICE.onrender.com/health
```

`/ping`లో HTTP 200, `status: ok` రావాలి. `/health`లో HTTP 200, `ok: true`, `provider: firestore` రావాలి. `/ping` పని చేసి `/health` విఫలమైతే Firebase credentials/project, Firestore enablement, Render logs పరిశీలించండి.

## 4. Firebase rules deploy

Windows Terminal/PowerShellలో project rootకి వెళ్లి:

```powershell
cd C:\drivingschoolnew
npm install -g firebase-tools
firebase login
firebase use drivingschool-3fc49
firebase deploy --only firestore:rules,firestore:indexes,storage
```

Firebase Storage enable చేయకపోతే చివరి command Storage deploymentలో విఫలమవవచ్చు. Storage configure చేసిన తర్వాత మళ్లీ deploy చేయండి. అప్పటివరకు `firebase deploy --only firestore:rules,firestore:indexes` వాడండి.

## 5. Web build మరియు Firebase Hosting deploy

`API_BASE_URL`లో Render service URL మాత్రమే ఇవ్వండి; చివర `/` లేదా `/api` చేర్చవద్దు.

```powershell
cd C:\drivingschoolnew
flutter pub get
flutter analyze
flutter build web --release --dart-define=API_BASE_URL=https://YOUR-RENDER-SERVICE.onrender.com --dart-define=REQUIRE_API=true
firebase deploy --only hosting
```

Deploy అయిన site సాధారణంగా `https://drivingschool-3fc49.web.app`. Firebase Hosting → Channels/Hostingలో deploy URL తెరిచి login, admin data, image upload, public website పరిశీలించండి.

## 6. APK build

```powershell
cd C:\drivingschoolnew
flutter build apk --release --dart-define=API_BASE_URL=https://YOUR-RENDER-SERVICE.onrender.com --dart-define=REQUIRE_API=true
```

APK output:

```text
build\app\outputs\flutter-apk\app-release.apk
```

Build పూర్తయ్యాక file date/size verify చేయండి. `build` folderలో ముందే ఉన్న APKను తాజా buildగా అనుకోకండి. Play Store విడుదలకు release signing key configure చేయాలి; keystore/passwordలను Gitలో పెట్టకండి.

## 7. రేపు Render URL మారితే ఏమి చేయాలి

ఉదాహరణకు పాత URL `https://drivepro-api.onrender.com`, కొత్త URL `https://drivepro-api-new.onrender.com` అనుకుందాం.

1. కొత్త Render URLలో `/ping`, `/health` పనిచేస్తున్నాయో ముందుగా చూడండి.
2. Firebase Console → Hosting → మీ site settingsలో custom domain వాడితే, అది అలాగే ఉంచండి. Render URL మారిందని website domain మార్చాల్సిన అవసరం లేదు.
3. కొత్త Render service → Environmentలో `CORS_ORIGINS`లో మీ website origins ఉండాలి. Custom domain ఉంటే దాన్నీ comma-separated valueగా చేర్చండి. ఉదాహరణ:

```text
https://drivingschool-3fc49.web.app,https://drivingschool-3fc49.firebaseapp.com,https://www.example.co.uk
```

4. Flutter Webకి కొత్త `API_BASE_URL`తో మళ్లీ build చేసి Hostingకి మళ్లీ deploy చేయండి:

```powershell
cd C:\drivingschoolnew
flutter build web --release --dart-define=API_BASE_URL=https://drivepro-api-new.onrender.com --dart-define=REQUIRE_API=true
firebase deploy --only hosting
```

5. Android appలో API URL build సమయంలోనే చేర్చబడుతుంది. కొత్త APK build చేసి వినియోగదారులకు update ఇవ్వండి:

```powershell
flutter build apk --release --dart-define=API_BASE_URL=https://drivepro-api-new.onrender.com --dart-define=REQUIRE_API=true
```

6. Browser cache ఉంటే hard refresh చేయండి. Website DevTools Networkలో requests పాత Render URLకు వెళ్లడం లేదో చూడండి.

**ముఖ్యం:** Render environment variable మార్చడం మాత్రమే సరిపోదు. `API_BASE_URL` Flutter buildలో చేర్చబడుతుంది. కాబట్టి Web build చేసి Hostingకు మళ్లీ deploy చేయాలి; కొత్త APK కూడా build చేయాలి. పాత APK వాడుతున్నవారికి కొత్త APK update ఇవ్వకపోతే వారి app URL మారదు.

## 8. Logo, photos మరియు Cloudinary

- స్థానిక fallback logo `assets/logo.jpg`; ఇది Flutter assetsలో చేర్చబడింది.
- Public landing pageలో school settingsకు `logoUrl` ఉంటే ఆ image చూపిస్తుంది; URL లేకపోతే appలోని logo చూపిస్తుంది.
- Admin panelలో success story, profile photo upload చేయవచ్చు. Cloudinary upload కోసం Renderలో మూడు Cloudinary keys సరిగ్గా ఉండాలి.
- Firebase-hosted siteలో image URL HTTPSగా ఉండాలి. Cloudinary delivery URL, image format, access permissionలను browserలో పరీక్షించండి.
- Certificates/documents privateగానే ఉండాలి. Private object URLను public websiteలో లేదా email textలో పెట్టకండి; signed/authorized download flow వాడండి.
- Cloudinary account/provider మార్చితే పాత image URLs స్వయంగా migrate కావు. పాత assets కోసం విడిగా copy/migration చేయాలి.

## 9. Brevo email, Twilio SMS

Render Environmentలో Brevo senderను verify చేసి `EMAIL_*` values అమర్చండి. Twilio number, గమ్య దేశానికి SMS అనుమతి/configuration ఉన్నాయో నిర్ధారించి `TWILIO_*` values అమర్చండి. Test student accountతో registration, assignment, payment, course completion notifications పరీక్షించి Brevo/Twilio logs చూడండి. Provider key తప్పయితే appలో record ఏర్పడినా delivery విఫలం కావచ్చు; provider dashboard, Render logs పరిశీలించండి.

## 10. Admin ప్రారంభ setup

1. Firebase Authలో admin user సృష్టించండి.
2. Admin UIDకు trusted server-side Firebase custom claims అమర్చండి. `role=admin`, సరైన `schoolId` అవసరం. `functions/scripts/set-user-claims.mjs` వాడితే service account credentialsను secure environmentలో ఉంచండి; client-side Firestore fieldతో admin role ఇవ్వవద్దు.
3. Claims మార్చిన తర్వాత sign out/sign in చేసి token refresh చేయండి.
4. Admin screenలో school settings/logo, location, instructors, vehicles, course fees అమర్చండి.
5. Test accountsతో student registration, instructor assignment, payment balance, certificate issue/download, email/SMS, success story image పరీక్షించండి.

## 11. ప్రస్తుత పరిమితులు మరియు production నిర్ణయం

- మొదట **Firestore + Firebase Auth + Cloudinary** configuration వాడండి.
- PostgreSQL adapter ఉంది; కానీ అన్ని Flutter/admin/auth/backup flowsకు parity, live staging verification పూర్తయ్యాయని documentation నిర్ధారించదు. కొత్త PostgreSQL databaseకు మారే ముందు staging workflows పరీక్షించండి.
- `AUTH_PROVIDER=jwt`కు పూర్తి client login/refresh/logout flow నిర్ధారించబడలేదు. Firebase Authనే కొనసాగించండి.
- ప్రస్తుత Backup & Restore API database recordsకే. Cloudinary photos/documents/binary files independent backupలో లేవు. దీన్ని పూర్తి disaster-recovery backupగా భావించవద్దు.
- నిజమైన provider credentials లేకుండా live tests చేయలేం. Stagingలో role access, payment balance, booking, private certificate download, backups, notifications పరీక్షించిన తర్వాతే production traffic ఇవ్వండి.

ఈ guideకు సంబంధించిన code/config: `render.yaml`, `firebase.json`, `functions/.env.example`, `lib/core/config/provider_config.dart`.
