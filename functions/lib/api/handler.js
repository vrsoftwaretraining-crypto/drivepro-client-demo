"use strict";
var __importDefault = (this && this.__importDefault) || function (mod) {
    return (mod && mod.__esModule) ? mod : { "default": mod };
};
Object.defineProperty(exports, "__esModule", { value: true });
exports.getDatabaseProvider = getDatabaseProvider;
exports.apiHandler = apiHandler;
const node_crypto_1 = require("node:crypto");
const storage_1 = require("firebase-admin/storage");
const auth_1 = require("firebase-admin/auth");
const config_1 = require("../providers/config");
const auth_provider_1 = require("../providers/auth.provider");
const firestore_database_1 = require("../providers/firestore.database");
const postgresql_database_1 = require("../providers/postgresql.database");
const s3_storage_1 = require("../providers/s3-storage");
const sharp_1 = __importDefault(require("sharp"));
const collections = new Set([
    'students', 'instructors', 'vehicles', 'payments', 'attendance', 'bookings', 'lessons',
    'certificates', 'success_stories', 'locations', 'expenses', 'instructor_payouts', 'call_enquiries', 'activity_logs', 'notifications', 'audit_logs', 'school_settings',
    'schedule_slots', 'slot_bookings', 'booking_requests', 'booking_slots', 'public_vehicles', 'public_instructors', 'public_info',
    'users', 'login_index', 'recovery', 'reminders', 'call_automation_settings', 'notification_logs', 'backup_manifests', 'backup_records', 'schedule_locks',
]);
let dbPromise;
const recoveryAttempts = new Map();
/** Normalize UK mobile input to Firebase-compatible E.164 (+44...). */
function normalizeUkMobile(value) {
    const compact = String(value || '').trim().replace(/[\s()\-]/g, '');
    if (/^07[1-9]\d{8}$/.test(compact))
        return `+44${compact.slice(1)}`;
    if (/^\+447[1-9]\d{8}$/.test(compact))
        return compact;
    if (/^00447[1-9]\d{8}$/.test(compact))
        return `+${compact.slice(2)}`;
    return null;
}
async function database() {
    dbPromise ??= (async () => {
        if (config_1.providerConfig.database() === 'postgresql') {
            const provider = new postgresql_database_1.PostgreSqlDatabaseProvider();
            await provider.ensureSchema();
            return provider;
        }
        return new firestore_database_1.FirestoreDatabaseProvider();
    })();
    return dbPromise;
}
async function getDatabaseProvider() { return database(); }
async function authenticate(req) {
    const raw = String(req.headers.authorization || '');
    if (!raw.startsWith('Bearer ')) {
        throw Object.assign(new Error('Bearer token required'), { status: 401 });
    }
    const adapter = config_1.providerConfig.auth() === 'jwt'
        ? new auth_provider_1.Hs256JwtAuthProvider()
        : new auth_provider_1.FirebaseTokenAuthProvider();
    try {
        return await adapter.verify(raw.slice(7));
    }
    catch (error) {
        const authError = error;
        // Log verification failure without exposing the Bearer token.
        console.error('[DrivePro Auth] Token verification failed', {
            code: authError?.code ?? 'UNKNOWN',
            name: authError?.name ?? 'Error',
            message: authError?.message ?? 'No error message',
        });
        throw Object.assign(new Error('Invalid or expired authentication token'), { status: 401 });
    }
}
function allowed(principal, collection, method, id) {
    if (principal.role === 'admin')
        return true;
    if (principal.role === 'instructor') {
        return collection === 'attendance' && ['GET', 'POST', 'PATCH'].includes(method)
            || collection === 'lessons' && ['GET', 'PATCH'].includes(method)
            || collection === 'schedule_slots' && ['GET', 'PATCH'].includes(method)
            || collection === 'slot_bookings' && ['GET', 'PATCH'].includes(method)
            || collection === 'instructors' && method === 'GET'
            || collection === 'instructor_payouts' && method === 'GET'
            || collection === 'students' && method === 'GET'
            || collection === 'notifications' && method === 'GET'
            || collection === 'reminders' && method === 'GET';
    }
    return ['students', 'payments', 'attendance', 'bookings', 'booking_requests', 'slot_bookings', 'lessons', 'certificates', 'notifications', 'reminders'].includes(collection)
        && method === 'GET' && (Boolean(id) || ['slot_bookings', 'attendance', 'schedule_slots', 'students', 'payments', 'lessons', 'reminders', 'certificates', 'notifications'].includes(collection));
}
async function deliverEventNotification(store, eventId, eventType, recipients, subject, message, metadata = {}, attachments = [], preflightErrors = []) {
    const prior = await store.get('notification_logs', eventId);
    if (prior?.status === 'sent')
        return;
    const emailProvider = (process.env.EMAIL_PROVIDER || process.env.DRIVEPRO_MAIL_PROVIDER || 'brevo').toLowerCase();
    const emailKey = process.env.EMAIL_API_KEY || process.env.DRIVEPRO_MAIL_API_KEY || '';
    const fromEmail = process.env.EMAIL_FROM_EMAIL || process.env.DRIVEPRO_MAIL_FROM_EMAIL || '';
    const fromName = process.env.EMAIL_FROM_NAME || process.env.DRIVEPRO_MAIL_FROM_NAME || 'DrivePro Driving School';
    const smsProvider = (process.env.SMS_PROVIDER || process.env.DRIVEPRO_SMS_PROVIDER || 'twilio').toLowerCase();
    const smsApiKey = process.env.SMS_API_KEY || process.env.DRIVEPRO_SMS_API_KEY || '';
    const errors = [...preflightErrors];
    let emailSent = false;
    let smsSent = false;
    for (const recipient of recipients) {
        if (recipient.email && (!emailKey || !fromEmail))
            errors.push('email:EMAIL_API_KEY and EMAIL_FROM_EMAIL are required');
        if (recipient.email && emailKey && fromEmail) {
            try {
                let url = process.env.EMAIL_API_URL || process.env.DRIVEPRO_MAIL_API_URL || '';
                const headers = { 'Content-Type': 'application/json', Accept: 'application/json' };
                let payload;
                if (emailProvider === 'brevo') {
                    url ||= 'https://api.brevo.com/v3/smtp/email';
                    headers['api-key'] = emailKey;
                    payload = { sender: { email: fromEmail, name: fromName }, to: [{ email: recipient.email }], subject, textContent: message,
                        ...(attachments.length ? { attachment: attachments.map(a => ({ name: a.name, content: a.content })) } : {}) };
                }
                else if (emailProvider === 'sendgrid') {
                    url ||= 'https://api.sendgrid.com/v3/mail/send';
                    headers.Authorization = `Bearer ${emailKey}`;
                    payload = { personalizations: [{ to: [{ email: recipient.email }] }], from: { email: fromEmail, name: fromName }, subject, content: [{ type: 'text/plain', value: message }],
                        ...(attachments.length ? { attachments: attachments.map(a => ({ content: a.content, type: a.type, filename: a.name, disposition: 'attachment' })) } : {}) };
                }
                else if (emailProvider === 'resend') {
                    url ||= 'https://api.resend.com/emails';
                    headers.Authorization = `Bearer ${emailKey}`;
                    payload = { from: `${fromName} <${fromEmail}>`, to: [recipient.email], subject, text: message,
                        ...(attachments.length ? { attachments: attachments.map(a => ({ filename: a.name, content: a.content })) } : {}) };
                }
                else {
                    if (!url)
                        throw new Error('EMAIL_API_URL is required for generic_rest email');
                    headers.Authorization = `Bearer ${emailKey}`;
                    payload = { from: { email: fromEmail, name: fromName }, to: recipient.email, subject, text: message,
                        ...(attachments.length ? { attachments: attachments.map(a => ({ filename: a.name, content: a.content, type: a.type })) } : {}) };
                }
                if (!url.startsWith('https://'))
                    throw new Error('Email provider URL must use HTTPS');
                const response = await fetch(url, { method: 'POST', headers, body: JSON.stringify(payload) });
                if (!response.ok)
                    throw new Error(`Email provider HTTP ${response.status}`);
                emailSent = true;
            }
            catch (error) {
                errors.push(`email:${String(error).slice(0, 180)}`);
            }
        }
        if (recipient.phone) {
            try {
                if (smsProvider === 'twilio') {
                    const sid = process.env.TWILIO_ACCOUNT_SID || process.env.DRIVEPRO_TWILIO_ACCOUNT_SID || '';
                    const token = process.env.TWILIO_AUTH_TOKEN || process.env.DRIVEPRO_TWILIO_AUTH_TOKEN || '';
                    const from = process.env.TWILIO_FROM_NUMBER || process.env.DRIVEPRO_TWILIO_FROM_NUMBER || '';
                    if (!sid || !token || !from)
                        throw new Error('Twilio SID/token/from number missing');
                    const form = new URLSearchParams({ To: recipient.phone, From: from, Body: message.slice(0, 1500) });
                    const auth = Buffer.from(`${sid}:${token}`).toString('base64');
                    const response = await fetch(`https://api.twilio.com/2010-04-01/Accounts/${sid}/Messages.json`, { method: 'POST', headers: { Authorization: `Basic ${auth}`, 'Content-Type': 'application/x-www-form-urlencoded' }, body: form.toString() });
                    if (!response.ok)
                        throw new Error(`Twilio HTTP ${response.status}`);
                }
                else {
                    const url = process.env.SMS_API_URL || process.env.DRIVEPRO_SMS_API_URL || '';
                    if (!url.startsWith('https://'))
                        throw new Error('SMS_API_URL must be configured with HTTPS');
                    const response = await fetch(url, { method: 'POST', headers: { 'Content-Type': 'application/json', ...(smsApiKey ? { Authorization: `Bearer ${smsApiKey}` } : {}) }, body: JSON.stringify({ to: recipient.phone, message }) });
                    if (!response.ok)
                        throw new Error(`SMS provider HTTP ${response.status}`);
                }
                smsSent = true;
            }
            catch (error) {
                errors.push(`sms:${String(error).slice(0, 180)}`);
            }
        }
    }
    const status = errors.length ? (emailSent || smsSent ? 'partial' : 'failed') : (emailSent || smsSent ? 'sent' : 'skipped');
    const logData = { eventType, status, emailStatus: emailSent ? 'sent' : 'not_sent', smsStatus: smsSent ? 'sent' : 'not_sent', errors, metadata, updatedAt: new Date().toISOString() };
    if (prior)
        await store.update('notification_logs', eventId, logData);
    else
        await store.create('notification_logs', logData, eventId);
}
async function readPrivateCertificate(objectPath, fileName) {
    if (!objectPath.startsWith('drivepro/') || objectPath.includes('..')) {
        throw new Error('Invalid private certificate object path');
    }
    if (config_1.providerConfig.storage() === 'firebase_storage') {
        const [bytes] = await (0, storage_1.getStorage)().bucket(process.env.FIREBASE_STORAGE_BUCKET || undefined).file(objectPath).download();
        return bytes;
    }
    if (config_1.providerConfig.storage() === 's3') {
        const response = await fetch((0, s3_storage_1.presignS3Object)('GET', objectPath, 300));
        if (!response.ok)
            throw new Error(`Certificate storage returned HTTP ${response.status}`);
        return Buffer.from(await response.arrayBuffer());
    }
    if (config_1.providerConfig.storage() === 'cloudinary') {
        const cloudName = process.env.CLOUDINARY_CLOUD_NAME || '';
        const apiKey = process.env.CLOUDINARY_API_KEY || '';
        const apiSecret = process.env.CLOUDINARY_API_SECRET || '';
        if (!cloudName || !apiKey || !apiSecret)
            throw new Error('Cloudinary certificate delivery is not configured');
        const format = fileName.includes('.') ? fileName.split('.').pop().toLowerCase() : 'pdf';
        const publicId = objectPath.replace(/\.[^.]+$/, '');
        const timestamp = Math.floor(Date.now() / 1000);
        const expiresAt = timestamp + 300;
        const params = { attachment: true, expires_at: expiresAt, format, public_id: publicId, timestamp, type: 'authenticated' };
        const canonical = Object.entries(params).sort(([a], [b]) => a.localeCompare(b)).map(([key, value]) => `${key}=${value}`).join('&');
        const signature = (0, node_crypto_1.createHash)('sha1').update(canonical + apiSecret).digest('hex');
        const url = new URL(`https://api.cloudinary.com/v1_1/${cloudName}/raw/download`);
        for (const [key, value] of Object.entries(params))
            url.searchParams.set(key, String(value));
        url.searchParams.set('api_key', apiKey);
        url.searchParams.set('signature', signature);
        const response = await fetch(url);
        if (!response.ok)
            throw new Error(`Cloudinary certificate download returned HTTP ${response.status}`);
        return Buffer.from(await response.arrayBuffer());
    }
    throw new Error(`Unsupported certificate storage provider: ${config_1.providerConfig.storage()}`);
}
function safePayload(value) {
    if (!value || typeof value !== 'object' || Array.isArray(value))
        throw Object.assign(new Error('JSON object body required'), { status: 400 });
    const data = { ...value };
    for (const key of ['id', 'createdAt', 'created_at', 'updatedAt', 'updated_at', 'role', 'schoolId', 'ownerId'])
        delete data[key];
    return data;
}
/** Same REST contract is hosted by Render (Node server) and Firebase HTTPS Functions. */
async function apiHandler(req, res) {
    const origins = config_1.providerConfig.corsOrigins();
    const origin = String(req.headers.origin || '');
    if (origins.includes('*') || origins.includes(origin))
        res.setHeader('Access-Control-Allow-Origin', origins.includes('*') ? '*' : origin);
    res.setHeader('Vary', 'Origin');
    res.setHeader('Access-Control-Allow-Headers', 'Authorization, Content-Type, X-Image-Purpose');
    res.setHeader('Access-Control-Allow-Methods', 'GET, POST, PATCH, DELETE, OPTIONS');
    if (req.method === 'OPTIONS') {
        res.status(204).end();
        return;
    }
    if (req.method === 'GET' && req.path === '/health') {
        try {
            const health = await (await database()).health();
            res.status(200).json({ ...health, ok: true });
        }
        catch (error) {
            console.error('[DrivePro Health] Failed:', error);
            res.status(503).json({
                ok: false,
                provider: config_1.providerConfig.database(),
                error: error instanceof Error ? error.message : 'Health check failed',
            });
        }
        return;
    }
    // Read-only public catalogue. No private student, payment, or account data is exposed.
    // Stable media URLs let the R2 public hostname change without rewriting Firestore records.
    if (req.method === 'GET' && req.path === '/v1/media') {
        const objectPath = String(req.query?.objectPath || '');
        if (config_1.providerConfig.storage() !== 's3' || !objectPath.startsWith('drivepro/') || objectPath.includes('..') || !(0, s3_storage_1.isPublicS3Object)(objectPath)) {
            res.status(404).json({ error: 'Media object was not found' });
            return;
        }
        const target = (0, s3_storage_1.s3PublicUrl)(objectPath);
        if (!target) {
            res.status(503).json({ error: 'Public R2 media domain is not configured' });
            return;
        }
        res.setHeader('Location', target);
        res.setHeader('Cache-Control', 'public, max-age=300');
        res.status(302).end();
        return;
    }
    // Lightweight public school profile. Reads only one public document.
    if (req.method === 'GET' && req.path === '/v1/public/school') {
        try {
            const store = await database();
            const school = await store.get('public_info', 'school');
            res.status(200).json({ school: school || {} });
        }
        catch (error) {
            console.error('[DrivePro Public School] Failed:', error);
            res.status(503).json({
                error: 'Public school profile unavailable',
            });
        }
        return;
    }
    // Lightweight public occupied slots. Avoid loading the full catalogue every 20 seconds.
    if (req.method === 'GET' && req.path === '/v1/public/occupied') {
        try {
            const store = await database();
            // Include a safe timezone buffer around the 14-day booking calendar.
            const now = new Date();
            const fromDate = new Date(now);
            fromDate.setUTCDate(fromDate.getUTCDate() - 2);
            const toDate = new Date(now);
            toDate.setUTCDate(toDate.getUTCDate() + 16);
            const dateRange = {
                startAtFrom: fromDate.toISOString(),
                startAtTo: toDate.toISOString(),
            };
            const [legacyOccupied, requests, scheduleSlots] = await Promise.all([
                store.list('booking_slots', {
                    ...dateRange,
                    limit: 500,
                }),
                store.list('booking_requests', {
                    ...dateRange,
                    limit: 500,
                }),
                store.list('schedule_slots', {
                    ...dateRange,
                    limit: 500,
                }),
            ]);
            const confirmed = new Set(requests
                .filter(x => x.data.status === 'confirmed')
                .map(x => x.id));
            res.status(200).json({
                occupied: [
                    ...legacyOccupied.map(x => ({
                        ...x.data,
                        id: x.id,
                        confirmed: confirmed.has(String(x.data.bookingRequestId || '')),
                    })),
                    ...scheduleSlots
                        .filter(x => x.data.status === 'booked')
                        .map(x => ({
                        ...x.data,
                        id: x.id,
                        source: 'schedule',
                        confirmed: true,
                    })),
                ],
            });
        }
        catch (error) {
            console.error('[DrivePro Public Occupied] Failed:', error);
            res.status(503).json({
                error: 'Public occupied slots unavailable',
            });
        }
        return;
    }
    // Public, non-sensitive schedule slots used by the landing page and booking board.
    // Keep this separate from the authenticated admin/student schedule endpoint.
    if (req.method === 'GET' && req.path === '/v1/public/schedule-slots') {
        try {
            const store = await database();
            const rows = await store.list('schedule_slots', { limit: 500 });
            const now = Date.now();
            const startMillis = (value) => {
                if (value instanceof Date)
                    return value.getTime();
                if (value && typeof value === 'object' && 'toDate' in value && typeof value.toDate === 'function') {
                    return value.toDate().getTime();
                }
                return new Date(String(value || '')).getTime();
            };
            const slots = rows
                .filter(row => {
                const status = String(row.data.status || 'available');
                const start = startMillis(row.data.startAt);
                return status !== 'cancelled' && Number.isFinite(start) && start > now;
            })
                .sort((a, b) => startMillis(a.data.startAt) - startMillis(b.data.startAt))
                .map(row => ({ ...row.data, id: row.id, startAt: new Date(startMillis(row.data.startAt)).toISOString() }));
            res.status(200).json({ data: slots });
        }
        catch (error) {
            console.error('[DrivePro Public Schedule] Failed:', error);
            res.status(503).json({ error: 'Public schedule is temporarily unavailable' });
        }
        return;
    }
    if (req.method === 'GET' && req.path === '/v1/public/catalog') {
        try {
            const store = await database();
            const now = new Date();
            const fromDate = new Date(now);
            fromDate.setUTCDate(fromDate.getUTCDate() - 2);
            const toDate = new Date(now);
            toDate.setUTCDate(toDate.getUTCDate() + 16);
            const dateRange = {
                startAtFrom: fromDate.toISOString(),
                startAtTo: toDate.toISOString(),
            };
            const [vehicles, instructors, school, legacyOccupied, requests, scheduleSlots] = await Promise.all([
                store.list('public_vehicles', { limit: 200 }),
                store.list('public_instructors', { limit: 200 }),
                store.get('public_info', 'school'),
                store.list('booking_slots', { ...dateRange, limit: 500 }),
                store.list('booking_requests', { ...dateRange, limit: 500 }),
                store.list('schedule_slots', { ...dateRange, limit: 500 }),
            ]);
            const confirmed = new Set(requests.filter(x => x.data.status === 'confirmed').map(x => x.id));
            res.status(200).json({
                vehicles: vehicles
                    .filter(x => x.data.active === true)
                    .map(x => ({ ...x.data, id: x.id })),
                instructors: instructors
                    .filter(x => x.data.active === true)
                    .map(x => ({ ...x.data, id: x.id })),
                school: school || {},
                occupied: [...legacyOccupied.map(x => ({ ...x.data, id: x.id, confirmed: confirmed.has(String(x.data.bookingRequestId || '')) })),
                    ...scheduleSlots.filter(x => x.data.status === 'booked').map(x => ({ ...x.data, id: x.id, source: 'schedule', confirmed: true }))]
            });
        }
        catch (error) {
            console.error('[DrivePro Public Catalog] Failed:', error);
            res.status(503).json({
                error: 'Public catalogue unavailable',
                details: error instanceof Error ? error.message : 'Unknown error',
            });
        }
        return;
    }
    // Public website slot bookings are queued as pending. They do not reserve the
    // slot; only the existing admin confirm-booking action marks it as booked.
    if (req.method === 'POST' && req.path === '/v1/public/schedule-bookings') {
        try {
            const payload = safePayload(req.body);
            const name = String(payload.name || '').trim();
            const email = String(payload.email || '').trim().toLowerCase();
            const phone = normalizeUkMobile(payload.phone);
            const slotId = String(payload.slotId || '').trim();
            if (name.length < 2 || !email || !phone || !slotId) {
                res.status(400).json({ error: 'Name, valid email, mobile number and slot are required.' });
                return;
            }
            const store = await database();
            const slot = await store.get('schedule_slots', slotId);
            if (!slot) {
                res.status(404).json({ error: 'The selected slot was not found. Refresh the slots and try again.' });
                return;
            }
            const slotStartValue = slot.startAt;
            const startAt = slotStartValue && typeof slotStartValue === 'object' && 'toDate' in slotStartValue
                ? slotStartValue.toDate()
                : new Date(String(slotStartValue || ''));
            if (slot.status !== 'available' || !Number.isFinite(startAt.getTime()) || startAt <= new Date()) {
                res.status(409).json({ error: 'This slot is no longer available. Please refresh and choose another slot.' });
                return;
            }
            const bookingId = await store.create('slot_bookings', {
                slotId,
                name,
                phone,
                email,
                notes: String(payload.notes || '').trim(),
                studentUserId: '',
                studentId: '',
                startAt: startAt.toISOString(),
                durationMinutes: Number(slot.durationMinutes || 60),
                location: String(slot.location || ''),
                vehicleName: String(slot.vehicleName || ''),
                instructorId: String(slot.instructorId || ''),
                instructorName: String(slot.instructorName || ''),
                courseName: String(slot.courseName || ''),
                locationId: String(slot.locationId || ''),
                status: 'pending',
            });
            res.status(201).json({ id: bookingId, bookingId, status: 'pending' });
        }
        catch (error) {
            console.error('[DrivePro Public Slot Booking] Request failed', {
                message: error instanceof Error ? error.message : String(error),
                code: error?.code || 'UNKNOWN',
            });
            res.status(500).json({
                error: 'Could not submit the slot booking request. Please try again.',
                details: error instanceof Error ? error.message : 'Unknown server error',
            });
        }
        return;
    }
    // Public booking enquiries are untrusted input: validate and rate-limit at the edge in production.
    if (req.method === 'POST' && req.path === '/v1/public/booking-requests') {
        try {
            const payload = safePayload(req.body);
            const required = ['name', 'email', 'phone', 'course'];
            if (required.some(k => !String(payload[k] || '').trim())) {
                res.status(400).json({ error: 'Name, email, phone and course are required' });
                return;
            }
            const ukPhone = normalizeUkMobile(payload.phone);
            if (!ukPhone) {
                res.status(400).json({ error: 'Enter a valid UK mobile number, for example 07123 456789.' });
                return;
            }
            payload.phone = ukPhone;
            const store = await database();
            const publicSchool = await store.get('public_info', 'school');
            const instructorId = String(payload.instructorId || '');
            const instructor = instructorId ? (await store.get('instructors', instructorId) || await store.get('public_instructors', instructorId)) : null;
            const locationId = String(instructor?.locationId || publicSchool?.locationId || '');
            const id = await store.create('booking_requests', { ...payload, ...(locationId ? { locationId } : {}), status: 'pending_admin_contact', paymentStatus: 'unpaid', createdAt: new Date().toISOString() });
            res.status(201).json({ id, status: 'pending' });
        }
        catch (error) {
            console.error('[DrivePro Public Booking] Request failed', {
                message: error instanceof Error ? error.message : String(error),
                code: error?.code || 'UNKNOWN',
            });
            res.status(500).json({ error: 'Booking request could not be submitted. Please try again.', details: error instanceof Error ? error.message : 'Unknown server error' });
        }
        return;
    }
    if (req.method === 'GET' && req.path === '/v1/public/success-stories') {
        try {
            const store = await database();
            const rows = await store.list('success_stories', { activeOnly: true, sortBy: 'createdAt', sortDirection: 'desc', limit: 100 });
            const published = rows
                .filter(row => row.data.active === true && String(row.data.photoUrl || '').trim().length > 0)
                .sort((a, b) => {
                const time = (value) => {
                    if (value instanceof Date)
                        return value.getTime();
                    if (value && typeof value === 'object' && 'toDate' in value && typeof value.toDate === 'function') {
                        return (value.toDate()).getTime();
                    }
                    const parsed = new Date(String(value || '')).getTime();
                    return Number.isFinite(parsed) ? parsed : 0;
                };
                return time(b.data.createdAt) - time(a.data.createdAt);
            })
                .slice(0, 6);
            res.status(200).json({ data: published.map(row => ({ ...row.data, id: row.id })) });
        }
        catch (error) {
            console.error('[DrivePro Success Stories] Failed:', error);
            res.status(503).json({
                error: 'Success stories are temporarily unavailable',
                details: error instanceof Error ? error.message : 'Unknown error',
            });
        }
        return;
    }
    if (req.method === 'POST' && (req.path === '/v1/public/recovery/questions' || req.path === '/v1/public/recovery/verify')) {
        try {
            const identifier = String(req.body?.identifier || '').trim().toLowerCase();
            if (!identifier || identifier.length > 120) {
                res.status(400).json({ error: 'A valid username or email is required' });
                return;
            }
            const store = await database();
            const indexed = identifier.includes('@') ? await store.get('login_index', identifier) : null;
            const rows = indexed ? [] : await store.list('login_index', { limit: 500 });
            const match = indexed || rows.find(row => String(row.data.username || '').toLowerCase() === identifier || String(row.data.email || '').toLowerCase() === identifier)?.data;
            if (!match) {
                res.status(404).json({ error: 'No recovery questions are available for this account' });
                return;
            }
            const uid = String(match.uid || '');
            const recovery = uid ? await store.get('recovery', uid) : null;
            if (!recovery) {
                res.status(404).json({ error: 'No recovery questions are available for this account' });
                return;
            }
            if (req.path.endsWith('/questions')) {
                res.status(200).json({ questions: recovery.questions || [] });
                return;
            }
            const ip = String(req.headers['x-forwarded-for'] || req.ip || 'unknown').split(',')[0].trim();
            const key = `${ip}:${uid}`;
            const now = Date.now();
            const attempts = recoveryAttempts.get(key);
            if (attempts && attempts.expiresAt > now && attempts.count >= 5) {
                res.status(429).json({ error: 'Too many recovery attempts. Try again later.' });
                return;
            }
            const answers = Array.isArray(req.body?.answers) ? req.body.answers.map((v) => String(v || '')) : [];
            const salts = Array.isArray(recovery.salts) ? recovery.salts.map(String) : [];
            const hashes = Array.isArray(recovery.hashes) ? recovery.hashes.map(String) : [];
            let valid = answers.length === 3 && salts.length === 3 && hashes.length === 3;
            const normalizeAnswer = (value) => value.trim().toLowerCase().replace(/\s+/g, ' ');
            for (let i = 0; valid && i < 3; i++) {
                let digest = (0, node_crypto_1.createHash)('sha256').update(`${salts[i]}|${normalizeAnswer(answers[i])}`).digest();
                for (let n = 0; n < 5000; n++)
                    digest = (0, node_crypto_1.createHash)('sha256').update(Buffer.concat([digest, Buffer.from(salts[i])])).digest();
                if (digest.toString('hex') !== hashes[i])
                    valid = false;
            }
            if (!valid) {
                const next = attempts && attempts.expiresAt > now ? { count: attempts.count + 1, expiresAt: attempts.expiresAt } : { count: 1, expiresAt: now + 15 * 60 * 1000 };
                recoveryAttempts.set(key, next);
                res.status(400).json({ error: 'The answers did not match' });
                return;
            }
            recoveryAttempts.delete(key);
            res.status(200).json({ email: String(match.email || ''), passwordBlob: recovery.pw || null });
        }
        catch {
            res.status(400).json({ error: 'Could not process the recovery request' });
        }
        return;
    }
    if (req.method === 'POST' && req.path === '/v1/public/resolve-login') {
        try {
            const identifier = String(req.body?.identifier || '').trim().toLowerCase();
            if (!identifier || identifier.length > 120) {
                res.status(400).json({ error: 'A valid username or email is required' });
                return;
            }
            if (identifier.includes('@')) {
                res.status(200).json({ email: identifier });
                return;
            }
            const store = await database();
            const rows = await store.list('login_index', { limit: 500 });
            const match = rows.find(row => String(row.data.username || '').toLowerCase() === identifier || String(row.data.email || '').toLowerCase() === identifier);
            if (!match || !String(match.data.email || '').includes('@')) {
                res.status(404).json({ error: 'Account was not found' });
                return;
            }
            res.status(200).json({ email: String(match.data.email) });
        }
        catch {
            res.status(400).json({ error: 'Could not resolve the login identifier' });
        }
        return;
    }
    if (req.method === 'POST' && req.path === '/v1/public/enquiries') {
        try {
            const payload = safePayload(req.body);
            const name = String(payload.name || '').trim();
            const phone = normalizeUkMobile(payload.phone);
            const message = String(payload.message || '').trim();
            if (name.length < 2 || name.length > 120 || !phone || message.length > 2000) {
                res.status(400).json({ error: 'Please provide a valid name, UK mobile number and enquiry message' });
                return;
            }
            const store = await database();
            const id = await store.create('call_enquiries', { source: 'web_enquiry', callerName: name,
                phoneNumber: phone, message, instructorId: String(payload.instructorId || ''), instructorName: String(payload.instructorName || ''),
                slotLabel: String(payload.slotLabel || ''), callStatus: 'web enquiry', smsStatus: 'not applicable', followUpStatus: 'pending', receivedAt: new Date().toISOString() });
            res.status(201).json({ id, status: 'received' });
        }
        catch {
            res.status(400).json({ error: 'Enquiry could not be submitted' });
        }
        return;
    }
    try {
        const principal = await authenticate(req);
        if (req.method === 'POST' && req.path === '/v1/storage/upload-image') {
            const purpose = String(req.headers['x-image-purpose'] || '');
            const allowedPurposes = ['student-profile', 'instructor-profile', 'vehicle-image', 'success-story', 'school-logo', 'school-banner'];
            if (!allowedPurposes.includes(purpose)) {
                res.status(400).json({ error: 'Unsupported image upload purpose' });
                return;
            }
            if (['vehicle-image', 'success-story', 'school-logo', 'school-banner'].includes(purpose) && principal.role !== 'admin') {
                res.status(403).json({ error: 'Admin role required' });
                return;
            }
            if (purpose === 'student-profile' && principal.role !== 'student' && principal.role !== 'admin') {
                res.status(403).json({ error: 'Student or admin role required' });
                return;
            }
            if (purpose === 'instructor-profile' && principal.role !== 'instructor' && principal.role !== 'admin') {
                res.status(403).json({ error: 'Instructor or admin role required' });
                return;
            }
            const input = Buffer.isBuffer(req.body) ? req.body : Buffer.isBuffer(req.rawBody) ? req.rawBody : Buffer.alloc(0);
            if (!input.length) {
                res.status(400).json({ error: 'Image bytes are required' });
                return;
            }
            if (input.length > 5 * 1024 * 1024) {
                res.status(413).json({ error: 'Image must be 5 MB or smaller' });
                return;
            }
            let output;
            try {
                const image = (0, sharp_1.default)(input, { limitInputPixels: 25_000_000, animated: false });
                const metadata = await image.metadata();
                if (!['jpeg', 'png', 'webp'].includes(String(metadata.format))) {
                    res.status(415).json({ error: 'Only JPG, PNG and WebP images are supported' });
                    return;
                }
                const maxDimension = ['student-profile', 'instructor-profile', 'school-logo'].includes(purpose) ? 800 : 1280;
                output = await image.rotate().resize({ width: maxDimension, height: maxDimension, fit: 'inside', withoutEnlargement: true }).webp({ quality: 80, effort: 2 }).toBuffer();
            }
            catch (error) {
                res.status(400).json({ error: 'The selected file is not a valid supported image' });
                return;
            }
            const objectPath = `drivepro/${principal.uid}/${purpose}/${(0, node_crypto_1.randomUUID)()}.webp`;
            let imageUrl = '';
            if (config_1.providerConfig.storage() === 's3') {
                const mediaBase = (process.env.MEDIA_BASE_URL || '').replace(/\/$/, '');
                const publicUrl = (0, s3_storage_1.s3PublicUrl)(objectPath);
                if (!mediaBase || !mediaBase.startsWith('https://') || !publicUrl) {
                    res.status(503).json({ error: 'Configure HTTPS MEDIA_BASE_URL, S3_PUBLIC_BASE_URL and S3_PUBLIC_BUCKET before uploading R2 images' });
                    return;
                }
                const uploadUrl = (0, s3_storage_1.presignS3Object)('PUT', objectPath, 600, 'image/webp');
                const uploaded = await fetch(uploadUrl, { method: 'PUT', headers: { 'Content-Type': 'image/webp' }, body: new Uint8Array(output) });
                if (!uploaded.ok) {
                    res.status(502).json({ error: `Cloudflare R2 upload failed (${uploaded.status})` });
                    return;
                }
                imageUrl = `${mediaBase}/v1/media?objectPath=${encodeURIComponent(objectPath)}`;
            }
            else if (config_1.providerConfig.storage() === 'firebase_storage') {
                const token = (0, node_crypto_1.randomUUID)();
                const file = (0, storage_1.getStorage)().bucket(process.env.FIREBASE_STORAGE_BUCKET || undefined).file(objectPath);
                await file.save(output, { resumable: false, metadata: { contentType: 'image/webp', cacheControl: 'public, max-age=31536000, immutable', metadata: { firebaseStorageDownloadTokens: token } } });
                const bucketName = process.env.FIREBASE_STORAGE_BUCKET || file.bucket.name;
                imageUrl = `https://firebasestorage.googleapis.com/v0/b/${bucketName}/o/${encodeURIComponent(objectPath)}?alt=media&token=${token}`;
            }
            else if (config_1.providerConfig.storage() === 'cloudinary') {
                const cloudName = process.env.CLOUDINARY_CLOUD_NAME || '';
                const apiKey = process.env.CLOUDINARY_API_KEY || '';
                const apiSecret = process.env.CLOUDINARY_API_SECRET || '';
                if (!cloudName || !apiKey || !apiSecret) {
                    res.status(503).json({ error: 'Cloudinary credentials are not configured' });
                    return;
                }
                const folder = objectPath.substring(0, objectPath.lastIndexOf('/'));
                const publicId = objectPath.substring(objectPath.lastIndexOf('/') + 1).replace(/\.webp$/, '');
                const timestamp = Math.floor(Date.now() / 1000);
                const type = 'upload';
                const params = { folder, public_id: publicId, timestamp, type };
                const canonical = Object.entries(params).sort(([a], [b]) => a.localeCompare(b)).map(([k, v]) => `${k}=${v}`).join('&');
                const signature = (0, node_crypto_1.createHash)('sha1').update(canonical + apiSecret).digest('hex');
                const form = new FormData();
                form.set('api_key', apiKey);
                form.set('timestamp', String(timestamp));
                form.set('folder', folder);
                form.set('public_id', publicId);
                form.set('type', type);
                form.set('signature', signature);
                form.set('file', new Blob([new Uint8Array(output)], { type: 'image/webp' }), 'image.webp');
                let cloudinaryResponse;
                try {
                    cloudinaryResponse = await fetch(`https://api.cloudinary.com/v1_1/${cloudName}/image/upload`, { method: 'POST', body: form });
                }
                catch (error) {
                    const message = error instanceof Error ? error.message : String(error);
                    console.error('[Cloudinary] Network request failed:', message);
                    res.status(502).json({
                        error: 'Cloudinary connection failed. Check the API server logs.',
                    });
                    return;
                }
                const responseText = await cloudinaryResponse.text();
                let result = {};
                try {
                    result = JSON.parse(responseText);
                }
                catch {
                    // Keep an empty result when Cloudinary does not return JSON.
                }
                if (!cloudinaryResponse.ok || !result.secure_url) {
                    const details = String(result.error?.message || `Cloudinary HTTP ${cloudinaryResponse.status}`).slice(0, 300);
                    console.error('[Cloudinary] Upload failed:', {
                        status: cloudinaryResponse.status,
                        details,
                    });
                    res.status(502).json({
                        error: 'Cloudinary image upload failed',
                        details,
                    });
                    return;
                }
                imageUrl = result.secure_url;
            }
            else {
                res.status(503).json({ error: 'Unsupported image storage provider' });
                return;
            }
            res.status(201).json({ imageUrl, objectPath, format: 'webp', sizeBytes: output.length, width: (await (0, sharp_1.default)(output).metadata()).width, height: (await (0, sharp_1.default)(output).metadata()).height });
            return;
        }
        if (req.method === 'POST' && req.path === '/v1/storage/download-url') {
            const objectPath = String(req.body?.objectPath || '');
            const allowedPrefix = `drivepro/${principal.uid}/`;
            if (!objectPath.startsWith(allowedPrefix) || objectPath.includes('..')) {
                res.status(403).json({ error: 'Storage object is outside your account scope' });
                return;
            }
            if (config_1.providerConfig.storage() === 'cloudinary') {
                const cloudName = process.env.CLOUDINARY_CLOUD_NAME || '';
                const apiKey = process.env.CLOUDINARY_API_KEY || '';
                const apiSecret = process.env.CLOUDINARY_API_SECRET || '';
                if (!cloudName || !apiKey || !apiSecret) {
                    res.status(503).json({ error: 'Cloudinary storage is not configured' });
                    return;
                }
                const fileName = objectPath.split('/').pop() || 'document';
                const format = fileName.includes('.') ? fileName.split('.').pop().toLowerCase() : 'bin';
                const publicId = objectPath.replace(/\.[^.]+$/, '');
                const timestamp = Math.floor(Date.now() / 1000);
                const expiresAt = timestamp + 300;
                const params = { attachment: true, expires_at: expiresAt, format, public_id: publicId, timestamp, type: 'authenticated' };
                const canonical = Object.entries(params).sort(([a], [b]) => a.localeCompare(b)).map(([key, value]) => `${key}=${value}`).join('&');
                const signature = (0, node_crypto_1.createHash)('sha1').update(canonical + apiSecret).digest('hex');
                const url = new URL(`https://api.cloudinary.com/v1_1/${cloudName}/raw/download`);
                for (const [key, value] of Object.entries(params))
                    url.searchParams.set(key, String(value));
                url.searchParams.set('api_key', apiKey);
                url.searchParams.set('signature', signature);
                res.status(200).json({ downloadUrl: url.toString(), expiresInSeconds: 300, fileName });
                return;
            }
            if (config_1.providerConfig.storage() === 's3') {
                const publicUrl = (0, s3_storage_1.s3PublicUrl)(objectPath);
                const downloadUrl = publicUrl || (0, s3_storage_1.presignS3Object)('GET', objectPath, 604800);
                res.status(200).json({ downloadUrl, permanent: Boolean(publicUrl), expiresInSeconds: publicUrl ? null : 604800 });
                return;
            }
            const file = (0, storage_1.getStorage)().bucket(process.env.FIREBASE_STORAGE_BUCKET || undefined).file(objectPath);
            const [exists] = await file.exists();
            if (!exists) {
                res.status(404).json({ error: 'Storage object not found' });
                return;
            }
            const [metadata] = await file.getMetadata();
            let token = String(metadata.metadata?.firebaseStorageDownloadTokens || '').split(',')[0];
            if (!token) {
                token = (0, node_crypto_1.randomUUID)();
                await file.setMetadata({ metadata: { ...(metadata.metadata || {}), firebaseStorageDownloadTokens: token } });
            }
            const bucketName = process.env.FIREBASE_STORAGE_BUCKET || file.bucket.name;
            const downloadUrl = `https://firebasestorage.googleapis.com/v0/b/${bucketName}/o/${encodeURIComponent(objectPath)}?alt=media&token=${token}`;
            res.status(200).json({ downloadUrl, permanent: true });
            return;
        }
        if (req.method === 'POST' && req.path === '/v1/storage/upload-signature') {
            const purpose = String(req.body?.purpose || '');
            const allowedPurposes = ['student-profile', 'instructor-profile', 'vehicle-image', 'success-story', 'school-logo', 'school-banner', 'certificate', 'document'];
            if (!allowedPurposes.includes(purpose)) {
                res.status(400).json({ error: 'Unsupported upload purpose' });
                return;
            }
            if (['vehicle-image', 'success-story', 'school-logo', 'school-banner', 'certificate', 'document'].includes(purpose) && principal.role !== 'admin') {
                res.status(403).json({ error: 'Admin role required' });
                return;
            }
            if (purpose === 'student-profile' && principal.role !== 'student' && principal.role !== 'admin') {
                res.status(403).json({ error: 'Student or admin role required' });
                return;
            }
            if (purpose === 'instructor-profile' && principal.role !== 'instructor' && principal.role !== 'admin') {
                res.status(403).json({ error: 'Instructor or admin role required' });
                return;
            }
            const extension = String(req.body?.extension || 'jpg').replace(/[^a-zA-Z0-9]/g, '').slice(0, 8) || 'bin';
            const objectPath = `drivepro/${principal.uid}/${purpose}/${(0, node_crypto_1.randomUUID)()}.${extension}`;
            const contentType = String(req.body?.contentType || 'application/octet-stream').slice(0, 100);
            if (config_1.providerConfig.storage() === 'cloudinary') {
                const cloudName = process.env.CLOUDINARY_CLOUD_NAME || '';
                const apiKey = process.env.CLOUDINARY_API_KEY || '';
                const apiSecret = process.env.CLOUDINARY_API_SECRET || '';
                if (!cloudName || !apiKey || !apiSecret) {
                    res.status(503).json({ error: 'Cloudinary is selected but credentials are not configured' });
                    return;
                }
                const timestamp = Math.floor(Date.now() / 1000);
                const folder = objectPath.substring(0, objectPath.lastIndexOf('/'));
                const publicId = objectPath.substring(objectPath.lastIndexOf('/') + 1).replace(/\.[^.]+$/, '');
                const deliveryType = ['certificate', 'document'].includes(purpose) ? 'authenticated' : 'upload';
                const params = { folder, public_id: publicId, timestamp, type: deliveryType };
                const canonical = Object.entries(params).sort(([a], [b]) => a.localeCompare(b)).map(([k, v]) => `${k}=${v}`).join('&');
                const signature = (0, node_crypto_1.createHash)('sha1').update(canonical + apiSecret).digest('hex');
                res.status(200).json({ provider: 'cloudinary', uploadUrl: `https://api.cloudinary.com/v1_1/${cloudName}/auto/upload`, cloudName, apiKey, timestamp, folder, publicId, type: deliveryType, signature, objectPath, contentType });
                return;
            }
            if (config_1.providerConfig.storage() === 's3') {
                const uploadUrl = (0, s3_storage_1.presignS3Object)('PUT', objectPath, 600, contentType);
                res.status(200).json({ provider: 's3', uploadUrl, objectPath, contentType, expiresAt: Date.now() + 600000 });
                return;
            }
            const bucketName = process.env.FIREBASE_STORAGE_BUCKET;
            if (bucketName)
                process.env.FIREBASE_STORAGE_BUCKET = bucketName;
            const file = (0, storage_1.getStorage)().bucket(bucketName || undefined).file(objectPath);
            const expires = Date.now() + 10 * 60 * 1000;
            const [uploadUrl] = await file.getSignedUrl({ version: 'v4', action: 'write', expires, contentType });
            res.status(200).json({ provider: 'firebase_storage', uploadUrl, objectPath, contentType, expiresAt: expires });
            return;
        }
        const store = await database();
        if (req.path === '/v1/recovery' && req.method === 'POST') {
            const uid = String(req.body?.uid || '');
            if (!uid || uid !== principal.uid) {
                res.status(403).json({ error: 'Recovery profile must belong to the signed-in user' });
                return;
            }
            const payload = safePayload(req.body);
            const recoveryData = { ...payload, uid, updatedAt: new Date().toISOString() };
            if (await store.get('recovery', uid))
                await store.update('recovery', uid, recoveryData);
            else
                await store.create('recovery', recoveryData, uid);
            const profile = await store.get('users', uid);
            await store.update('users', uid, { securityQuestionsSet: true, mustChangePassword: false, updatedAt: new Date().toISOString() });
            const email = String(profile?.email || '').toLowerCase();
            if (email) {
                const index = await store.get('login_index', email);
                const indexData = { email, uid, username: String(profile?.username || email.split('@')[0]).toLowerCase() };
                if (index)
                    await store.update('login_index', email, indexData);
                else
                    await store.create('login_index', indexData, email);
            }
            res.status(204).end();
            return;
        }
        if (req.path === '/v1/me' && req.method === 'GET') {
            const profile = await store.get('users', principal.uid);
            if (!profile || profile.active === false) {
                res.status(404).json({ error: 'Account profile is unavailable or disabled' });
                return;
            }
            res.status(200).json(profile);
            return;
        }
        if (req.path === '/v1/me/profile' && req.method === 'PATCH') {
            const account = await store.get('users', principal.uid);
            if (!account || account.active === false) {
                res.status(404).json({ error: 'Account profile is unavailable or disabled' });
                return;
            }
            const payload = safePayload(req.body);
            const patch = {};
            if (typeof payload.name === 'string') {
                const name = payload.name.trim();
                if (name.length < 2 || name.length > 120) {
                    res.status(400).json({ error: 'Name must be between 2 and 120 characters' });
                    return;
                }
                patch.name = name;
            }
            if (typeof payload.phone === 'string') {
                const phone = payload.phone.trim();
                if (phone && !/^[+0-9() .-]{7,25}$/.test(phone)) {
                    res.status(400).json({ error: 'Enter a valid phone number' });
                    return;
                }
                patch.phone = phone;
            }
            if (typeof payload.photoUrl === 'string') {
                if (payload.photoUrl.length > 2048 || (payload.photoUrl && !/^https:\/\//i.test(payload.photoUrl))) {
                    res.status(400).json({ error: 'Profile photo URL must be a valid HTTPS URL' });
                    return;
                }
                patch.photoUrl = payload.photoUrl;
            }
            if (!Object.keys(patch).length) {
                res.status(400).json({ error: 'No profile changes were supplied' });
                return;
            }
            patch.updatedAt = new Date().toISOString();
            await store.update('users', principal.uid, patch);
            const collection = principal.role === 'student' ? 'students' : principal.role === 'instructor' ? 'instructors' : '';
            if (collection) {
                const member = await store.get(collection, principal.uid);
                if (member)
                    await store.update(collection, principal.uid, patch);
            }
            if (principal.role === 'instructor' && ('name' in patch || 'photoUrl' in patch)) {
                const publicPatch = {};
                if ('name' in patch)
                    publicPatch.name = patch.name;
                if ('photoUrl' in patch)
                    publicPatch.photoUrl = patch.photoUrl;
                await store.update('public_instructors', principal.uid, publicPatch);
            }
            const authPatch = {};
            if (typeof patch.name === 'string')
                authPatch.displayName = patch.name;
            if (typeof patch.phone === 'string' && patch.phone.startsWith('+'))
                authPatch.phoneNumber = patch.phone;
            if (Object.keys(authPatch).length)
                await (0, auth_1.getAuth)().updateUser(principal.uid, authPatch);
            res.status(200).json({ status: 'updated' });
            return;
        }
        if (req.path === '/v1/me/location' && req.method === 'GET') {
            if (!principal.locationId) {
                res.status(404).json({ error: 'No assigned location' });
                return;
            }
            const location = await store.get('locations', principal.locationId);
            if (!location) {
                res.status(404).json({ error: 'Assigned location not found' });
                return;
            }
            res.status(200).json(location);
            return;
        }
        if (req.path === '/v1/admin/reset-password' && req.method === 'POST') {
            if (principal.role !== 'admin') {
                res.status(403).json({ error: 'Admin role required' });
                return;
            }
            const uid = String(req.body?.uid || '');
            const password = String(req.body?.password || '');
            if (!uid || password.length < 8) {
                res.status(400).json({ error: 'User ID and password (8+ chars) are required' });
                return;
            }
            const user = await store.get('users', uid);
            if (!user || (principal.locationId && user.locationId !== principal.locationId)) {
                res.status(404).json({ error: 'Account not found' });
                return;
            }
            await (0, auth_1.getAuth)().updateUser(uid, { password });
            await store.update('users', uid, { mustChangePassword: true, securityQuestionsSet: false, active: true, updatedAt: new Date().toISOString() });
            res.status(200).json({ status: 'reset' });
            return;
        }
        const deleteMemberMatch = req.path.match(/^\/v1\/admin\/(members|login-accounts)\/([^/]+)$/);
        if (deleteMemberMatch && req.method === 'DELETE') {
            if (principal.role !== 'admin') {
                res.status(403).json({ error: 'Admin role required' });
                return;
            }
            const kind = deleteMemberMatch[1];
            const uid = decodeURIComponent(deleteMemberMatch[2]);
            const user = await store.get('users', uid);
            if (!user || (principal.locationId && user.locationId !== principal.locationId)) {
                res.status(404).json({ error: 'Account not found' });
                return;
            }
            if (kind === 'members') {
                const role = String(req.query.role || user.role || '');
                if (role === 'student')
                    await store.remove('students', uid);
                if (role === 'instructor') {
                    await store.remove('instructors', uid);
                    await store.remove('public_instructors', uid);
                }
            }
            const email = String(req.query.email || user.email || '').toLowerCase();
            const username = String(req.query.username || user.username || '').toLowerCase();
            await store.remove('users', uid);
            if (email)
                await store.remove('login_index', email);
            if (username)
                await store.remove('login_index', username);
            await (0, auth_1.getAuth)().deleteUser(uid);
            res.status(204).end();
            return;
        }
        if (req.path === '/v1/school_settings/security' && req.method === 'PATCH') {
            if (principal.role !== 'admin') {
                res.status(403).json({ error: 'Admin role required' });
                return;
            }
            const payload = safePayload(req.body);
            const existing = await store.get('school_settings', 'security');
            const values = { ...payload, updatedAt: new Date().toISOString() };
            if (existing)
                await store.update('school_settings', 'security', values);
            else
                await store.create('school_settings', values, 'security');
            res.status(204).end();
            return;
        }
        if (req.path === '/v1/admin/accounts' && req.method === 'POST') {
            if (principal.role !== 'admin') {
                res.status(403).json({ error: 'Admin role required' });
                return;
            }
            const payload = { ...((req.body && typeof req.body === 'object' && !Array.isArray(req.body)) ? req.body : {}) };
            for (const key of ['id', 'schoolId', 'ownerId', 'createdAt', 'updatedAt'])
                delete payload[key];
            const role = String(payload.role || '');
            const name = String(payload.name || '').trim();
            const email = String(payload.email || '').trim().toLowerCase();
            const rawPhone = String(payload.phone || '').trim();
            const phone = rawPhone ? normalizeUkMobile(rawPhone) : '';
            const normalizedPhone = phone || '';
            const password = String(payload.password || '');
            const locationId = principal.locationId || String(payload.locationId || '');
            if (!['student', 'instructor', 'admin', 'location_admin'].includes(role) || !name || !email.includes('@') || password.length < 8) {
                res.status(400).json({ error: 'Role, name, valid email and temporary password (8+ chars) are required' });
                return;
            }
            if (rawPhone && !normalizedPhone) {
                res.status(400).json({ error: 'Enter a valid UK mobile number, for example 07123 456789.' });
                return;
            }
            if (role === 'admin' && principal.locationId) {
                res.status(403).json({ error: 'Location administrators cannot create main administrators' });
                return;
            }
            let created;
            try {
                created = await (0, auth_1.getAuth)().createUser({ email, password, displayName: name, ...(normalizedPhone ? { phoneNumber: normalizedPhone } : {}) });
            }
            catch (error) {
                res.status(409).json({ error: String(error).includes('already') ? 'An account already exists for this email' : 'Could not create authentication account' });
                return;
            }
            const uid = created.uid;
            const effectiveRole = role === 'location_admin' ? 'admin' : role;
            await (0, auth_1.getAuth)().setCustomUserClaims(uid, { role: effectiveRole, ...(role === 'location_admin' || locationId ? { locationId } : {}) });
            const extra = payload.extra && typeof payload.extra === 'object' ? payload.extra : {};
            const booking = payload.bookingRequest && typeof payload.bookingRequest === 'object' ? payload.bookingRequest : {};
            await store.create('users', { uid, name, email, username: email, phone: normalizedPhone, role, locationId,
                active: role !== 'student' || payload.activate === true, paymentStatus: role === 'student' ? (payload.activate === true ? 'paid' : 'pending') : 'not_required',
                mustChangePassword: true, securityQuestionsSet: false, createdAt: new Date().toISOString() }, uid);
            await store.create('login_index', { email, uid, username: email.split('@')[0] }, email);
            if (role === 'student') {
                const requestId = String(payload.bookingRequestId || '');
                const profile = { userId: uid, studentUserId: uid, name, email, phone: normalizedPhone,
                    course: String(extra.course || booking.course || ''), totalFee: Number(extra.totalFee || 0), paidFee: 0,
                    photoUrl: String(extra.photoUrl || ''), active: payload.activate === true, locationId, createdAt: new Date().toISOString() };
                await store.create('students', profile, uid);
                await deliverEventNotification(store, `student_registered_${uid}`, 'student_registration', [{ email, phone: normalizedPhone }], 'Welcome to DrivePro Driving School', `Hello ${name}, your student registration is complete.`);
                if (requestId)
                    await store.update('booking_requests', requestId, { studentUserId: uid, status: 'registration_created_pending_payment', updatedAt: new Date().toISOString() });
            }
            else if (role === 'instructor') {
                await store.create('instructors', { locationId, name, email, phone: normalizedPhone, ...extra, active: true, createdAt: new Date().toISOString() }, uid);
                const { photoUrl, bio, experienceYears, studentsTrained, achievements, assignedVehicleId, workingDays, workingHours, active } = extra;
                await store.create('public_instructors', { name, photoUrl: photoUrl || '', bio: bio || '', experienceYears: experienceYears || 0, studentsTrained: studentsTrained || 0, achievements: achievements || '', assignedVehicleId: assignedVehicleId || '', workingDays: workingDays || [], workingHours: workingHours || '', active: active !== false, locationId }, uid);
                await deliverEventNotification(store, `instructor_registered_${uid}`, 'instructor_registration', [{ email, phone: normalizedPhone }], 'Instructor registration confirmed', `Hello ${name}, your instructor registration is complete.`);
            }
            res.status(201).json({ uid, email, role, temporaryPassword: password });
            return;
        }
        const publicBookingConfirm = req.path.match(/^\/v1\/admin\/booking-requests\/([^/]+)\/confirm$/);
        if (publicBookingConfirm && req.method === 'POST') {
            if (principal.role !== 'admin') {
                res.status(403).json({ error: 'Admin role required' });
                return;
            }
            const requestId = decodeURIComponent(publicBookingConfirm[1]);
            const payload = safePayload(req.body);
            const amount = Number(payload.amount || 0);
            const instructorId = String(payload.instructorId || '');
            const vehicleId = String(payload.vehicleId || '');
            const startAt = new Date(String(payload.startAt || ''));
            const minutes = Math.max(1, Math.min(Number(payload.minutes || 60), 480));
            if (!Number.isFinite(amount) || amount <= 0 || !instructorId || !vehicleId || !Number.isFinite(startAt.getTime()) || startAt <= new Date()) {
                res.status(400).json({ error: 'Payment amount, instructor, vehicle and future lesson time are required' });
                return;
            }
            const request = await store.get('booking_requests', requestId);
            if (!request || (principal.locationId && request.locationId !== principal.locationId)) {
                res.status(404).json({ error: 'Booking request not found' });
                return;
            }
            const studentUid = String(request.studentUserId || '');
            if (!studentUid) {
                res.status(409).json({ error: 'Create the student account before confirming payment' });
                return;
            }
            if (!['pending_admin_contact', 'registration_created_pending_payment'].includes(String(request.status || ''))) {
                res.status(409).json({ error: 'This booking request is no longer pending' });
                return;
            }
            const student = await store.get('students', studentUid);
            if (!student || (principal.locationId && student.locationId !== principal.locationId)) {
                res.status(404).json({ error: 'Student profile not found' });
                return;
            }
            if (amount > Number(student.totalFee || 0) - Number(student.paidFee || 0) + 0.000001) {
                res.status(409).json({ error: 'Payment exceeds the student pending balance' });
                return;
            }
            const lockIds = [`global__instructor__${instructorId}`, `global__vehicle__${vehicleId}`].sort();
            const acquired = [];
            try {
                for (const lockId of lockIds) {
                    const prior = await store.get('schedule_locks', lockId);
                    if (prior) {
                        const age = Date.now() - new Date(String(prior.createdAt || '')).getTime();
                        if (Number.isFinite(age) && age < 10 * 60 * 1000) {
                            res.status(409).json({ error: 'Instructor or vehicle schedule is being updated. Retry shortly.' });
                            return;
                        }
                        await store.remove('schedule_locks', lockId);
                    }
                    try {
                        await store.create('schedule_locks', { createdAt: new Date().toISOString() }, lockId);
                    }
                    catch {
                        res.status(409).json({ error: 'Instructor or vehicle schedule is being updated. Retry shortly.' });
                        return;
                    }
                    acquired.push(lockId);
                }
                const endAt = new Date(startAt.getTime() + minutes * 60000);
                const [bookedRows, scheduledRows] = await Promise.all([store.list('booking_slots', { limit: 500 }), store.list('schedule_slots', { limit: 500 })]);
                for (const row of [...bookedRows, ...scheduledRows]) {
                    const d = row.data;
                    if (d.status !== 'booked')
                        continue;
                    const otherStart = new Date(String(d.startAt || ''));
                    const otherEnd = new Date(otherStart.getTime() + Number(d.durationMinutes || 60) * 60000);
                    if (!Number.isFinite(otherStart.getTime()) || startAt >= otherEnd || otherStart >= endAt)
                        continue;
                    if (String(d.instructorId || '') === instructorId || String(d.vehicleId || '') === vehicleId) {
                        res.status(409).json({ error: 'That instructor or vehicle already has an overlapping booking' });
                        return;
                    }
                }
                const stamp = startAt.getTime();
                const slotId = `${instructorId}_${stamp}`;
                const vehicleSlotId = `v_${vehicleId}_${stamp}`;
                const booked = { ...(principal.locationId ? { locationId: principal.locationId } : {}), instructorId, vehicleId, startAt: startAt.toISOString(), durationMinutes: minutes, status: 'booked', bookingRequestId: requestId, studentUserId: studentUid };
                await store.create('booking_slots', { ...booked, kind: 'instructor' }, slotId);
                await store.create('booking_slots', { ...booked, kind: 'vehicle' }, vehicleSlotId);
                const paymentId = await store.recordPayment({ studentId: studentUid, amount, payment: { studentUserId: studentUid, studentName: String(request.name || student.name || ''), locationId: String(student.locationId || principal.locationId || ''), amount, currency: 'GBP', method: String(payload.method || 'manual'), reference: String(payload.reference || ''), status: 'paid', paidAt: new Date().toISOString() } });
                await store.update('students', studentUid, { active: true, assignedInstructorId: instructorId, assignedInstructorName: String(payload.instructorName || ''), assignedVehicleId: vehicleId, assignedVehicleRegistration: String(payload.vehicleRegistration || ''), updatedAt: new Date().toISOString() });
                await store.update('users', studentUid, { active: true, paymentStatus: 'paid', updatedAt: new Date().toISOString() });
                await store.update('booking_requests', requestId, { status: 'confirmed', paymentStatus: 'paid', paidAmount: amount, instructorId, instructorName: String(payload.instructorName || ''), vehicleId, vehicleRegistration: String(payload.vehicleRegistration || ''), slotId, vehicleSlotId, startAt: startAt.toISOString(), durationMinutes: minutes, paymentConfirmedBy: principal.uid, paymentConfirmedAt: new Date().toISOString(), confirmedAt: new Date().toISOString(), updatedAt: new Date().toISOString() });
                const lessonId = await store.create('lessons', { studentId: studentUid, studentUserId: studentUid, studentName: String(request.name || student.name || ''), instructorId, instructorUserId: instructorId, instructorName: String(payload.instructorName || ''), vehicleId, vehicleRegistration: String(payload.vehicleRegistration || ''), startAt: startAt.toISOString(), durationMinutes: minutes, notes: 'Initial lesson created from confirmed booking.', locationId: String(student.locationId || principal.locationId || ''), status: 'scheduled' });
                const updatedStudent = await store.get('students', studentUid);
                const remainingBalance = Math.max(0, Number(updatedStudent?.totalFee || 0) - Number(updatedStudent?.paidFee || 0));
                await deliverEventNotification(store, `payment_received_${paymentId}`, 'payment_received', [{ email: String(student.email || request.email || ''), phone: String(student.phone || request.phone || '') }], 'DrivePro payment receipt', `Payment received: £${amount.toFixed(2)}. Remaining course balance: £${remainingBalance.toFixed(2)}.`, { paymentId, studentId: studentUid, amount, remainingBalance, currency: 'GBP' });
                const instructor = await store.get('instructors', instructorId);
                await deliverEventNotification(store, `student_assigned_${studentUid}_${instructorId}`, 'student_assigned', [
                    { email: String(instructor?.email || ''), phone: String(instructor?.phone || '') },
                    { email: String(student.email || request.email || ''), phone: String(student.phone || request.phone || '') },
                ].filter(r => r.email || r.phone), 'A student has been assigned to you', `${String(request.name || student.name || 'A student')} has been assigned to you. Sign in to view their profile and schedule.`, { studentId: studentUid, instructorId });
                res.status(200).json({ requestId, studentUid, lessonId, paymentId, status: 'confirmed' });
                return;
            }
            finally {
                for (const lockId of acquired.reverse())
                    await store.remove('schedule_locks', lockId).catch(() => undefined);
            }
        }
        if (req.path === '/v1/payments/record' && req.method === 'POST') {
            if (principal.role !== 'admin') {
                res.status(403).json({ error: 'Admin role required' });
                return;
            }
            const payload = safePayload(req.body);
            const studentId = String(payload.studentId || '');
            const amount = Number(payload.amount || 0);
            if (!studentId || !Number.isFinite(amount) || amount <= 0) {
                res.status(400).json({ error: 'A student and positive payment amount are required' });
                return;
            }
            const student = await store.get('students', studentId);
            if (!student || (principal.locationId && student.locationId !== principal.locationId)) {
                res.status(404).json({ error: 'Student not found' });
                return;
            }
            const paymentId = await store.recordPayment({ studentId, amount, payment: {
                    studentName: String(payload.studentName || student.name || ''), studentUserId: studentId, amount, currency: 'GBP', method: String(payload.method || 'cash'),
                    receiptNo: String(payload.receiptNo || ''), notes: String(payload.notes || ''), paidAt: new Date().toISOString(),
                    status: 'paid', locationId: String(student.locationId || '')
                } });
            const afterPayment = await store.get('students', studentId);
            const remaining = Math.max(0, Number(afterPayment?.totalFee || 0) - Number(afterPayment?.paidFee || 0));
            const message = `Payment received: £${amount.toFixed(2)}. Remaining course balance: £${remaining.toFixed(2)}. Receipt: ${String(payload.receiptNo || paymentId)}.`;
            await deliverEventNotification(store, `payment_received_${paymentId}`, 'payment_received', [
                { email: String(student.email || ''), phone: String(student.phone || '') },
                { email: String(payload.payerEmail || ''), phone: String(payload.payerPhone || '') }
            ].filter(r => r.email || r.phone), 'DrivePro payment receipt', message, { paymentId, studentId, amount, currency: 'GBP', remainingBalance: remaining });
            res.status(201).json({ id: paymentId, status: 'paid' });
            return;
        }
        // Provider-neutral scheduling commands. All client schedule mutations use this API
        // when API mode is enabled; location-admin records remain location-scoped.
        if (req.path.startsWith('/v1/scheduling/') && req.path !== '/v1/scheduling/create-slot' && req.method === 'POST') {
            const action = req.path.split('/').pop() || '';
            if (action === 'book' ? !['admin', 'student'].includes(principal.role) : action === 'complete-slot' ? !['admin', 'instructor'].includes(principal.role) : principal.role !== 'admin') {
                res.status(403).json({ error: 'Role is not allowed to perform this scheduling action' });
                return;
            }
            const payload = safePayload(req.body);
            const now = new Date().toISOString();
            let lockSlotId = String(payload.slotId || '');
            if (action === 'confirm-booking' || action === 'cancel-booking') {
                const bookingForLock = await store.get('slot_bookings', String(payload.bookingId || ''));
                if (!bookingForLock || (principal.locationId && bookingForLock.locationId !== principal.locationId)) {
                    res.status(404).json({ error: 'Booking not found' });
                    return;
                }
                lockSlotId = String(bookingForLock.slotId || '');
            }
            if (!lockSlotId) {
                res.status(400).json({ error: 'slotId or bookingId is required' });
                return;
            }
            const lockId = `global__${lockSlotId}`;
            const priorLock = await store.get('schedule_locks', lockId);
            if (priorLock) {
                const lockTime = new Date(String(priorLock.createdAt || '')).getTime();
                if (Number.isFinite(lockTime) && Date.now() - lockTime < 10 * 60 * 1000) {
                    res.status(409).json({ error: 'This slot is being updated by another request. Please retry.' });
                    return;
                }
                await store.remove('schedule_locks', lockId);
            }
            try {
                await store.create('schedule_locks', { slotId: lockSlotId, createdAt: now }, lockId);
            }
            catch {
                res.status(409).json({ error: 'This slot is being updated by another request. Please retry.' });
                return;
            }
            try {
                const getScopedRecord = async (collection, id) => {
                    const record = await store.get(collection, id);
                    if (!record || (principal.locationId && record.locationId !== principal.locationId))
                        throw Object.assign(new Error('Record not found'), { status: 404 });
                    return record;
                };
                if (action === 'book') {
                    const slotId = String(payload.slotId || '');
                    const slot = await getScopedRecord('schedule_slots', slotId);
                    const start = new Date(String(slot.startAt || ''));
                    if (slot.status !== 'available' || !Number.isFinite(start.getTime()) || start <= new Date()) {
                        res.status(409).json({ error: 'This slot is no longer available' });
                        return;
                    }
                    const bookingId = (0, node_crypto_1.randomUUID)();
                    await store.create('slot_bookings', { ...payload, slotId,
                        startAt: start.toISOString(), durationMinutes: Number(slot.durationMinutes || 60), location: slot.location || '',
                        vehicleName: slot.vehicleName || '', instructorId: slot.instructorId || '', instructorName: slot.instructorName || '',
                        courseName: slot.courseName || '', locationId: slot.locationId || '', status: 'pending', createdAt: now }, bookingId);
                    res.status(201).json({ id: bookingId, status: 'pending' });
                    return;
                }
                if (action === 'confirm-booking') {
                    const bookingId = String(payload.bookingId || '');
                    const booking = await getScopedRecord('slot_bookings', bookingId);
                    if (booking.status !== 'pending') {
                        res.status(409).json({ error: 'Only pending bookings can be confirmed' });
                        return;
                    }
                    const slotId = String(booking.slotId || '');
                    const slot = await getScopedRecord('schedule_slots', slotId);
                    const slotStartValue = slot.startAt;
                    const start = slotStartValue &&
                        typeof slotStartValue === 'object' &&
                        'toDate' in slotStartValue &&
                        typeof slotStartValue.toDate === 'function'
                        ? slotStartValue.toDate()
                        : new Date(String(slotStartValue || ''));
                    if (slot.status !== 'available' || !Number.isFinite(start.getTime()) || start <= new Date()) {
                        res.status(409).json({ error: 'Slot is no longer available' });
                        return;
                    }
                    let lessonId = '';
                    if (String(booking.studentId || '')) {
                        lessonId = (0, node_crypto_1.randomUUID)();
                        await store.create('lessons', { studentId: booking.studentId, studentName: booking.name || '',
                            studentUserId: booking.studentUserId || '', instructorId: booking.instructorId || '', instructorName: booking.instructorName || '',
                            instructorUserId: booking.instructorId || '', vehicleId: slot.vehicleId || '', vehicleRegistration: booking.vehicleName || '',
                            startAt: start.toISOString(), durationMinutes: Number(booking.durationMinutes || 60), notes: `Booked slot at ${String(booking.location || '')}`,
                            locationId: slot.locationId || '', status: 'scheduled', createdAt: now, updatedAt: now }, lessonId);
                    }
                    await store.update('schedule_slots', slotId, { status: 'booked', bookingId, updatedAt: now });
                    await store.update('slot_bookings', bookingId, { status: 'confirmed', lessonId, confirmedAt: now, updatedAt: now });
                    res.status(200).json({ bookingId, lessonId, status: 'confirmed' });
                    return;
                }
                if (action === 'cancel-booking') {
                    const bookingId = String(payload.bookingId || '');
                    const booking = await getScopedRecord('slot_bookings', bookingId);
                    const slotId = String(booking.slotId || '');
                    const slot = await getScopedRecord('schedule_slots', slotId);
                    const reopen = payload.reopen === true && new Date(String(slot.startAt || '')) > new Date();
                    await store.update('slot_bookings', bookingId, { status: 'cancelled', cancelReason: 'Cancelled by the school', updatedAt: now });
                    if (String(slot.bookingId || '') === bookingId)
                        await store.update('schedule_slots', slotId, { status: reopen ? 'available' : 'cancelled', bookingId: '', updatedAt: now });
                    if (booking.lessonId)
                        await store.update('lessons', String(booking.lessonId), { status: 'cancelled', updatedAt: now });
                    res.status(200).json({ status: 'cancelled' });
                    return;
                }
                if (action === 'cancel-slot' || action === 'complete-slot') {
                    const slotId = String(payload.slotId || '');
                    const slot = await getScopedRecord('schedule_slots', slotId);
                    if (action === 'complete-slot' && principal.role === 'instructor' && String(slot.instructorUserId || slot.instructorId || '') !== principal.uid) {
                        res.status(403).json({ error: 'You can only complete your own slots' });
                        return;
                    }
                    const bookingId = String(slot.bookingId || '');
                    const booking = bookingId ? await store.get('slot_bookings', bookingId) : null;
                    const status = action === 'cancel-slot' ? 'cancelled' : 'completed';
                    await store.update('schedule_slots', slotId, { status, updatedAt: now });
                    if (booking) {
                        await store.update('slot_bookings', bookingId, action === 'cancel-slot' ? { status: 'cancelled', cancelReason: 'Slot cancelled by the school', updatedAt: now } : { updatedAt: now });
                        if (booking.lessonId)
                            await store.update('lessons', String(booking.lessonId), { status, updatedAt: now });
                    }
                    res.status(200).json({ status });
                    return;
                }
                res.status(404).json({ error: 'Unknown scheduling action' });
                return;
            }
            finally {
                await store.remove('schedule_locks', lockId).catch(() => undefined);
            }
        }
        if (req.path === '/v1/scheduling/create-slot' && req.method === 'POST') {
            if (principal.role !== 'admin') {
                res.status(403).json({ error: 'Admin role required' });
                return;
            }
            const payload = safePayload(req.body);
            const startAt = new Date(String(payload.startAt || ''));
            const durationMinutes = Math.max(1, Math.min(Number(payload.durationMinutes || 60), 480));
            const instructorId = String(payload.instructorId || '');
            const vehicleId = String(payload.vehicleId || '');
            if (!Number.isFinite(startAt.getTime()) || startAt <= new Date() || !instructorId || !vehicleId) {
                res.status(400).json({ error: 'A future start time, instructor and vehicle are required' });
                return;
            }
            const lockIds = [`global__instructor__${instructorId}`, `global__vehicle__${vehicleId}`].sort();
            const acquired = [];
            try {
                for (const lockId of lockIds) {
                    const existingLock = await store.get('schedule_locks', lockId);
                    if (existingLock) {
                        const lockTime = new Date(String(existingLock.createdAt || '')).getTime();
                        if (Number.isFinite(lockTime) && Date.now() - lockTime < 10 * 60 * 1000) {
                            res.status(409).json({ error: 'Instructor or vehicle schedule is being updated. Retry shortly.' });
                            return;
                        }
                        await store.remove('schedule_locks', lockId);
                    }
                    try {
                        await store.create('schedule_locks', { createdAt: new Date().toISOString() }, lockId);
                    }
                    catch {
                        res.status(409).json({ error: 'Instructor or vehicle schedule is being updated. Retry shortly.' });
                        return;
                    }
                    acquired.push(lockId);
                }
                const existingSlots = await store.list('schedule_slots', { limit: 500 });
                const endAt = new Date(startAt.getTime() + durationMinutes * 60000);
                for (const row of existingSlots) {
                    const other = row.data;
                    if (other.status === 'cancelled')
                        continue;
                    const otherStart = new Date(String(other.startAt || ''));
                    const otherEnd = new Date(otherStart.getTime() + Number(other.durationMinutes || 60) * 60000);
                    if (!Number.isFinite(otherStart.getTime()))
                        continue;
                    if (startAt < otherEnd && otherStart < endAt && (String(other.instructorId || '') === instructorId || String(other.vehicleId || '') === vehicleId)) {
                        res.status(409).json({ error: String(other.instructorId || '') === instructorId ? 'Instructor already has an overlapping slot' : 'Vehicle already has an overlapping slot' });
                        return;
                    }
                }
                const id = await store.create('schedule_slots', { ...payload, ...(principal.locationId ? { locationId: principal.locationId } : {}), startAt: startAt.toISOString(), durationMinutes,
                    status: 'available', bookingId: '', createdBy: principal.uid, createdAt: new Date().toISOString(), updatedAt: new Date().toISOString() });
                res.status(201).json({ id });
                return;
            }
            finally {
                for (const lockId of acquired.reverse())
                    await store.remove('schedule_locks', lockId).catch(() => undefined);
            }
        }
        // Provider-neutral, location-scoped backup. Snapshot rows are stored separately
        // to avoid Firestore's 1 MiB document limit; the same contract works on PostgreSQL.
        if (req.path === '/v1/backups' && req.method === 'POST') {
            if (principal.role !== 'admin') {
                res.status(403).json({ error: 'Admin role required' });
                return;
            }
            const backupId = (0, node_crypto_1.randomUUID)();
            const backupCollections = [...collections].filter(c => !['backup_manifests', 'backup_records', 'notification_logs', 'users', 'login_index', 'recovery'].includes(c));
            const counts = {};
            let totalRecords = 0;
            const maxRecords = Math.min(Math.max(Number(process.env.BACKUP_MAX_RECORDS || 100000), 1), 500000);
            const manifestBase = { ...(principal.locationId ? { locationId: principal.locationId } : {}), backupId, createdAt: new Date().toISOString(),
                createdBy: principal.uid, databaseProvider: config_1.providerConfig.database(), counts, totalRecords,
                status: 'running', includesBinaryAssets: false, formatVersion: 2 };
            await store.create('backup_manifests', manifestBase, backupId);
            try {
                for (const name of backupCollections) {
                    let offset = 0;
                    let collectionCount = 0;
                    while (true) {
                        const rows = await store.list(name, { locationId: principal.locationId || undefined, limit: 500, offset });
                        if (rows.length === 0)
                            break;
                        for (const row of rows) {
                            if (totalRecords >= maxRecords)
                                throw Object.assign(new Error(`Backup exceeded BACKUP_MAX_RECORDS=${maxRecords}; increase the configured safety limit and retry.`), { status: 413 });
                            const recordId = `${backupId}__${name}__${row.id}`;
                            await store.create('backup_records', { ...(principal.locationId ? { locationId: principal.locationId } : {}), ownerId: backupId, backupId, sourceCollection: name, sourceId: row.id, payload: row.data }, recordId);
                            collectionCount++;
                            totalRecords++;
                        }
                        offset += rows.length;
                        if (rows.length < 500)
                            break;
                    }
                    counts[name] = collectionCount;
                }
                const manifest = { ...manifestBase, counts, totalRecords, status: 'completed', completedAt: new Date().toISOString() };
                await store.update('backup_manifests', backupId, manifest);
                res.status(201).json({ ...manifest, id: backupId, truncatedCollections: [] });
                return;
            }
            catch (backupError) {
                await store.update('backup_manifests', backupId, { ...manifestBase, counts, totalRecords, status: 'failed',
                    failedAt: new Date().toISOString(), failure: String(backupError).slice(0, 300) });
                throw backupError;
            }
        }
        if (req.path === '/v1/backups' && req.method === 'GET') {
            if (principal.role !== 'admin') {
                res.status(403).json({ error: 'Admin role required' });
                return;
            }
            const rows = await store.list('backup_manifests', { limit: 50 });
            res.status(200).json({ data: rows.map(r => ({ id: r.id, ...r.data })) });
            return;
        }
        const certificateDownloadMatch = req.path.match(/^\/v1\/certificates\/([^/]+)\/download$/);
        if (certificateDownloadMatch && req.method === 'GET') {
            const certificateId = decodeURIComponent(certificateDownloadMatch[1]);
            const certificate = await store.get('certificates', certificateId);
            if (!certificate || (principal.role === 'admin' && principal.locationId && certificate.locationId !== principal.locationId)) {
                res.status(404).json({ error: 'Certificate not found' });
                return;
            }
            if (principal.role !== 'admin') {
                if (principal.role !== 'student') {
                    res.status(403).json({ error: 'Certificate access is not allowed' });
                    return;
                }
                const student = await store.get('students', String(certificate.studentId || ''));
                const ownerUid = String(student?.userId || student?.studentUid || student?.uid || '');
                if (!student || ownerUid !== principal.uid) {
                    res.status(403).json({ error: 'Certificate belongs to another student' });
                    return;
                }
            }
            const objectPath = String(certificate.objectPath || '');
            if (!objectPath.startsWith('drivepro/') || objectPath.includes('..')) {
                res.status(403).json({ error: 'Invalid private certificate path' });
                return;
            }
            if (config_1.providerConfig.storage() === 'cloudinary') {
                const cloudName = process.env.CLOUDINARY_CLOUD_NAME || '';
                const apiKey = process.env.CLOUDINARY_API_KEY || '';
                const apiSecret = process.env.CLOUDINARY_API_SECRET || '';
                if (!cloudName || !apiKey || !apiSecret) {
                    res.status(503).json({ error: 'Cloudinary certificate delivery is not configured' });
                    return;
                }
                const fileName = String(certificate.fileName || 'certificate.pdf');
                const format = fileName.includes('.') ? fileName.split('.').pop().toLowerCase() : 'pdf';
                const publicId = objectPath.replace(/\.[^.]+$/, '');
                const timestamp = Math.floor(Date.now() / 1000);
                const expiresAt = timestamp + 300;
                const params = { attachment: true, expires_at: expiresAt, format, public_id: publicId, timestamp, type: 'authenticated' };
                const canonical = Object.entries(params).sort(([a], [b]) => a.localeCompare(b)).map(([key, value]) => `${key}=${value}`).join('&');
                const signature = (0, node_crypto_1.createHash)('sha1').update(canonical + apiSecret).digest('hex');
                const url = new URL(`https://api.cloudinary.com/v1_1/${cloudName}/raw/download`);
                for (const [key, value] of Object.entries(params))
                    url.searchParams.set(key, String(value));
                url.searchParams.set('api_key', apiKey);
                url.searchParams.set('signature', signature);
                res.status(200).json({ downloadUrl: url.toString(), expiresInSeconds: 300, fileName });
                return;
            }
            if (config_1.providerConfig.storage() === 's3') {
                const downloadUrl = (0, s3_storage_1.presignS3Object)('GET', objectPath, 300);
                res.status(200).json({ downloadUrl, expiresInSeconds: 300, fileName: String(certificate.fileName || 'certificate.pdf') });
                return;
            }
            const bucket = (0, storage_1.getStorage)().bucket(process.env.FIREBASE_STORAGE_BUCKET || undefined);
            const file = bucket.file(objectPath);
            const [exists] = await file.exists();
            if (!exists) {
                res.status(404).json({ error: 'Certificate file is missing from storage' });
                return;
            }
            const [downloadUrl] = await file.getSignedUrl({ version: 'v4', action: 'read', expires: Date.now() + 5 * 60 * 1000 });
            res.status(200).json({ downloadUrl, expiresInSeconds: 300, fileName: String(certificate.fileName || 'certificate.pdf') });
            return;
        }
        const restoreMatch = req.path.match(/^\/v1\/backups\/([^/]+)\/restore$/);
        if (restoreMatch && req.method === 'POST') {
            if (principal.role !== 'admin') {
                res.status(403).json({ error: 'Admin role required' });
                return;
            }
            const backupId = decodeURIComponent(restoreMatch[1]);
            const manifest = await store.get('backup_manifests', backupId);
            if (!manifest || (principal.locationId && manifest.locationId !== principal.locationId)) {
                res.status(404).json({ error: 'Backup not found for this school/location' });
                return;
            }
            if (manifest.status !== 'completed') {
                res.status(409).json({ error: 'Only completed backups can be restored' });
                return;
            }
            let restored = 0;
            let offset = 0;
            while (true) {
                const saved = await store.list('backup_records', { locationId: principal.locationId || undefined, ownerId: backupId, limit: 500, offset });
                if (!saved.length)
                    break;
                for (const row of saved) {
                    const collection = String(row.data.sourceCollection || '');
                    const sourceId = String(row.data.sourceId || '');
                    const payload = row.data.payload;
                    if (!collections.has(collection) || ['backup_manifests', 'backup_records', 'notification_logs', 'users', 'login_index', 'recovery'].includes(collection) || !sourceId || !payload || typeof payload !== 'object')
                        continue;
                    const record = payload;
                    if ((principal.locationId && record.locationId !== principal.locationId))
                        continue;
                    const existing = await store.get(collection, sourceId);
                    if (existing)
                        await store.update(collection, sourceId, record);
                    else
                        await store.create(collection, record, sourceId);
                    restored++;
                }
                offset += saved.length;
                if (saved.length < 500)
                    break;
            }
            res.status(200).json({ backupId, documentsRestored: restored, warning: 'Restore merges records by ID and does not delete newer records. Binary assets are not included.' });
            return;
        }
        const parts = req.path.replace(/^\/+|\/+$/g, '').split('/');
        if (parts[0] !== 'v1' || !parts[1] || !collections.has(parts[1])) {
            res.status(404).json({ error: 'Route not found' });
            return;
        }
        const collection = parts[1];
        const id = parts[2];
        if (!allowed(principal, collection, req.method, id)) {
            res.status(403).json({ error: 'Role is not allowed to perform this operation' });
            return;
        }
        if (req.method === 'GET' && id) {
            const record = await store.get(collection, id);
            if (!record) {
                res.status(404).json({ error: 'Record not found' });
                return;
            }
            if (principal.role === 'admin' && principal.locationId && record.locationId !== principal.locationId) {
                res.status(403).json({ error: 'Record belongs to another location' });
                return;
            }
            if (principal.role === 'instructor') {
                const assigned = String(record.assignedInstructorId || record.instructorUid || '');
                if ((collection === 'instructors' ? id !== principal.uid : assigned !== principal.uid)) {
                    res.status(403).json({ error: 'Record is not assigned to this instructor' });
                    return;
                }
            }
            else if (principal.role === 'student') {
                const owner = String(record.userId || record.studentUid || record.studentId || record.ownerId || '');
                if (owner !== principal.uid) {
                    res.status(403).json({ error: 'Record is outside your access scope' });
                    return;
                }
            }
            res.status(200).json(record);
            return;
        }
        if (req.method === 'GET') {
            const limit = Math.min(Math.max(Number(req.query.limit || 100), 1), 500);
            const requestedLocationId = typeof req.query.locationId === 'string'
                ? req.query.locationId.trim()
                : '';
            const effectiveLocationId = principal.locationId ||
                (principal.role === 'admin'
                    ? (requestedLocationId || undefined)
                    : undefined);
            const rows = await store.list(collection, {
                locationId: effectiveLocationId,
                limit,
            });
            if (principal.role === 'admin') {
                res.status(200).json(rows);
                return;
            }
            if (principal.role === 'instructor' && ['lessons', 'attendance', 'schedule_slots', 'slot_bookings', 'students', 'instructors', 'instructor_payouts', 'notifications', 'reminders'].includes(collection)) {
                const scoped = rows.filter(row => {
                    const d = row.data;
                    if (collection === 'students')
                        return String(d.assignedInstructorId || d.instructorUid || '') === principal.uid;
                    if (collection === 'instructors')
                        return row.id === principal.uid;
                    if (collection === 'notifications' || collection === 'reminders') {
                        const owner = String(d.userId || d.recipientUserId || d.recipientUid || d.ownerId || '');
                        const audience = String(d.audience || d.recipientRole || '').toLowerCase();
                        return owner === principal.uid || ['all', 'instructors', 'instructor'].includes(audience) ||
                            String(d.instructorId || d.instructorUid || d.instructorUserId || '') === principal.uid;
                    }
                    return String(d.instructorUserId || d.instructorUid || d.instructorId || d.assignedInstructorId || '') === principal.uid;
                });
                res.status(200).json(scoped);
                return;
            }
            if (principal.role === 'student' && ['students', 'lessons', 'attendance', 'payments', 'bookings', 'slot_bookings', 'schedule_slots', 'reminders', 'certificates', 'notifications'].includes(collection)) {
                if (collection === 'certificates') {
                    // Certificate.studentId stores the student document ID, not the
                    // authenticated user's UID. Resolve the student's own records first.
                    const studentRows = await store.list('students', {
                        locationId: principal.locationId || undefined,
                        limit: 500
                    });
                    const ownedStudentIds = new Set(studentRows
                        .filter(row => String(row.data.userId || row.data.studentUid || row.data.uid || '') === principal.uid)
                        .map(row => row.id));
                    const scopedCertificates = rows.filter(row => ownedStudentIds.has(String(row.data.studentId || '')) &&
                        true);
                    res.status(200).json(scopedCertificates);
                    return;
                }
                const scoped = rows.filter(row => {
                    const d = row.data;
                    if (collection === 'schedule_slots')
                        return d.status !== 'cancelled';
                    if (collection === 'students')
                        return String(d.userId || d.studentUserId || d.studentUid || '') === principal.uid;
                    if (collection === 'notifications' || collection === 'reminders') {
                        const owner = String(d.userId || d.studentUserId || d.studentUid || d.recipientUserId || d.recipientUid || d.ownerId || '');
                        const audience = String(d.audience || d.recipientRole || '').toLowerCase();
                        return owner === principal.uid || ['all', 'students', 'student'].includes(audience);
                    }
                    return [d.studentUserId, d.studentUid, d.userId, d.studentId, d.ownerId].some(v => String(v || '') === principal.uid);
                });
                res.status(200).json(scoped);
                return;
            }
            res.status(403).json({ error: 'List access is not allowed for this role' });
            return;
        }
        if (req.method === 'POST') {
            const payload = safePayload(req.body);
            const data = { ...payload, createdBy: principal.uid, ...(principal.locationId ? { locationId: principal.locationId } : {}) };
            if (collection === 'lessons' && principal.role === 'instructor') {
                const studentId = String(payload.studentId || '');
                const student = studentId ? await store.get('students', studentId) : null;
                if (!student || String(student.assignedInstructorId || '') !== principal.uid) {
                    res.status(403).json({ error: 'Lessons can only be created for assigned students' });
                    return;
                }
                data.instructorId = principal.uid;
                data.instructorUserId = principal.uid;
                const instructor = await store.get('instructors', principal.uid);
                data.instructorName = String(instructor?.name || data.instructorName || '');
            }
            if (collection === 'attendance' && principal.role === 'instructor') {
                const studentId = String(payload.studentId || '');
                if (!studentId) {
                    res.status(400).json({ error: 'studentId is required for attendance' });
                    return;
                }
                const student = await store.get('students', studentId);
                if (!student || String(student.assignedInstructorId || '') !== principal.uid) {
                    res.status(403).json({ error: 'Attendance can only be marked for an assigned student' });
                    return;
                }
                data.instructorUid = principal.uid;
            }
            if (collection === 'certificates') {
                if (principal.role !== 'admin') {
                    res.status(403).json({ error: 'Admin role required to issue certificates' });
                    return;
                }
                const studentId = String(payload.studentId || '');
                if (!studentId || !String(payload.objectPath || '').startsWith(`drivepro/${principal.uid}/certificate/`)) {
                    res.status(400).json({ error: 'A student and private certificate uploaded by this admin are required' });
                    return;
                }
                const student = await store.get('students', studentId);
                if (!student || student.courseCompleted !== true || (principal.locationId && student.locationId !== principal.locationId)) {
                    res.status(409).json({ error: 'Student must belong to this location and have courseCompleted=true' });
                    return;
                }
                Object.assign(data, { studentId, studentName: String(student.name || ''), course: String(student.course || ''),
                    issuedAt: new Date().toISOString(), status: 'issued', storageProvider: config_1.providerConfig.storage() });
            }
            const lessonLocks = [];
            if (collection === 'lessons') {
                const start = new Date(String(data.startAt || ''));
                const instructorId = String(data.instructorId || '');
                const vehicleId = String(data.vehicleId || '');
                if (!Number.isFinite(start.getTime()) || start <= new Date() || !instructorId) {
                    res.status(400).json({ error: 'A future lesson time and instructor are required' });
                    return;
                }
                const lockIds = [`global__instructor__${instructorId}`, ...(vehicleId ? [`global__vehicle__${vehicleId}`] : [])].sort();
                for (const lockId of lockIds) {
                    const prior = await store.get('schedule_locks', lockId);
                    if (prior) {
                        const age = Date.now() - new Date(String(prior.createdAt || '')).getTime();
                        if (Number.isFinite(age) && age < 10 * 60 * 1000) {
                            for (const held of lessonLocks)
                                await store.remove('schedule_locks', held);
                            res.status(409).json({ error: 'Instructor or vehicle schedule is being updated. Retry shortly.' });
                            return;
                        }
                        await store.remove('schedule_locks', lockId);
                    }
                    try {
                        await store.create('schedule_locks', { createdAt: new Date().toISOString() }, lockId);
                        lessonLocks.push(lockId);
                    }
                    catch {
                        for (const held of lessonLocks)
                            await store.remove('schedule_locks', held);
                        res.status(409).json({ error: 'Instructor or vehicle schedule is being updated. Retry shortly.' });
                        return;
                    }
                }
                const [bookedRows, scheduleRows] = await Promise.all([store.list('booking_slots', { locationId: principal.locationId || undefined, limit: 500 }), store.list('schedule_slots', { locationId: principal.locationId || undefined, limit: 500 })]);
                const end = new Date(start.getTime() + Number(data.durationMinutes || 60) * 60000);
                const conflict = [...bookedRows, ...scheduleRows].some(row => {
                    const other = row.data;
                    if (other.status !== 'booked')
                        return false;
                    const otherStart = new Date(String(other.startAt || ''));
                    if (!Number.isFinite(otherStart.getTime()))
                        return false;
                    const otherEnd = new Date(otherStart.getTime() + Number(other.durationMinutes || 60) * 60000);
                    return start < otherEnd && otherStart < end && (String(other.instructorId || '') === instructorId || (vehicleId && String(other.vehicleId || '') === vehicleId));
                });
                if (conflict) {
                    for (const held of lessonLocks)
                        await store.remove('schedule_locks', held);
                    res.status(409).json({ error: 'Instructor or vehicle already has an overlapping lesson' });
                    return;
                }
            }
            const createdId = await store.create(collection, data, typeof req.body?.id === 'string' ? req.body.id : undefined);
            if (collection === 'lessons' && String(data.status || 'scheduled') !== 'cancelled') {
                const start = new Date(String(data.startAt || ''));
                const instructorId = String(data.instructorId || '');
                const vehicleId = String(data.vehicleId || '');
                if (Number.isFinite(start.getTime()) && instructorId) {
                    const ms = start.getTime();
                    const slotData = { ...(data.locationId ? { locationId: data.locationId } : {}), instructorId, vehicleId, startAt: start.toISOString(), durationMinutes: Number(data.durationMinutes || 60), status: 'booked', source: 'lesson', lessonId: createdId };
                    await store.create('booking_slots', { ...slotData, kind: 'instructor' }, `${instructorId}_${ms}`);
                    if (vehicleId)
                        await store.create('booking_slots', { ...slotData, kind: 'vehicle' }, `v_${vehicleId}_${ms}`);
                }
            }
            if (collection === 'instructors') {
                const { name, photoUrl, bio, experienceYears, studentsTrained, achievements, assignedVehicleId, workingDays, workingHours, active } = data;
                await store.create('public_instructors', { name, photoUrl, bio, experienceYears, studentsTrained, achievements, assignedVehicleId, workingDays, workingHours, active, locationId: data.locationId || '' }, createdId);
            }
            else if (collection === 'vehicles') {
                const { registrationNumber, makeModel, transmission, fuelType, photoUrl, active } = data;
                await store.create('public_vehicles', { registrationNumber, makeModel, transmission, fuelType, photoUrl, active, locationId: data.locationId || '', createdAt: data.createdAt || new Date().toISOString() }, createdId);
            }
            if (collection === 'certificates') {
                const student = await store.get('students', String(data.studentId));
                if (student) {
                    const school = await store.get('public_info', 'school');
                    const schoolName = String(school?.name || 'DrivePro Driving School');
                    const certificateName = String(data.fileName || 'course-completion.pdf');
                    let attachments = [];
                    let attachmentError = '';
                    try {
                        const bytes = await readPrivateCertificate(String(data.objectPath || ''), certificateName);
                        attachments = [{ name: certificateName, content: bytes.toString('base64'), type: 'application/pdf' }];
                    }
                    catch (error) {
                        attachmentError = String(error).slice(0, 180);
                        console.error('[DrivePro Certificate Email] Attachment could not be loaded', { certificateId: createdId, error: attachmentError });
                    }
                    const message = `Dear ${String(student.name || 'Student')},\n\nCongratulations! You have successfully completed ${String(student.course || 'your driving course')} at ${schoolName}. Your course completion certificate is attached to this email.\n\nRegards,\n${schoolName}`;
                    await deliverEventNotification(store, `course_completed_certificate_${createdId}`, 'course_completed', [{ email: attachmentError ? '' : String(student.email || ''), phone: String(student.phone || '') }], `Course completed — ${schoolName}`, message, { certificateId: createdId, studentId: String(data.studentId), schoolName, course: String(student.course || ''), attachmentError }, attachments, attachmentError ? [`email:certificate attachment unavailable: ${attachmentError}`] : []);
                }
            }
            {
                if (collection === 'students') {
                    await deliverEventNotification(store, `student_registered_${createdId}`, 'student_registration', [{ email: String(data.email || ''), phone: String(data.phone || '') }], 'Welcome to DrivePro Driving School', `Hello ${String(data.name || 'Student')}, your student registration is complete.`);
                }
                else if (collection === 'instructors') {
                    await deliverEventNotification(store, `instructor_registered_${createdId}`, 'instructor_registration', [{ email: String(data.email || ''), phone: String(data.phone || '') }], 'Instructor registration confirmed', `Hello ${String(data.name || 'Instructor')}, your instructor registration is complete.`);
                }
                else if (collection === 'payments' && ['paid', 'received', 'completed', 'success'].includes(String(data.status || 'paid').toLowerCase())) {
                    const studentId = String(data.studentId || '');
                    const student = studentId ? await store.get('students', studentId) : null;
                    const amount = Number(data.amount || 0).toFixed(2);
                    const currency = String(data.currency || 'GBP');
                    const message = `Payment received: ${currency} ${amount}. Receipt: ${String(data.receiptNo || createdId)}.`;
                    const recipients = [
                        { email: String(student?.email || ''), phone: String(student?.phone || '') },
                        { email: String(data.payerEmail || ''), phone: String(data.payerPhone || '') },
                    ].filter(r => r.email || r.phone);
                    await deliverEventNotification(store, `payment_received_${createdId}`, 'payment_received', recipients, 'DrivePro payment receipt', message, { paymentId: createdId, studentId, amount, currency });
                }
            }
            for (const held of lessonLocks)
                await store.remove('schedule_locks', held);
            res.status(201).json({ id: createdId });
            return;
        }
        if (req.method === 'PATCH' && id) {
            const existing = await store.get(collection, id);
            if (!existing) {
                res.status(404).json({ error: 'Record not found' });
                return;
            }
            if (principal.locationId && existing.locationId !== principal.locationId) {
                res.status(403).json({ error: 'Record belongs to another location' });
                return;
            }
            if (principal.role !== 'admin' && ![existing.instructorUid, existing.instructorUserId, existing.instructorId, existing.assignedInstructorId].some(value => String(value || '') === principal.uid)) {
                res.status(403).json({ error: 'You can only update your own records' });
                return;
            }
            const patch = safePayload(req.body);
            if (principal.locationId && patch.locationId && patch.locationId !== principal.locationId) {
                res.status(403).json({ error: 'Cannot move records to another location' });
                return;
            }
            await store.update(collection, id, patch);
            if (collection === 'lessons' && patch.status === 'cancelled') {
                const start = new Date(String(existing.startAt || ''));
                const instructorId = String(existing.instructorId || '');
                const vehicleId = String(existing.vehicleId || '');
                if (Number.isFinite(start.getTime())) {
                    const ms = start.getTime();
                    if (instructorId)
                        await store.remove('booking_slots', `${instructorId}_${ms}`);
                    if (vehicleId)
                        await store.remove('booking_slots', `v_${vehicleId}_${ms}`);
                }
            }
            if (collection === 'instructors') {
                const publicPatch = {};
                for (const key of ['name', 'photoUrl', 'bio', 'experienceYears', 'studentsTrained', 'achievements', 'assignedVehicleId', 'workingDays', 'workingHours', 'active', 'locationId'])
                    if (key in patch)
                        publicPatch[key] = patch[key];
                if (Object.keys(publicPatch).length)
                    await store.update('public_instructors', id, publicPatch);
            }
            else if (collection === 'vehicles') {
                const publicPatch = {};
                for (const key of ['registrationNumber', 'makeModel', 'transmission', 'fuelType', 'photoUrl', 'active', 'locationId'])
                    if (key in patch)
                        publicPatch[key] = patch[key];
                if (Object.keys(publicPatch).length)
                    await store.update('public_vehicles', id, publicPatch);
            }
            if (collection === 'students') {
                const after = await store.get('students', id);
                const previousInstructor = String(existing.assignedInstructorId || '');
                const assignedInstructor = String(after?.assignedInstructorId || '');
                if (assignedInstructor && assignedInstructor !== previousInstructor) {
                    const instructor = await store.get('instructors', assignedInstructor);
                    const assignmentMessage = `${String(after?.name || 'A student')} has been assigned to you for ${String(after?.course || 'driving lessons')}. Sign in to view their profile and schedule.`;
                    await deliverEventNotification(store, `student_assigned_${id}_${assignedInstructor}`, 'student_assigned', [
                        { email: String(instructor?.email || ''), phone: String(instructor?.phone || '') },
                        { email: String(after?.email || ''), phone: String(after?.phone || '') },
                    ].filter(r => r.email || r.phone), 'A student has been assigned to you', assignmentMessage, { studentId: id, instructorId: assignedInstructor });
                }
            }
            res.status(204).end();
            return;
        }
        if (req.method === 'DELETE' && id && principal.role === 'admin') {
            const existing = await store.get(collection, id);
            if (existing && principal.locationId && existing.locationId !== principal.locationId) {
                res.status(403).json({ error: 'Record belongs to another location' });
                return;
            }
            await store.remove(collection, id);
            if (collection === 'vehicles')
                await store.remove('public_vehicles', id);
            if (collection === 'instructors')
                await store.remove('public_instructors', id);
            res.status(204).end();
            return;
        }
        res.status(405).json({ error: 'Method not allowed' });
    }
    catch (error) {
        const status = Number(error.status || 500);
        res.status(status).json({ error: status === 500 ? 'Internal server error' : error.message });
    }
}
