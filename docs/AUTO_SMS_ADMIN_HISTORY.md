# Auto SMS / Call History – Main School Admin

## Access
- School Settings and Auto SMS configuration are restricted to the main school admin (`role == admin`).
- Location admins cannot read or change school-wide Auto SMS or School Settings in Firestore.
- Auto SMS call history can be read by back-office admins, but permanent deletion is restricted to the main school admin.

## Call history actions
On the Android Normal SIM Auto SMS page:
- **Clear selected**: removes selected entries from the local school-phone Auto SMS history only. Firestore records remain.
- **Clear all**: removes all local phone history only. Firestore records remain.
- **Delete selected**: permanently deletes selected Auto SMS records from Firestore and removes them from the phone.
- **Delete all**: permanently deletes the Auto SMS phone-call records from Firestore and clears the local phone history.

The delete actions have confirmation dialogs.

## Firestore records
- Android phone-synced records use `source: phone_autoreply` and the document id `device_<localLogId>`.
- Cloud webhook records use `source: cloud_autoreply`.
- Web enquiry records are not treated as Auto SMS phone history.

## Security
`firestore.rules` enforces:
- `call_automation_settings`: main school admin only.
- `school_settings`: main school admin only.
- `call_enquiries` delete: main school admin only.
