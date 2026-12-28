# DrivePro – Attendance V2 (Telugu)

## ఈ patch లో చేసిన మార్పులు

1. **Date selection:** Attendance పేజీలో తేదీ ఎంచుకోవచ్చు. Future date ఎంచుకోలేరు.
2. **Booked lessons only:** ఎంచుకున్న తేదీకి ఉన్న `lessons` records మాత్రమే చూపిస్తుంది. Cancelled lessons చూపించదు.
3. **Lesson start validation:** Booked lesson start time వచ్చిన తర్వాత మాత్రమే attendance mark చేయగలరు. Future lesson కు Mark buttons disabled.
4. **Instructor rights:** Instructor portal లో `Mark student attendance` shortcut ఇచ్చాం. Instructor తనకు assign అయిన lessons లోని student attendance మాత్రమే మొదటిసారి mark చేయగలడు. ఇప్పటికే attendance ఉంటే instructor మార్చలేడు.
5. **Admin rights:** Main Admin మరియు Location Admin తమ access scope లో student attendance, instructor attendance రెండూ mark చేయగలరు. Existing attendance ను edit/correct చేయగలరు.
6. **Separate records:** ప్రతి booked lesson కు student attendance `attendance/{lessonId}` లో, instructor attendance `attendance/{lessonId}__instructor` లో వేరువేరుగా save అవుతుంది.
7. **Audit fields:** `attendanceType`, `subjectUserId`, `subjectName`, `markedByUserId`, `markedByRole` save అవుతాయి.
8. **Reports:** Student attendance reports లో instructor attendance double count కాకుండా filter పెట్టాం. Student portal లో కూడా instructor attendance student attendance లెక్కలో కలవదు.
9. **Lesson identity/location:** కొత్తగా admin ద్వారా lesson book చేసినప్పుడు `studentUserId`, `instructorUserId` save అవుతాయి. Confirmed booking నుంచి సృష్టించే lesson కు `locationId` కూడా stamp అవుతుంది.
10. **Firestore security:** Instructor తనకు assign అయిన lesson student attendance మాత్రమే create చేయగలడు. Instructor saved attendance ను update/delete చేయలేడు. Admin మాత్రమే student/instructor attendance create/edit చేయగలడు; location admin తన location లో మాత్రమే.

## Firestore Rules deploy

Project root లో:

```bat
firebase deploy --only firestore:rules
```

## Flutter checks / build

```bat
flutter pub get
flutter analyze
flutter test
flutter build apk --release --split-per-abi
```

Web deployment అవసరమైతే:

```bat
flutter build web --release
firebase deploy --only hosting
```

## Manual test checklist

- Admin: గత తేదీ ఎంచుకోండి → ఆ తేదీ booked lesson list రావాలి.
- Admin: ఒక lesson లో Student Present/Absent mark చేయాలి → అదే lesson లో Instructor Present/Absent వేరుగా mark చేయాలి.
- Admin: existing student/instructor attendance edit చేయాలి.
- Instructor: portal లో Mark student attendance తెరవాలి → తనకు assigned lessons మాత్రమే రావాలి.
- Instructor: student attendance ఒక్కసారి mark చేయాలి; రెండోసారి edit చేయడానికి వీలు ఉండకూడదు.
- Instructor: ఇతర instructor lesson ID ను direct Firestore write ద్వారా mark చేయడానికి ప్రయత్నిస్తే rules deny చేయాలి.
- Future lesson మరియు Cancelled lesson కు attendance mark కాకూడదు.
- Student portal, reports లో instructor attendance student lesson count లో కలవకూడదు.
- Location Admin తన location lessons మాత్రమే చూడాలి/mark చేయాలి.

## ముఖ్య గమనిక

ఈ environment లో Flutter/Dart SDK మరియు Firebase CLI అందుబాటులో లేవు. అందువల్ల `flutter analyze`, `flutter test`, Firestore Rules compilation, Firebase deployment లేదా live Firestore testing ఇక్కడ run చేయలేదు. Source code మరియు ZIP integrity మాత్రమే తనిఖీ చేశాం. Deploy చేయడానికి ముందు పై checks run చేయండి.

పాత lesson documents లో `locationId` లేకపోతే Main Admin attendance mark చేయగలడు. Location Admin కు ఆ పాత lesson ఏ location దో Firestore లో నిర్ధారించలేనందున access ఇవ్వదు. అటువంటి legacy lesson records కు సరైన `locationId` ను admin migration ద్వారా add చేయాలి.
