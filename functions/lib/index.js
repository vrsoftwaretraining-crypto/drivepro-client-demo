"use strict";
// Developed by @Ramana Code Softwares
Object.defineProperty(exports, "__esModule", { value: true });
exports.notifyCertificateAvailable = exports.notifyCourseCompletion = exports.notifyPaymentReceived = exports.notifyInstructorRegistration = exports.notifyStudentRegistration = exports.api = exports.adminDeleteUser = exports.adminResetPassword = exports.expireBookingHolds = exports.confirmBookingPayment = exports.createSchoolAccount = exports.initializeAdminSchoolId = exports.submitBookingRequest = exports.getPublicCatalog = exports.callWebhook = void 0;
const node_crypto_1 = require("node:crypto");
const app_1 = require("firebase-admin/app");
const firestore_1 = require("firebase-admin/firestore");
const auth_1 = require("firebase-admin/auth");
const params_1 = require("firebase-functions/params");
const https_1 = require("firebase-functions/v2/https");
const scheduler_1 = require("firebase-functions/v2/scheduler");
const firestore_2 = require("firebase-functions/v2/firestore");
const firebase_functions_1 = require("firebase-functions");
const handler_1 = require("./api/handler");
(0, app_1.initializeApp)();
const db = (0, firestore_1.getFirestore)();
// Provider settings are secrets/configuration, not Flutter-side constants.
const webhookSecret = (0, params_1.defineSecret)("DRIVEPRO_CALL_WEBHOOK_SECRET");
const callProvider = (0, params_1.defineSecret)("DRIVEPRO_CALL_PROVIDER");
const callFieldMap = (0, params_1.defineSecret)("DRIVEPRO_CALL_FIELD_MAP_JSON");
const missedStatuses = (0, params_1.defineSecret)("DRIVEPRO_CALL_MISSED_STATUSES_JSON");
const smsProvider = (0, params_1.defineSecret)("DRIVEPRO_SMS_PROVIDER");
const smsApiUrl = (0, params_1.defineSecret)("DRIVEPRO_SMS_API_URL");
const smsApiKey = (0, params_1.defineSecret)("DRIVEPRO_SMS_API_KEY");
const smsAuthHeader = (0, params_1.defineSecret)("DRIVEPRO_SMS_AUTH_HEADER");
const smsAuthPrefix = (0, params_1.defineSecret)("DRIVEPRO_SMS_AUTH_PREFIX");
const smsHttpMethod = (0, params_1.defineSecret)("DRIVEPRO_SMS_HTTP_METHOD");
const smsContentType = (0, params_1.defineSecret)("DRIVEPRO_SMS_CONTENT_TYPE");
const smsRequestTemplate = (0, params_1.defineSecret)("DRIVEPRO_SMS_REQUEST_TEMPLATE_JSON");
const smsExtraHeaders = (0, params_1.defineSecret)("DRIVEPRO_SMS_EXTRA_HEADERS_JSON");
const smsTemplate = (0, params_1.defineSecret)("DRIVEPRO_SMS_TEMPLATE");
// Transactional notification providers. All credentials stay in Cloud Functions secrets.
const mailProvider = (0, params_1.defineSecret)("DRIVEPRO_MAIL_PROVIDER");
const mailApiKey = (0, params_1.defineSecret)("DRIVEPRO_MAIL_API_KEY");
const mailFromEmail = (0, params_1.defineSecret)("DRIVEPRO_MAIL_FROM_EMAIL");
const mailFromName = (0, params_1.defineSecret)("DRIVEPRO_MAIL_FROM_NAME");
const mailApiUrl = (0, params_1.defineSecret)("DRIVEPRO_MAIL_API_URL");
const twilioAccountSid = (0, params_1.defineSecret)("DRIVEPRO_TWILIO_ACCOUNT_SID");
const twilioAuthToken = (0, params_1.defineSecret)("DRIVEPRO_TWILIO_AUTH_TOKEN");
const twilioFromNumber = (0, params_1.defineSecret)("DRIVEPRO_TWILIO_FROM_NUMBER");
const smsEnabled = (0, params_1.defineSecret)("DRIVEPRO_SMS_ENABLED");
const emailEnabled = (0, params_1.defineSecret)("DRIVEPRO_EMAIL_ENABLED");
function firstString(...values) {
    for (const value of values) {
        if (typeof value === "string" && value.trim())
            return value.trim();
        if (typeof value === "number")
            return String(value);
    }
    return "";
}
function getPath(source, path) {
    return path.split(".").reduce((current, key) => {
        if (current && typeof current === "object") {
            return current[key];
        }
        return undefined;
    }, source);
}
function asRecord(value) {
    return value && typeof value === "object" && !Array.isArray(value)
        ? value
        : {};
}
function normalizePhone(value) {
    const digits = value.replace(/\D/g, "");
    if (value.trim().startsWith("+") && digits.length >= 10 && digits.length <= 15)
        return `+${digits}`;
    if (digits.length === 11 && digits.startsWith("0"))
        return `+44${digits.slice(1)}`;
    if (digits.length === 10 && digits.startsWith("7"))
        return `+44${digits}`;
    if (digits.length === 12 && digits.startsWith("44"))
        return `+${digits}`;
    return "";
}
function safeEqual(left, right) {
    if (!left || !right)
        return false;
    const a = (0, node_crypto_1.createHash)("sha256").update(left).digest();
    const b = (0, node_crypto_1.createHash)("sha256").update(right).digest();
    return (0, node_crypto_1.timingSafeEqual)(a, b);
}
function parseJsonSecret(raw, fallback) {
    if (!raw.trim() || raw.trim().toLowerCase() === "none")
        return fallback;
    return JSON.parse(raw);
}
function optionalSecret(raw, fallback) {
    return !raw.trim() || raw.trim().toLowerCase() === "none" ? fallback : raw.trim();
}
function readCallEvent(body) {
    const nested = asRecord(body.data ?? body.call ?? body.payload ?? body.event);
    const combined = { ...body, ...nested };
    const mapping = parseJsonSecret(callFieldMap.value(), {});
    const mapped = (key, aliases) => {
        const mappedPath = mapping[key];
        if (mappedPath) {
            const value = getPath(body, mappedPath);
            if (value !== undefined && value !== null)
                return firstString(value);
        }
        return firstString(...aliases.map((alias) => getPath(combined, alias)));
    };
    const rawPhone = mapped("phone", [
        "from", "From", "caller", "caller_number", "from_number", "customer_number",
        "phone", "phoneNumber", "source", "msisdn", "customer.phone", "customer_identifier", "payload.customer_identifier",
    ]);
    const rawDuration = firstString(getPath(combined, mapping.duration ?? "duration"), getPath(combined, "Duration"), getPath(combined, "conversation_duration"), getPath(combined, "ConversationDuration"), getPath(combined, "payload.duration"));
    const durationSeconds = Number(rawDuration) || 0;
    return {
        phoneNumber: normalizePhone(rawPhone),
        callId: mapped("callId", ["call_id", "callId", "CallSid", "id", "uuid", "sid", "call.uuid", "payload.id", "session_id"]),
        status: mapped("status", ["status", "Status", "call_status", "disposition", "event", "event_type", "payload.status", "payload.event_type"]).toLowerCase(),
        answered: getPath(combined, mapping.answered ?? "answered"),
        direction: mapped("direction", ["direction", "Direction", "call_direction"]) || "inbound",
        durationSeconds,
        recordingUrl: mapped("recordingUrl", ["recording_url", "recordingUrl", "RecordingUrl", "recording_filename", "payload.recording_filename"]),
        agentName: mapped("agentName", ["agent.name", "agentName", "agent_name", "payload.agent.name", "payload.agent_name"]),
    };
}
function isAnsweredCall(status, answered) {
    const normalized = status.toLowerCase().replace(/[\s_-]/g, "");
    const answeredText = firstString(answered).toLowerCase();
    if (answered === true || answered === 1 || answeredText === "true" || answeredText === "1") {
        return true;
    }
    return ["answered", "connected", "completed", "talked", "callanswered"].includes(normalized);
}
function isMissedCall(status, answered, configuredStatuses) {
    if (isAnsweredCall(status, answered))
        return false;
    const normalized = status.toLowerCase().replace(/[\s_-]/g, "");
    const answeredText = firstString(answered).toLowerCase();
    const explicitlyNotAnswered = answered === undefined || answered === null
        || answered === false || answered === 0
        || answeredText === "" || answeredText === "false" || answeredText === "0";
    if (!explicitlyNotAnswered)
        return false;
    const defaults = [
        "missed", "missedcall", "noanswer", "unanswered", "busy", "failed",
        "notanswered", "cancelled", "canceled", "timeout", "ringtimeout",
        "callerhangup", "abandoned",
    ];
    const allowed = configuredStatuses.length ? configuredStatuses : defaults;
    return allowed.map((value) => value.toLowerCase().replace(/[\s_-]/g, ""))
        .includes(normalized);
}
function replaceTokens(value, tokens) {
    if (typeof value === "string") {
        return value.replace(/\{(phone|message|schoolName|callId|apiKey)\}/g, (match, key) => tokens[key] ?? match);
    }
    if (Array.isArray(value))
        return value.map((item) => replaceTokens(item, tokens));
    if (value && typeof value === "object") {
        return Object.fromEntries(Object.entries(value)
            .map(([key, item]) => [key, replaceTokens(item, tokens)]));
    }
    return value;
}
/**
 * Generic REST adapter. Configure URL, auth header, content type and JSON body
 * template as secrets. Providers requiring HMAC signing, OAuth refresh, custom
 * multipart payloads or non-REST protocols need a small dedicated adapter.
 */
class GenericRestSmsAdapter {
    async send(input) {
        const url = smsApiUrl.value().trim();
        if (!url)
            throw new Error("DRIVEPRO_SMS_API_URL is not configured");
        if (!url.startsWith("https://"))
            throw new Error("SMS API URL must use HTTPS");
        const method = optionalSecret(smsHttpMethod.value(), "POST").toUpperCase();
        const contentType = optionalSecret(smsContentType.value(), "application/json");
        const authHeader = optionalSecret(smsAuthHeader.value(), "Authorization");
        const authPrefix = optionalSecret(smsAuthPrefix.value(), "");
        const rawExtraHeaders = parseJsonSecret(smsExtraHeaders.value(), {});
        const extraHeaders = Object.fromEntries(Object.entries(rawExtraHeaders).map(([key, value]) => [
            key, value.replaceAll("{apiKey}", smsApiKey.value()),
        ]));
        const template = parseJsonSecret(smsRequestTemplate.value(), { to: "{phone}", message: "{message}" });
        const payload = replaceTokens(template, {
            phone: input.phone,
            message: input.message,
            schoolName: "DrivePro Driving School",
            callId: input.callId,
            apiKey: smsApiKey.value(),
        });
        const headers = {
            Accept: "application/json",
            ...extraHeaders,
        };
        if (smsApiKey.value() && smsApiKey.value() !== "none") {
            headers[authHeader] = `${authPrefix}${smsApiKey.value()}`;
        }
        let requestUrl = url;
        let body;
        if (method === "GET") {
            const query = new URLSearchParams();
            for (const [key, value] of Object.entries(payload)) {
                query.set(key, typeof value === "string" ? value : JSON.stringify(value));
            }
            requestUrl += `${requestUrl.includes("?") ? "&" : "?"}${query.toString()}`;
        }
        else if (contentType.includes("application/x-www-form-urlencoded")) {
            headers["Content-Type"] = contentType;
            const form = new URLSearchParams();
            for (const [key, value] of Object.entries(payload)) {
                form.set(key, typeof value === "string" ? value : JSON.stringify(value));
            }
            body = form.toString();
        }
        else {
            headers["Content-Type"] = contentType;
            body = JSON.stringify(payload);
        }
        const response = await fetch(requestUrl, { method, headers, body });
        const responseText = await response.text();
        if (!response.ok) {
            throw new Error(`SMS API HTTP ${response.status}: ${responseText.slice(0, 500)}`);
        }
        return responseText.slice(0, 1500);
    }
}
function createSmsAdapter(_providerName) {
    // Provider name is metadata. Any provider with a configurable HTTP REST API
    // uses this adapter; providers with custom signing/protocols can get a new class.
    return new GenericRestSmsAdapter();
}
exports.callWebhook = (0, https_1.onRequest)({
    region: "asia-south1",
    secrets: [
        webhookSecret, callProvider, callFieldMap, missedStatuses, smsProvider, smsApiUrl, smsApiKey,
        smsAuthHeader, smsAuthPrefix, smsHttpMethod, smsContentType,
        smsRequestTemplate, smsExtraHeaders, smsTemplate,
    ],
    cors: false,
    maxInstances: 5,
}, async (req, res) => {
    if (req.method !== "POST") {
        res.status(405).send("POST required");
        return;
    }
    // MyOperator webhooks can be configured without inbound authentication;
    // Exotel and custom providers can use the DrivePro secret header/query.
    // If a secret is configured, enforce it. If it is not configured, the
    // endpoint remains usable for providers whose webhook setup has no auth.
    const configuredWebhookSecret = webhookSecret.value().trim();
    if (configuredWebhookSecret) {
        const providedSecret = firstString(req.get("x-drivepro-webhook-secret"), req.get("authorization")?.replace(/^Bearer\s+/i, ""), req.query.secret, asRecord(req.body).secret);
        if (!safeEqual(providedSecret, configuredWebhookSecret)) {
            res.status(401).send("Unauthorized");
            return;
        }
    }
    const body = asRecord(req.body);
    const event = readCallEvent(body);
    if (!event.phoneNumber || !event.callId) {
        res.status(400).json({ error: "Valid caller phone and unique call ID are required" });
        return;
    }
    if (event.direction && !event.direction.toLowerCase().startsWith("inbound")) {
        res.status(200).json({ ok: true, ignored: true, reason: "outbound call" });
        return;
    }
    const configuredStatuses = parseJsonSecret(missedStatuses.value(), []);
    const answered = isAnsweredCall(event.status, event.answered) || event.durationSeconds > 0;
    const missed = isMissedCall(event.status, event.answered, configuredStatuses);
    if (!answered && !missed) {
        res.status(200).json({ ok: true, ignored: true, reason: "unsupported call state" });
        return;
    }
    const store = await (0, handler_1.getDatabaseProvider)();
    const settings = await store.get('call_automation_settings', 'global') ?? {};
    const provider = firstString(settings.provider, callProvider.value()) || "custom";
    const enabled = settings.enabled !== false;
    const sendMissed = settings.sendMissed !== false;
    const sendAnswered = settings.sendAnswered !== false;
    const cooldownMinutes = Math.max(0, Number(settings.cooldownMinutes ?? 30));
    const schoolName = firstString(settings.schoolName) || "DrivePro Driving School";
    if (!enabled) {
        res.status(200).json({ ok: true, ignored: true, reason: "auto SMS disabled" });
        return;
    }
    if (missed && !sendMissed) {
        res.status(200).json({ ok: true, ignored: true, reason: "missed-call SMS disabled" });
        return;
    }
    if (answered && !sendAnswered) {
        res.status(200).json({ ok: true, ignored: true, reason: "answered-call SMS disabled" });
        return;
    }
    const recent = await store.list('call_enquiries', { limit: 500 });
    if (cooldownMinutes > 0) {
        const cutoff = Date.now() - cooldownMinutes * 60 * 1000;
        const hasRecentSms = recent.some((row) => {
            const value = row.data;
            const createdAt = Date.parse(String(value.createdAt || value.receivedAt || ''));
            const smsStatus = firstString(value.smsStatus).toLowerCase();
            return String(value.phoneNumber || '') === event.phoneNumber && Number.isFinite(createdAt) && createdAt >= cutoff &&
                ["submitted", "sent", "sending"].includes(smsStatus);
        });
        if (hasRecentSms) {
            res.status(200).json({ ok: true, ignored: true, reason: "cooldown" });
            return;
        }
    }
    const enquiryId = (0, node_crypto_1.createHash)("sha256").update(`${provider}:${event.callId}`).digest("hex");
    const existing = await store.get('call_enquiries', enquiryId);
    if (existing) {
        res.status(200).json({ ok: true, duplicate: true });
        return;
    }
    await store.create('call_enquiries', {
        schoolId: String(settings.schoolId || process.env.PUBLIC_SCHOOL_ID || ''),
        source: 'cloud_autoreply', provider, providerCallId: event.callId, phoneNumber: event.phoneNumber,
        callStatus: answered ? 'answered' : 'missed', rawStatus: event.status, direction: event.direction,
        durationSeconds: event.durationSeconds, recordingUrl: event.recordingUrl || null, agentName: event.agentName || null,
        receivedAt: new Date().toISOString(), smsProvider: smsProvider.value() || provider, smsStatus: 'sending',
        followUpStatus: 'pending', followUpNotes: '', createdAt: new Date().toISOString(), updatedAt: new Date().toISOString(),
    }, enquiryId);
    try {
        const templateKey = answered ? "answeredTemplate" : "missedTemplate";
        const fallbackTemplate = answered
            ? "Thank you for calling {schoolName}. We will get back to you soon."
            : "Sorry we missed your call to {schoolName}. We will call you back shortly.";
        const configuredTemplate = firstString(settings[templateKey]);
        const message = (configuredTemplate || fallbackTemplate)
            .replaceAll("{schoolName}", schoolName)
            .replaceAll("{school}", schoolName);
        // Normal SIM mode is handled by the existing Android receiver/SMS path.
        // Cloud providers use the server-side REST adapter configured through
        // Firebase Functions secrets.
        if (provider === "normal_sim") {
            await store.update('call_enquiries', enquiryId, { smsStatus: 'not_applicable', updatedAt: new Date().toISOString() });
            res.status(200).json({ ok: true, smsStatus: "not_applicable" });
            return;
        }
        const adapter = createSmsAdapter(smsProvider.value() || provider);
        const providerResponse = await adapter.send({
            phone: event.phoneNumber,
            message,
            callId: event.callId,
        });
        await store.update('call_enquiries', enquiryId, { smsStatus: 'submitted', smsProviderResponse: providerResponse, smsSubmittedAt: new Date().toISOString(), updatedAt: new Date().toISOString() });
        res.status(200).json({ ok: true, smsStatus: "submitted" });
    }
    catch (error) {
        firebase_functions_1.logger.error("Call SMS submission failed", error);
        await store.update('call_enquiries', enquiryId, { smsStatus: 'failed', smsError: error instanceof Error ? error.message : 'Unknown error', updatedAt: new Date().toISOString() });
        // Keep the enquiry record. Admin can inspect the failure; avoid blind retries.
        res.status(200).json({ ok: true, smsStatus: "failed" });
    }
});
function requireAdmin(request) {
    const uid = request.auth?.uid;
    if (!uid)
        throw new https_1.HttpsError("unauthenticated", "Sign in is required.");
    // Read the authoritative Firestore role on every privileged operation.
    return uid;
}
async function assertAdmin(uid) {
    const snapshot = await db.collection("users").doc(uid).get();
    const profile = snapshot.data();
    if (!snapshot.exists || profile?.active !== true || profile?.role !== "admin") {
        throw new https_1.HttpsError("permission-denied", "Administrator access is required.");
    }
}
function requiredText(value, label, max = 160) {
    const text = typeof value === "string" ? value.trim() : "";
    if (!text || text.length > max) {
        throw new https_1.HttpsError("invalid-argument", `${label} is required (maximum ${max} characters).`);
    }
    return text;
}
function safeDocId(value) {
    return (0, node_crypto_1.createHash)("sha256").update(value).digest("hex");
}
function parseClockMinutes(value) {
    const match = value.trim().match(/^(\d{1,2}):(\d{2})\s*(AM|PM)?$/i);
    if (!match)
        return null;
    let hour = Number(match[1]);
    const minute = Number(match[2]);
    const meridiem = (match[3] ?? "").toUpperCase();
    if (hour > 23 || minute > 59)
        return null;
    if (meridiem) {
        if (hour < 1 || hour > 12)
            return null;
        hour = hour % 12 + (meridiem === "PM" ? 12 : 0);
    }
    return hour * 60 + minute;
}
function isWithinWorkingHours(startAt, durationMinutes, rawHours) {
    if (!rawHours.trim())
        return true;
    const parts = rawHours.split(/\s*-\s*/);
    if (parts.length !== 2)
        return true; // Unrecognised format is treated as not configured.
    const start = parseClockMinutes(parts[0]);
    const end = parseClockMinutes(parts[1]);
    if (start === null || end === null)
        return true;
    const indiaTime = new Date(startAt.getTime() + 330 * 60 * 1000);
    const minuteOfDay = indiaTime.getUTCHours() * 60 + indiaTime.getUTCMinutes();
    return minuteOfDay >= start && minuteOfDay + durationMinutes <= end;
}
/**
 * Returns only safe public catalogue fields. Instructor phone, email and
 * licence details are deliberately omitted from this unauthenticated response.
 */
exports.getPublicCatalog = (0, https_1.onCall)({ region: "asia-south1", maxInstances: 10 }, async () => {
    const [vehiclesSnap, instructorsSnap, slotsSnap, lessonsSnap] = await Promise.all([
        db.collection("vehicles").where("active", "==", true).limit(100).get(),
        db.collection("instructors").where("active", "==", true).limit(100).get(),
        db.collection("booking_slots").where("status", "in", ["held", "booked"]).limit(300).get(),
        db.collection("lessons").where("startAt", ">=", firestore_1.Timestamp.now()).limit(300).get(),
    ]);
    const vehicles = vehiclesSnap.docs.map((doc) => {
        const value = doc.data();
        return {
            id: doc.id,
            registrationNumber: firstString(value.registrationNumber),
            makeModel: firstString(value.makeModel),
            transmission: firstString(value.transmission),
            fuelType: firstString(value.fuelType),
            photoUrl: firstString(value.photoUrl),
        };
    });
    const instructors = instructorsSnap.docs.map((doc) => {
        const value = doc.data();
        return {
            id: doc.id,
            name: firstString(value.name),
            assignedVehicleId: firstString(value.assignedVehicleId),
            photoUrl: firstString(value.photoUrl),
            bio: firstString(value.bio),
            workingDays: Array.isArray(value.workingDays) ? value.workingDays : [],
            workingHours: firstString(value.workingHours),
        };
    });
    const slots = slotsSnap.docs.map((doc) => {
        const value = doc.data();
        const startAt = value.startAt;
        return {
            instructorId: firstString(value.instructorId),
            vehicleId: firstString(value.vehicleId),
            startAt: startAt?.toDate().toISOString() ?? "",
            status: value.status === "booked" ? "booked" : "held",
        };
    }).filter((slot) => slot.startAt);
    for (const doc of lessonsSnap.docs) {
        const value = doc.data();
        const startAt = value.startAt;
        if (startAt) {
            slots.push({
                instructorId: firstString(value.instructorId),
                vehicleId: firstString(value.vehicleId),
                startAt: startAt.toDate().toISOString(),
                status: "booked",
            });
        }
    }
    return { vehicles, instructors, slots };
});
/**
 * Public booking request. A single deterministic slot document is transactionally
 * held for 15 minutes, preventing concurrent requests from double-booking it.
 * No student login is needed to submit this request.
 */
exports.submitBookingRequest = (0, https_1.onCall)({ region: "asia-south1", maxInstances: 10 }, async (request) => {
    const data = asRecord(request.data);
    const name = requiredText(data.name, "Name", 100);
    const phone = requiredText(data.phone, "Phone", 20);
    const phoneDigits = phone.replace(/\D/g, "");
    if (phoneDigits.length < 10 || phoneDigits.length > 13) {
        throw new https_1.HttpsError("invalid-argument", "Enter a valid mobile number.");
    }
    const email = firstString(data.email).toLowerCase();
    const vehicleId = requiredText(data.vehicleId, "Vehicle");
    const instructorId = requiredText(data.instructorId, "Instructor");
    const slotStart = new Date(requiredText(data.startAt, "Lesson date and time", 50));
    const durationMinutes = Number(data.durationMinutes ?? 60);
    const course = firstString(data.course) || "Driving course";
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
        throw new https_1.HttpsError("invalid-argument", "A valid email address is required.");
    }
    if (Number.isNaN(slotStart.getTime()) || slotStart.getTime() <= Date.now()) {
        throw new https_1.HttpsError("invalid-argument", "Choose a future date and time.");
    }
    if (![30, 45, 60, 90, 120].includes(durationMinutes)) {
        throw new https_1.HttpsError("invalid-argument", "Unsupported lesson duration.");
    }
    const [vehicleSnap, instructorSnap] = await Promise.all([
        db.collection("vehicles").doc(vehicleId).get(),
        db.collection("instructors").doc(instructorId).get(),
    ]);
    if (!vehicleSnap.exists || vehicleSnap.data()?.active !== true) {
        throw new https_1.HttpsError("failed-precondition", "Selected vehicle is not available.");
    }
    if (!instructorSnap.exists || instructorSnap.data()?.active !== true) {
        throw new https_1.HttpsError("failed-precondition", "Selected instructor is not available.");
    }
    const vehicle = vehicleSnap.data();
    const instructor = instructorSnap.data();
    const assignedVehicleId = firstString(instructor.assignedVehicleId);
    if (assignedVehicleId && assignedVehicleId !== vehicleId) {
        throw new https_1.HttpsError("failed-precondition", "This instructor is not assigned to the selected vehicle.");
    }
    const workingDays = Array.isArray(instructor.workingDays)
        ? instructor.workingDays.map((day) => String(day).toLowerCase())
        : [];
    if (workingDays.length) {
        const indiaTime = new Date(slotStart.getTime() + 330 * 60 * 1000);
        const dayName = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"][indiaTime.getUTCDay()];
        const shortDay = dayName.slice(0, 3);
        if (!workingDays.some((day) => day === dayName || day === shortDay)) {
            throw new https_1.HttpsError("failed-precondition", "The instructor does not work on the selected day.");
        }
    }
    if (!isWithinWorkingHours(slotStart, durationMinutes, firstString(instructor.workingHours))) {
        throw new https_1.HttpsError("failed-precondition", "The selected time is outside the instructor's working hours.");
    }
    const slotKey = safeDocId([
        instructorId, vehicleId, slotStart.toISOString(), durationMinutes,
    ].join("|"));
    const slotRef = db.collection("booking_slots").doc(slotKey);
    const enquiryRef = db.collection("booking_requests").doc();
    const rateRef = db.collection("booking_rate_limits").doc(safeDocId(email));
    await db.runTransaction(async (transaction) => {
        const [slotSnap, instructorSlots, vehicleSlots, scheduledLessons, rateSnap] = await Promise.all([
            transaction.get(slotRef),
            transaction.get(db.collection("booking_slots")
                .where("instructorId", "==", instructorId)),
            transaction.get(db.collection("booking_slots")
                .where("vehicleId", "==", vehicleId)),
            transaction.get(db.collection("lessons")
                .where("startAt", ">=", firestore_1.Timestamp.fromMillis(slotStart.getTime() - 2 * 60 * 60 * 1000))
                .where("startAt", "<=", firestore_1.Timestamp.fromMillis(slotStart.getTime() + 2 * 60 * 60 * 1000))),
            transaction.get(rateRef),
        ]);
        const rate = rateSnap.data();
        const windowStart = rate?.windowStart;
        const withinHour = Boolean(windowStart && Date.now() - windowStart.toMillis() < 60 * 60 * 1000);
        const count = withinHour ? Number(rate?.count ?? 0) : 0;
        if (count >= 3) {
            throw new https_1.HttpsError("resource-exhausted", "Too many requests from this email. Please try again later.");
        }
        const slot = slotSnap.data();
        if (slotSnap.exists) {
            const expiry = slot?.holdExpiresAt;
            const expired = slot?.status === "held" && expiry && expiry.toMillis() <= Date.now();
            if (!expired && (slot?.status === "booked" || slot?.status === "held")) {
                throw new https_1.HttpsError("already-exists", "This time slot is no longer available. Please choose another.");
            }
        }
        const requestedEnd = slotStart.getTime() + durationMinutes * 60 * 1000;
        const overlaps = (item) => {
            const start = item.startAt;
            if (!start)
                return false;
            const end = start.toMillis() + Number(item.durationMinutes ?? 60) * 60 * 1000;
            return slotStart.getTime() < end && start.toMillis() < requestedEnd;
        };
        const conflicts = [...instructorSlots.docs, ...vehicleSlots.docs]
            .filter((doc) => doc.id !== slotKey)
            .some((doc) => {
            const item = doc.data();
            if (item.status !== "held" && item.status !== "booked")
                return false;
            const expiry = item.holdExpiresAt;
            if (item.status === "held" && expiry && expiry.toMillis() <= Date.now())
                return false;
            return overlaps(item);
        });
        const lessonConflict = scheduledLessons.docs.some((doc) => {
            const item = doc.data();
            if (item.status === "cancelled" || item.status === "completed")
                return false;
            return (item.instructorId === instructorId || item.vehicleId === vehicleId)
                && overlaps(item);
        });
        if (conflicts || lessonConflict) {
            throw new https_1.HttpsError("already-exists", "The instructor or vehicle is already occupied during this time.");
        }
        const holdExpiresAt = firestore_1.Timestamp.fromMillis(Date.now() + 15 * 60 * 1000);
        transaction.set(slotRef, {
            instructorId,
            instructorName: firstString(instructor.name),
            vehicleId,
            vehicleRegistration: firstString(vehicle.registrationNumber),
            startAt: firestore_1.Timestamp.fromDate(slotStart),
            durationMinutes,
            status: "held",
            holdExpiresAt,
            bookingRequestId: enquiryRef.id,
            updatedAt: firestore_1.FieldValue.serverTimestamp(),
        });
        transaction.set(rateRef, {
            count: count + 1,
            windowStart: withinHour ? windowStart : firestore_1.Timestamp.now(),
            updatedAt: firestore_1.FieldValue.serverTimestamp(),
        });
        transaction.create(enquiryRef, {
            name,
            phone,
            email,
            course,
            instructorId,
            instructorName: firstString(instructor.name),
            vehicleId,
            vehicleRegistration: firstString(vehicle.registrationNumber),
            slotId: slotKey,
            startAt: firestore_1.Timestamp.fromDate(slotStart),
            durationMinutes,
            status: "pending_admin_contact",
            paymentStatus: "unpaid",
            holdExpiresAt,
            createdAt: firestore_1.FieldValue.serverTimestamp(),
            updatedAt: firestore_1.FieldValue.serverTimestamp(),
        });
    });
    return {
        ok: true,
        requestId: enquiryRef.id,
        holdExpiresAt: new Date(Date.now() + 15 * 60 * 1000).toISOString(),
        message: "Request received. The selected slot is temporarily held for 15 minutes. The school will contact you to confirm fees and payment.",
    };
});
/**
 * Admin-only account provisioning. Auth user creation is server-side so the
 * current administrator session is never replaced. Student accounts remain
 * inactive until payment confirmation; instructors are active immediately.
 */
/**
 * One-time Admin school ID initialization.
 * Run while signed in as the active administrator.
 * Existing Firebase custom claims are preserved.
 */
exports.initializeAdminSchoolId = (0, https_1.onCall)({ region: "asia-south1", maxInstances: 2 }, async (request) => {
    const uid = requireAdmin(request);
    await assertAdmin(uid);
    const schoolId = "mentor-driving-london";
    const adminRef = db.collection("users").doc(uid);
    const [adminSnap, publicSchoolSnap, authUser] = await Promise.all([
        adminRef.get(),
        db.collection("public_info").doc("school").get(),
        (0, auth_1.getAuth)().getUser(uid),
    ]);
    if (!adminSnap.exists) {
        throw new https_1.HttpsError("not-found", "Admin profile not found.");
    }
    const currentSchoolId = firstString(adminSnap.data()?.schoolId, adminSnap.data()?.school_id);
    if (currentSchoolId && currentSchoolId !== schoolId) {
        throw new https_1.HttpsError("failed-precondition", "Admin profile already has a different school ID.");
    }
    if (firstString(publicSchoolSnap.data()?.schoolId) !== schoolId) {
        throw new https_1.HttpsError("failed-precondition", "Public school ID does not match the configured school ID.");
    }
    const existingClaims = authUser.customClaims || {};
    if (existingClaims.role && existingClaims.role !== "admin") {
        throw new https_1.HttpsError("permission-denied", "Firebase account role is not admin.");
    }
    await (0, auth_1.getAuth)().setCustomUserClaims(uid, {
        ...existingClaims,
        role: "admin",
        schoolId,
    });
    await adminRef.update({
        schoolId,
        updatedAt: firestore_1.FieldValue.serverTimestamp(),
    });
    firebase_functions_1.logger.info("Admin school ID initialized", { uid, schoolId });
    return {
        success: true,
        message: "Admin school ID initialized successfully.",
        schoolId,
    };
});
exports.createSchoolAccount = (0, https_1.onCall)({ region: "asia-south1", maxInstances: 5 }, async (request) => {
    const uid = requireAdmin(request);
    await assertAdmin(uid);
    const data = asRecord(request.data);
    const name = requiredText(data.name, "Name", 100);
    const email = requiredText(data.email, "Email", 254).toLowerCase();
    const phone = requiredText(data.phone, "Phone", 20);
    const role = firstString(data.role);
    const totalFee = Number(data.totalFee ?? 0);
    if (role === "student" && (!Number.isFinite(totalFee) || totalFee <= 0)) {
        throw new https_1.HttpsError("invalid-argument", "A valid total course fee is required for a student.");
    }
    if (!["student", "instructor"].includes(role)) {
        throw new https_1.HttpsError("invalid-argument", "Role must be student or instructor.");
    }
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
        throw new https_1.HttpsError("invalid-argument", "Enter a valid email address.");
    }
    const authUser = await (0, auth_1.getAuth)().createUser({
        email,
        displayName: name,
        emailVerified: false,
        disabled: false,
        password: `${(0, node_crypto_1.randomBytes)(32).toString("base64url")}A!9`,
    }).catch((error) => {
        firebase_functions_1.logger.error("Could not create DrivePro account", error);
        throw new https_1.HttpsError("already-exists", "An account may already exist for this email.");
    });
    const adminProfileSnap = await db.collection("users").doc(uid).get();
    const schoolId = firstString(adminProfileSnap.data()?.schoolId, adminProfileSnap.data()?.school_id);
    const profile = {
        uid: authUser.uid,
        name,
        email,
        phone,
        role,
        schoolId,
        active: role === "instructor",
        paymentStatus: role === "instructor" ? "not_required" : "pending",
        createdAt: firestore_1.FieldValue.serverTimestamp(),
        updatedAt: firestore_1.FieldValue.serverTimestamp(),
    };
    try {
        await (0, auth_1.getAuth)().setCustomUserClaims(authUser.uid, { role, schoolId });
        await db.collection("users").doc(authUser.uid).set(profile);
        if (role === "student") {
            const bookingRequestId = firstString(data.bookingRequestId);
            const requestSnap = bookingRequestId
                ? await db.collection("booking_requests").doc(bookingRequestId).get()
                : null;
            const requestData = requestSnap?.data();
            await db.collection("students").doc(authUser.uid).set({
                userId: authUser.uid,
                schoolId,
                name,
                phone,
                email,
                course: firstString(data.course) || firstString(requestData?.course) || "Driving course",
                totalFee,
                paidFee: 0,
                active: false,
                bookingRequestId: bookingRequestId || null,
                assignedInstructorId: firstString(requestData?.instructorId),
                assignedInstructorName: firstString(requestData?.instructorName),
                assignedVehicleId: firstString(requestData?.vehicleId),
                assignedVehicleRegistration: firstString(requestData?.vehicleRegistration),
                createdAt: firestore_1.FieldValue.serverTimestamp(),
                updatedAt: firestore_1.FieldValue.serverTimestamp(),
            });
            if (bookingRequestId && requestSnap?.exists) {
                await db.collection("booking_requests").doc(bookingRequestId).update({
                    studentUserId: authUser.uid,
                    status: "registration_created_pending_payment",
                    updatedAt: firestore_1.FieldValue.serverTimestamp(),
                });
            }
        }
        else {
            await db.collection("instructors").doc(authUser.uid).set({
                name,
                phone,
                email,
                active: true,
                userId: authUser.uid,
                schoolId,
                assignedVehicleId: firstString(data.assignedVehicleId),
                workingDays: Array.isArray(data.workingDays) ? data.workingDays : [],
                workingHours: firstString(data.workingHours),
                createdAt: firestore_1.FieldValue.serverTimestamp(),
                updatedAt: firestore_1.FieldValue.serverTimestamp(),
            }, { merge: true });
        }
        const passwordSetupLink = await (0, auth_1.getAuth)().generatePasswordResetLink(email);
        return { uid: authUser.uid, role, passwordSetupLink, active: role === "instructor" };
    }
    catch (error) {
        await (0, auth_1.getAuth)().deleteUser(authUser.uid).catch((cleanupError) => {
            firebase_functions_1.logger.error("Failed to roll back newly created Auth user", cleanupError);
        });
        await Promise.all([
            db.collection("users").doc(authUser.uid).delete().catch(() => undefined),
            db.collection("students").doc(authUser.uid).delete().catch(() => undefined),
            db.collection("instructors").doc(authUser.uid).delete().catch(() => undefined),
        ]);
        throw new https_1.HttpsError("internal", "Account setup failed. No active account was created.");
    }
});
/** Admin confirms received payment; only then activate registration and book slot. */
exports.confirmBookingPayment = (0, https_1.onCall)({ region: "asia-south1", maxInstances: 5 }, async (request) => {
    const uid = requireAdmin(request);
    await assertAdmin(uid);
    const data = asRecord(request.data);
    const requestId = requiredText(data.requestId, "Booking request ID");
    const amount = Number(data.amount);
    if (!Number.isFinite(amount) || amount <= 0) {
        throw new https_1.HttpsError("invalid-argument", "A valid payment amount is required.");
    }
    const requestRef = db.collection("booking_requests").doc(requestId);
    await db.runTransaction(async (transaction) => {
        const requestSnap = await transaction.get(requestRef);
        if (!requestSnap.exists)
            throw new https_1.HttpsError("not-found", "Booking request not found.");
        const booking = requestSnap.data();
        const studentUid = firstString(booking.studentUserId);
        if (!studentUid)
            throw new https_1.HttpsError("failed-precondition", "Create the student account before confirming payment.");
        const slotRef = db.collection("booking_slots").doc(firstString(booking.slotId));
        const userRef = db.collection("users").doc(studentUid);
        const studentRef = db.collection("students").doc(studentUid);
        const paymentRef = db.collection("payments").doc();
        const lessonRef = db.collection("lessons").doc();
        const [slotSnap, userSnap] = await Promise.all([
            transaction.get(slotRef), transaction.get(userRef),
        ]);
        if (!slotSnap.exists || !userSnap.exists) {
            throw new https_1.HttpsError("failed-precondition", "Student profile or held slot is missing.");
        }
        const slot = slotSnap.data();
        const expiry = slot.holdExpiresAt;
        if (slot.status !== "held" || !expiry || expiry.toMillis() <= Date.now()) {
            throw new https_1.HttpsError("failed-precondition", "The temporary slot hold expired. Please choose a new slot.");
        }
        transaction.update(slotRef, {
            status: "booked",
            holdExpiresAt: firestore_1.FieldValue.delete(),
            updatedAt: firestore_1.FieldValue.serverTimestamp(),
        });
        transaction.update(requestRef, {
            status: "confirmed",
            paymentStatus: "paid",
            paidAmount: amount,
            paymentConfirmedBy: uid,
            paymentConfirmedAt: firestore_1.FieldValue.serverTimestamp(),
            updatedAt: firestore_1.FieldValue.serverTimestamp(),
        });
        transaction.update(userRef, { active: true, paymentStatus: "paid", updatedAt: firestore_1.FieldValue.serverTimestamp() });
        transaction.update(studentRef, { active: true, paidFee: amount, updatedAt: firestore_1.FieldValue.serverTimestamp() });
        transaction.create(lessonRef, {
            studentId: studentUid,
            studentUserId: studentUid,
            studentName: firstString(booking.name),
            instructorId: firstString(booking.instructorId),
            instructorName: firstString(booking.instructorName),
            vehicleId: firstString(booking.vehicleId),
            vehicleRegistration: firstString(booking.vehicleRegistration),
            startAt: booking.startAt,
            durationMinutes: Number(booking.durationMinutes ?? 60),
            notes: "Initial lesson created from confirmed public booking.",
            status: "scheduled",
            createdAt: firestore_1.FieldValue.serverTimestamp(),
            updatedAt: firestore_1.FieldValue.serverTimestamp(),
        });
        transaction.create(paymentRef, {
            studentId: studentUid,
            studentUserId: studentUid,
            studentName: firstString(booking.name),
            amount,
            method: firstString(data.method) || "manual",
            reference: firstString(data.paymentReference),
            status: "paid",
            createdAt: firestore_1.FieldValue.serverTimestamp(),
            updatedAt: firestore_1.FieldValue.serverTimestamp(),
        });
    });
    return { ok: true, message: "Payment confirmed; student account activated and slot booked." };
});
/** Release expired holds and mark their enquiry records expired. */
exports.expireBookingHolds = (0, scheduler_1.onSchedule)({ region: "asia-south1", schedule: "every 5 minutes", timeZone: "Asia/Kolkata" }, async () => {
    const now = firestore_1.Timestamp.now();
    const expired = await db.collection("booking_slots")
        .where("holdExpiresAt", "<=", now)
        .limit(400)
        .get();
    const expiredHolds = expired.docs.filter((doc) => doc.data().status === "held");
    // Each hold needs up to 2 writes (slot + booking request) and a Firestore batch allows 500 writes,
    // so commit in chunks of 200 holds (at most 400 writes per batch).
    const holdsPerBatch = 200;
    for (let start = 0; start < expiredHolds.length; start += holdsPerBatch) {
        const batch = db.batch();
        for (const doc of expiredHolds.slice(start, start + holdsPerBatch)) {
            const data = doc.data();
            batch.update(doc.ref, {
                status: "available",
                bookingRequestId: firestore_1.FieldValue.delete(),
                holdExpiresAt: firestore_1.FieldValue.delete(),
                updatedAt: firestore_1.FieldValue.serverTimestamp(),
            });
            const requestId = firstString(data.bookingRequestId);
            if (requestId) {
                batch.set(db.collection("booking_requests").doc(requestId), {
                    status: "expired",
                    updatedAt: firestore_1.FieldValue.serverTimestamp(),
                }, { merge: true });
            }
        }
        await batch.commit();
    }
    firebase_functions_1.logger.info("Expired DrivePro booking holds processed", { count: expiredHolds.length });
});
// ---------------------------------------------------------------------------
// Admin tools for logins (need the Firebase Blaze plan). The app calls these when the main admin or a
// location admin resets a password or deletes a member. Firestore rules alone cannot do this because
// only the Admin SDK may change another person's Firebase Authentication password.
// ---------------------------------------------------------------------------
/** The caller must be the main admin, or a location admin acting on a student/instructor of their own location. */
async function assertMayManage(callerUid, targetUid) {
    const callerSnap = await db.collection("users").doc(callerUid).get();
    const caller = callerSnap.data();
    if (!callerSnap.exists || caller?.active !== true || caller?.role !== "admin") {
        throw new https_1.HttpsError("permission-denied", "Only the super admin can manage login passwords and accounts.");
    }
    if (targetUid === callerUid) {
        throw new https_1.HttpsError("failed-precondition", "Use the normal password-change flow for your own account.");
    }
}
exports.adminResetPassword = (0, https_1.onCall)({ region: "asia-south1", maxInstances: 5 }, async (request) => {
    const callerUid = requireAdmin(request);
    const targetUid = requiredText(request.data?.uid, "User", 128);
    const password = requiredText(request.data?.password, "Password", 128);
    if (password.length < 6) {
        throw new https_1.HttpsError("invalid-argument", "The password needs at least 6 characters.");
    }
    await assertMayManage(callerUid, targetUid);
    await (0, auth_1.getAuth)().updateUser(targetUid, { password });
    await db.collection("users").doc(targetUid).update({
        mustChangePassword: true,
        securityQuestionsSet: false,
        updatedAt: firestore_1.FieldValue.serverTimestamp(),
    });
    firebase_functions_1.logger.info("Password reset", { by: callerUid, target: targetUid });
    return { ok: true };
});
exports.adminDeleteUser = (0, https_1.onCall)({ region: "asia-south1", maxInstances: 5 }, async (request) => {
    const callerUid = requireAdmin(request);
    const targetUid = requiredText(request.data?.uid, "User", 128);
    if (targetUid === callerUid) {
        throw new https_1.HttpsError("failed-precondition", "You cannot delete your own login.");
    }
    // Only the super admin may delete a login.
    await assertMayManage(callerUid, targetUid);
    await (0, auth_1.getAuth)().deleteUser(targetUid);
    firebase_functions_1.logger.info("Login deleted", { by: callerUid, target: targetUid });
    return { ok: true };
});
const notificationSecrets = [mailProvider, mailApiKey, mailFromEmail, mailFromName, mailApiUrl, twilioAccountSid, twilioAuthToken, twilioFromNumber, smsEnabled, emailEnabled, smsProvider, smsApiUrl, smsApiKey, smsAuthHeader, smsAuthPrefix, smsHttpMethod, smsContentType, smsRequestTemplate, smsExtraHeaders];
// Provider-neutral REST API. The same handler is hosted by Render or Firebase HTTPS.
const apiDatabaseUrl = (0, params_1.defineSecret)('DATABASE_URL');
const apiJwtSecret = (0, params_1.defineSecret)('JWT_SECRET');
const apiCloudinarySecret = (0, params_1.defineSecret)('CLOUDINARY_API_SECRET');
exports.api = (0, https_1.onRequest)({
    region: 'asia-south1',
    secrets: [apiDatabaseUrl, apiJwtSecret, apiCloudinarySecret, ...notificationSecrets],
}, handler_1.apiHandler);
async function sendTransactionalEmail(n) {
    if (!n.toEmail || emailEnabled.value().toLowerCase() === "false")
        return;
    const provider = optionalSecret(mailProvider.value(), "brevo").toLowerCase();
    const from = { email: mailFromEmail.value(), name: optionalSecret(mailFromName.value(), "DrivePro Driving School") };
    const content = n.text + (n.certificateUrl ? `\n\nYour certificate: ${n.certificateUrl}` : "");
    let url = mailApiUrl.value().trim();
    let headers = { "Content-Type": "application/json", Accept: "application/json" };
    let payload;
    if (provider === "brevo") {
        url ||= "https://api.brevo.com/v3/smtp/email";
        headers["api-key"] = mailApiKey.value();
        payload = { sender: from, to: [{ email: n.toEmail }], subject: n.subject, textContent: content, htmlContent: n.html ?? `<p>${content.replaceAll("\n", "<br>")}</p>` };
    }
    else if (provider === "sendgrid") {
        url ||= "https://api.sendgrid.com/v3/mail/send";
        headers.Authorization = `Bearer ${mailApiKey.value()}`;
        payload = { personalizations: [{ to: [{ email: n.toEmail }] }], from, subject: n.subject, content: [{ type: "text/plain", value: content }] };
    }
    else if (provider === "resend") {
        url ||= "https://api.resend.com/emails";
        headers.Authorization = `Bearer ${mailApiKey.value()}`;
        payload = { from: `${from.name} <${from.email}>`, to: [n.toEmail], subject: n.subject, text: content, html: n.html };
    }
    else {
        if (!url)
            throw new Error("DRIVEPRO_MAIL_API_URL is required for custom mail provider");
        headers.Authorization = `Bearer ${mailApiKey.value()}`;
        payload = { from, to: n.toEmail, subject: n.subject, text: content, html: n.html };
    }
    if (!url.startsWith("https://") || !mailApiKey.value())
        throw new Error("Secure mail provider URL/API key/from address is not configured");
    const response = await fetch(url, { method: "POST", headers, body: JSON.stringify(payload) });
    if (!response.ok)
        throw new Error(`Mail provider HTTP ${response.status}: ${(await response.text()).slice(0, 400)}`);
}
async function sendTransactionalSms(n) {
    if (!n.toPhone || smsEnabled.value().toLowerCase() === "false")
        return;
    const provider = optionalSecret(smsProvider.value(), "twilio").toLowerCase();
    if (provider === "twilio") {
        const sid = twilioAccountSid.value();
        const token = twilioAuthToken.value();
        const from = twilioFromNumber.value();
        if (!sid || !token || !from)
            throw new Error("Twilio account SID, auth token and sender number are required");
        const body = new URLSearchParams({ To: n.toPhone, From: from, Body: n.text.slice(0, 1500) });
        const auth = Buffer.from(`${sid}:${token}`).toString("base64");
        const response = await fetch(`https://api.twilio.com/2010-04-01/Accounts/${sid}/Messages.json`, { method: "POST", headers: { Authorization: `Basic ${auth}`, "Content-Type": "application/x-www-form-urlencoded" }, body: body.toString() });
        if (!response.ok)
            throw new Error(`Twilio HTTP ${response.status}: ${(await response.text()).slice(0, 400)}`);
        return;
    }
    // The existing generic REST SMS adapter supports providers such as local aggregators.
    const adapter = new GenericRestSmsAdapter();
    await adapter.send({ phone: n.toPhone, message: n.text, callId: n.eventId });
}
async function dispatchNotice(n) {
    const ref = db.collection("notification_logs").doc(n.eventId);
    const existing = await ref.get();
    const prior = existing.data() ?? {};
    if (prior.status === "sent" || prior.status === "skipped")
        return;
    await ref.set({ eventType: n.eventType, recipientEmail: n.toEmail ?? "", recipientPhone: n.toPhone ?? "", subject: n.subject, status: "processing", createdAt: prior.createdAt ?? firestore_1.FieldValue.serverTimestamp(), metadata: n.metadata ?? {} }, { merge: true });
    const errors = [];
    let anySent = prior.emailStatus === "sent" || prior.smsStatus === "sent";
    if (n.toEmail && emailEnabled.value().toLowerCase() !== "false" && prior.emailStatus !== "sent") {
        try {
            await sendTransactionalEmail(n);
            anySent = true;
            await ref.set({ emailStatus: "sent", emailSentAt: firestore_1.FieldValue.serverTimestamp() }, { merge: true });
        }
        catch (e) {
            errors.push(`email:${String(e).slice(0, 250)}`);
            await ref.set({ emailStatus: "failed", emailError: String(e).slice(0, 400) }, { merge: true });
        }
    }
    if (n.toPhone && smsEnabled.value().toLowerCase() !== "false" && prior.smsStatus !== "sent") {
        try {
            await sendTransactionalSms(n);
            anySent = true;
            await ref.set({ smsStatus: "sent", smsSentAt: firestore_1.FieldValue.serverTimestamp() }, { merge: true });
        }
        catch (e) {
            errors.push(`sms:${String(e).slice(0, 250)}`);
            await ref.set({ smsStatus: "failed", smsError: String(e).slice(0, 400) }, { merge: true });
        }
    }
    const noChannels = (!n.toEmail || emailEnabled.value().toLowerCase() === "false") && (!n.toPhone || smsEnabled.value().toLowerCase() === "false");
    await ref.set({ status: errors.length ? (anySent ? "partial" : "failed") : (anySent ? "sent" : "skipped"), outcomes: { emailStatus: n.toEmail ? (errors.some(e => e.startsWith("email:")) ? "failed" : "sent") : "not_configured", smsStatus: n.toPhone ? (errors.some(e => e.startsWith("sms:")) ? "failed" : "sent") : "not_configured" }, updatedAt: firestore_1.FieldValue.serverTimestamp() }, { merge: true });
    if (errors.length)
        throw new Error(`Notification delivery incomplete: ${errors.join("; ")}`);
    if (noChannels)
        firebase_functions_1.logger.warn("Notification skipped: no active channels or recipient", { eventId: n.eventId, eventType: n.eventType });
}
function personNotice(eventId, eventType, data, subject, text, metadata = {}) {
    return { eventId, eventType, toEmail: firstString(data.email, data.loginEmail), toPhone: normalizePhone(firstString(data.phone, data.mobile, data.phoneNumber)), subject, text, metadata };
}
exports.notifyStudentRegistration = (0, firestore_2.onDocumentCreated)({ document: "students/{studentId}", region: "asia-south1", retry: true, secrets: notificationSecrets }, async (event) => {
    const d = event.data?.data();
    if (!d)
        return;
    await dispatchNotice(personNotice(`student_registered_${event.params.studentId}`, "student_registration", d, "Welcome to DrivePro Driving School", `Hello ${firstString(d.name, "Student")}, your student registration is complete. Course: ${firstString(d.course, "Driving lessons")}. We will contact you with further details.`, { studentId: event.params.studentId }));
});
exports.notifyInstructorRegistration = (0, firestore_2.onDocumentCreated)({ document: "instructors/{instructorId}", region: "asia-south1", retry: true, secrets: notificationSecrets }, async (event) => {
    const d = event.data?.data();
    if (!d)
        return;
    await dispatchNotice(personNotice(`instructor_registered_${event.params.instructorId}`, "instructor_registration", d, "Instructor registration confirmed", `Hello ${firstString(d.name, "Instructor")}, your instructor profile has been registered with DrivePro Driving School.`, { instructorId: event.params.instructorId }));
});
exports.notifyPaymentReceived = (0, firestore_2.onDocumentCreated)({ document: "payments/{paymentId}", region: "asia-south1", retry: true, secrets: notificationSecrets }, async (event) => {
    const p = event.data?.data();
    if (!p)
        return;
    const studentId = firstString(p.studentId);
    const studentSnap = studentId ? await db.collection("students").doc(studentId).get() : null;
    const student = studentSnap?.data() ?? {};
    const amount = Number(p.amount ?? 0).toFixed(2);
    const currency = firstString(p.currency, "GBP");
    const name = firstString(p.studentName, student.name, "Student");
    const msg = `Hello ${name}, payment received: ${currency} ${amount}. Method: ${firstString(p.method, "Not specified")}. Receipt: ${firstString(p.receiptNo, event.params.paymentId)}.`;
    const n = personNotice(`payment_received_${event.params.paymentId}`, "payment_received", { email: student.email, phone: student.phone }, "DrivePro payment receipt", msg, { paymentId: event.params.paymentId, studentId, amount: Number(amount), currency, receiptNo: p.receiptNo ?? "" });
    await dispatchNotice(n);
});
exports.notifyCourseCompletion = (0, firestore_2.onDocumentUpdated)({ document: "students/{studentId}", region: "asia-south1", retry: true, secrets: notificationSecrets }, async (event) => {
    const before = event.data?.before.data();
    const after = event.data?.after.data();
    if (!before || !after || before.courseCompleted === true || after.courseCompleted !== true)
        return;
    const cert = firstString(after.certificateUrl, after.certificateDownloadUrl);
    // Send the completion message only when the certificate link exists, regardless of which was saved first.
    if (!cert)
        return;
    const n = personNotice(`course_completed_${event.params.studentId}`, "course_completed", after, "Congratulations — course completed", `Congratulations ${firstString(after.name, "Student")}! You have completed ${firstString(after.course, "your driving course")}. Your course completion certificate is available at the secure link below.`, { studentId: event.params.studentId, course: after.course ?? "", certificateUrl: cert });
    n.certificateUrl = cert;
    await dispatchNotice(n);
});
exports.notifyCertificateAvailable = (0, firestore_2.onDocumentUpdated)({ document: "students/{studentId}", region: "asia-south1", retry: true, secrets: notificationSecrets }, async (event) => {
    const before = event.data?.before.data();
    const after = event.data?.after.data();
    if (!before || !after || firstString(before.certificateUrl, before.certificateDownloadUrl) || !firstString(after.certificateUrl, after.certificateDownloadUrl) || after.courseCompleted !== true)
        return;
    const url = firstString(after.certificateUrl, after.certificateDownloadUrl);
    const n = personNotice(`course_completed_${event.params.studentId}`, "course_completed", after, "Congratulations — course completed", `Congratulations ${firstString(after.name, "Student")}! You have completed ${firstString(after.course, "your driving course")}. Your course completion certificate is available at the secure link below.`, { studentId: event.params.studentId, course: after.course ?? "", certificateUrl: url });
    n.certificateUrl = url;
    await dispatchNotice(n);
});
