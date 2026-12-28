"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
const node_http_1 = require("node:http");
const app_1 = require("firebase-admin/app");
const handler_1 = require("./handler");
// Render runs the same Firebase Admin-backed API as the Nari Shakthi backend.
// Credentials stay in Render environment variables; never put service-account JSON in Flutter.
function readServiceAccount() {
    const jsonValue = (process.env.FIREBASE_SERVICE_ACCOUNT_JSON || '').trim();
    const base64Value = (process.env.FIREBASE_SERVICE_ACCOUNT_BASE64 || '').trim();
    const raw = jsonValue || (base64Value ? Buffer.from(base64Value, 'base64').toString('utf8') : '');
    if (!raw)
        return undefined;
    let account;
    try {
        account = JSON.parse(raw);
    }
    catch {
        throw new Error('FIREBASE_SERVICE_ACCOUNT_JSON/BASE64 is not valid service-account JSON.');
    }
    if (typeof account.private_key === 'string') {
        account.private_key = account.private_key.replace(/\\n/g, '\n');
    }
    return account;
}
if (!(0, app_1.getApps)().length) {
    const serviceAccount = readServiceAccount();
    (0, app_1.initializeApp)({
        credential: serviceAccount ? (0, app_1.cert)(serviceAccount) : (0, app_1.applicationDefault)(),
        projectId: process.env.FIREBASE_PROJECT_ID || serviceAccount?.project_id,
        storageBucket: process.env.FIREBASE_STORAGE_BUCKET || undefined,
    });
}
const MAX_BODY_BYTES = Number(process.env.API_MAX_BODY_BYTES || 10 * 1024 * 1024);
function sendJson(res, status, value) {
    res.statusCode = status;
    res.setHeader('Content-Type', 'application/json; charset=utf-8');
    res.end(JSON.stringify(value));
}
function adapt(req, res) {
    // Render health check: no database read, matching the Nari Shakthi /ping convention.
    const url = new URL(req.url || '/', `http://${req.headers.host || 'localhost'}`);
    if (req.method === 'GET' && url.pathname === '/ping') {
        sendJson(res, 200, { status: 'ok', service: 'drivepro-api', time: new Date().toISOString(), uptime_seconds: Math.round(process.uptime()) });
        return;
    }
    const chunks = [];
    let size = 0;
    req.on('data', (chunk) => {
        const buffer = Buffer.isBuffer(chunk) ? chunk : Buffer.from(chunk);
        size += buffer.length;
        if (size > MAX_BODY_BYTES) {
            sendJson(res, 413, { error: 'Request body is too large.' });
            req.destroy();
            return;
        }
        chunks.push(buffer);
    });
    req.on('end', () => {
        if (res.writableEnded)
            return;
        const rawBuffer = Buffer.concat(chunks);
        const raw = rawBuffer.toString('utf8');
        const contentType = String(req.headers['content-type'] || '').toLowerCase();
        const query = Object.fromEntries(url.searchParams.entries());
        let body = {};
        try {
            if (contentType.includes('application/json'))
                body = raw ? JSON.parse(raw) : {};
            else if (contentType.startsWith('application/octet-stream'))
                body = rawBuffer;
        }
        catch {
            sendJson(res, 400, { error: 'Invalid JSON body' });
            return;
        }
        const request = {
            method: req.method,
            path: url.pathname,
            headers: req.headers,
            query,
            body,
        };
        const response = {
            setHeader: (name, value) => res.setHeader(name, value),
            status: (code) => { res.statusCode = code; return response; },
            json: (value) => sendJson(res, res.statusCode || 200, value),
            end: (value) => res.end(value),
        };
        void (0, handler_1.apiHandler)(request, response).catch((error) => {
            console.error('Unhandled API request error:', error);
            if (!res.writableEnded)
                sendJson(res, 500, { error: 'Internal server error.' });
        });
    });
    req.on('error', (error) => {
        console.error('Request stream error:', error.message);
        if (!res.writableEnded)
            sendJson(res, 400, { error: 'Request stream failed.' });
    });
}
const port = Number(process.env.PORT || 10000);
(0, node_http_1.createServer)(adapt).listen(port, '0.0.0.0', () => {
    console.log(`DrivePro API listening on ${port}`);
    console.log(`Firebase project: ${process.env.FIREBASE_PROJECT_ID || '(from service account)'}`);
    console.log(`Database provider: ${process.env.DATABASE_PROVIDER || 'firestore'}`);
    console.log(`Storage provider: ${process.env.STORAGE_PROVIDER || 'cloudinary'}`);
});
