# DrivePro – చేసిన మార్పులు

ఈ ప్యాచ్‌ను మీ ప్రస్తుత `C:\drivingschool` ప్రాజెక్ట్‌పై merge చేయడానికి సిద్ధం చేశాను. అసలు project logic‌ను పూర్తిగా rewrite చేయలేదు.

## చేసిన మార్పులు

1. **Auto SMS – Native Clear methods**
   - `MainActivity.kt`లో `clearLog`, `clearAllLog` MethodChannel handlers జోడించబడ్డాయి.
   - `CallAutoReply.kt`లో local phone log నుంచి selected/all records తొలగించే methods జోడించబడ్డాయి.
   - Flutterలో ఉన్న Clear Selected / Clear All / Delete Selected / Delete All buttons ఇప్పుడు native clear methods‌ను కనుగొంటాయి.
   - `android_native` templates కూడా synchronized చేశాను.

2. **Call Enquiries**
   - Checkbox ద్వారా multiple enquiries select చేయవచ్చు.
   - Clear Selected / Clear All records‌ను archive చేస్తాయి; Firestore నుంచి delete చేయవు.
   - Delete Selected / Delete All buttons Main Adminకే కనిపిస్తాయి; ఇవి permanent delete.
   - Location Admin query మరియు Firestore rules `locationId` ద్వారా వారి location‌కే పరిమితం.
   - Location Admin update చేయగల fields follow-up / archive metadata‌కే పరిమితం.
   - `firestore.indexes.json`లో location + received date index జోడించబడింది.

3. **School Settings – Logo / Banner upload**
   - URL paste చేయడంతో పాటు Windows Files / Android Gallery / Web file picker ద్వారా image ఎంచుకోవచ్చు.
   - Image Firebase Storageలో `school_assets/` pathలో upload అవుతుంది.
   - 5 MB పరిమితి; JPEG, PNG, WebP, GIF content types.
   - Upload అయిన URL previewలో కనిపిస్తుంది. `Save and publish` నొక్కిన తర్వాత Firestoreలో `school_settings/general`, `public_info/school`లో save అవుతుంది.
   - Storage rulesలో public image read, Main Admin మాత్రమే upload/update/delete.

4. **Attendance**
   - Excused status జోడించబడింది.
   - Instructor తనకు assigned అయిన lesson‌కే మొదటి attendance record create చేయగలడు.
   - Instructor పాత attendance record update/delete చేయలేడు.
   - Main Admin అన్ని locations; Location Admin తన locationలో మాత్రమే edit చేయగలడు.
   - Attendance `createdAt` update సమయంలో reset కాకుండా మార్చబడింది.
   - Instructor / Student attendance queries user UID ఆధారంగా scope చేయబడ్డాయి.
   - Student dashboardలో attended/total, attendance rate, Present/Late/Absent/Excused/Pending counts, recent attendance వివరాలు popupలో కనిపిస్తాయి.

5. **Lesson query scope**
   - Instructor lessons `instructorId` ఆధారంగా, Student lessons `studentUserId` ఆధారంగా query అవుతాయి.
   - Location Admin location filter కొనసాగుతుంది.

## మీ PCలో అమలు చేయాల్సినవి

PowerShell లేదా CMDలో:

```bat
cd C:\drivingschool
```

ఈ ZIPలోని files‌ను మీ ప్రాజెక్ట్‌లో అదే relative paths‌కు copy/merge చేసిన తర్వాత:

```bat
flutter pub get
flutter analyze
flutter test
```

Firebase rules, indexes, Storage rules deploy:

```bat
firebase deploy --only firestore,storage
```

Android APK:

```bat
flutter build apk --release --dart-define=USE_EMULATOR=false --dart-define=DEMO_MODE=false
```

APK path:

```text
build\app\outputs\flutter-apk\app-release.apk
```

Web:

```bat
flutter build web --release --dart-define=USE_EMULATOR=false --dart-define=DEMO_MODE=false
firebase deploy --only hosting
```

## ముఖ్యమైన గమనికలు

- Firebase Consoleలో **Storage enabled** అయి ఉండాలి. `firebase deploy --only storage`కు ముందు Firebase Storage bucket సృష్టించబడిందని నిర్ధారించండి.
- Call Enquiriesలో Location Adminకి కనిపించాలంటే ఆ recordలో సరైన `locationId` ఉండాలి. `locationId` లేని పాత/స్కూల్-వైడ్ records Location Adminకి కనిపించవు; Main Adminకి కనిపిస్తాయి.
- Clear అనేది archive/hide మాత్రమే. Delete అనేది permanent delete.
- ఈ runtimeలో Flutter/Dart/Firebase CLI లేవు. అందువల్ల `flutter analyze`, `flutter test`, APK build లేదా Firebase rules deployment ఇక్కడ execute చేయలేకపోయాను. మీ Windows PCలో పై commands నడిపి వచ్చిన మొదటి error‌ను పంపండి; దాన్ని ఆధారంగా తదుపరి సవరణ చేస్తాను.
