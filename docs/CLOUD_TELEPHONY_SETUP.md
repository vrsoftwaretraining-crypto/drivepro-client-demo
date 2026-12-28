# DrivePro Cloud Telephony + Normal SIM

The DrivePro Auto SMS page now supports one common UI for:

- Normal SIM / Office Android phone
- Exotel
- MyOperator
- Knowlarity
- Ozonetel
- Custom webhook providers

## Important architecture

The Flutter app never stores cloud-provider API keys.

Cloud flow:

Customer -> provider business number -> office/admin -> provider webhook -> `callWebhook` -> `call_enquiries` -> SMS API

Normal SIM flow remains the existing Android implementation.

## Firebase deployment

From `C:\drivingschool`:

```powershell
cd C:\drivingschool\functions
npm install
npm run build
cd ..
firebase deploy --only functions,firestore:rules
```

## Required Functions secrets

Existing generic secrets are used so the same webhook can work with multiple providers:

```powershell
firebase functions:secrets:set DRIVEPRO_CALL_WEBHOOK_SECRET
firebase functions:secrets:set DRIVEPRO_SMS_PROVIDER
firebase functions:secrets:set DRIVEPRO_SMS_API_URL
firebase functions:secrets:set DRIVEPRO_SMS_API_KEY
firebase functions:secrets:set DRIVEPRO_SMS_AUTH_HEADER
firebase functions:secrets:set DRIVEPRO_SMS_AUTH_PREFIX
firebase functions:secrets:set DRIVEPRO_SMS_HTTP_METHOD
firebase functions:secrets:set DRIVEPRO_SMS_CONTENT_TYPE
firebase functions:secrets:set DRIVEPRO_SMS_REQUEST_TEMPLATE_JSON
firebase functions:secrets:set DRIVEPRO_SMS_EXTRA_HEADERS_JSON
firebase functions:secrets:set DRIVEPRO_SMS_TEMPLATE
```

`DRIVEPRO_CALL_FIELD_MAP_JSON` and `DRIVEPRO_CALL_MISSED_STATUSES_JSON` remain optional provider-specific overrides.

## Exotel example

Exotel's current status callbacks can provide CallSid, Status, From/To, Direction, RecordingUrl and terminal duration/conversation duration. Exotel also provides an SMS API and requires DLT registration for Indian SMS.

Set the generic REST SMS adapter for Exotel, for example:

```text
DRIVEPRO_SMS_PROVIDER=exotel
DRIVEPRO_SMS_API_URL=https://api.in.exotel.com/v1/Accounts/<ACCOUNT_SID>/Sms/send
DRIVEPRO_SMS_AUTH_HEADER=Authorization
DRIVEPRO_SMS_AUTH_PREFIX=Basic
DRIVEPRO_SMS_API_KEY=<base64(API_KEY:API_TOKEN)>
DRIVEPRO_SMS_HTTP_METHOD=POST
DRIVEPRO_SMS_CONTENT_TYPE=application/x-www-form-urlencoded
DRIVEPRO_SMS_REQUEST_TEMPLATE_JSON={"From":"<APPROVED_SENDER>","To":"{phone}","Body":"{message}"}
```

Use the exact sender/template parameters approved for the client's Exotel/DLT account.

## MyOperator example

MyOperator Webhook v2 supports call events including `call.answered`, `call.end` and `call.summary`. The DrivePro webhook accepts the common fields and stores answered/missed calls in `call_enquiries`.

Configure the DrivePro webhook URL in MyOperator:

```text
https://asia-south1-<PROJECT_ID>.cloudfunctions.net/callWebhook
```

If the project has `DRIVEPRO_CALL_WEBHOOK_SECRET`, configure the provider to send it as a header/query parameter when supported.

## Provider selection in DrivePro

Admin -> Auto SMS & Cloud Telephony -> Provider.

Changing the provider does not change the Call Enquiries page.

For cloud providers, credentials remain in Firebase Functions secrets. The Firestore document `call_automation_settings/global` stores only non-secret operational settings such as provider name, business number, SMS enable/disable flags, templates and cooldown.

## Normal SIM

Choose `Normal SIM / Office Android Phone` and continue using the existing Android phone installation. The phone SIM sends the SMS, and local call logs sync to `call_enquiries`.

## Test checklist

1. Save Normal SIM settings and test from a second phone.
2. Make one missed call and one answered call.
3. Verify both rows appear in Call Enquiries.
4. Verify SMS status.
5. Switch to the selected cloud provider.
6. Configure its webhook and SMS credentials server-side.
7. Make one missed and one answered call.
8. Verify the same Call Enquiries page receives both.
9. Verify cooldown prevents duplicate SMS for the configured period.
