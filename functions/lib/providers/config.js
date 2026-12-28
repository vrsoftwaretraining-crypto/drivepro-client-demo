"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.providerConfig = void 0;
const allowed = {
    DATABASE_PROVIDER: ['firestore', 'postgresql'],
    AUTH_PROVIDER: ['firebase', 'jwt'],
    STORAGE_PROVIDER: ['cloudinary', 'firebase_storage', 's3'],
    EMAIL_PROVIDER: ['brevo', 'sendgrid', 'resend', 'generic_rest'],
    SMS_PROVIDER: ['twilio', 'generic_rest'],
};
function pick(key, fallback) {
    const value = (process.env[key] || fallback).trim().toLowerCase();
    if (!allowed[key].includes(value)) {
        throw new Error(`Unsupported ${key}=${value}. Allowed: ${allowed[key].join(', ')}`);
    }
    return value;
}
exports.providerConfig = {
    database: () => pick('DATABASE_PROVIDER', 'firestore'),
    auth: () => pick('AUTH_PROVIDER', 'firebase'),
    storage: () => pick('STORAGE_PROVIDER', 'cloudinary'),
    email: () => pick('EMAIL_PROVIDER', 'brevo'),
    sms: () => pick('SMS_PROVIDER', 'twilio'),
    corsOrigins: () => (process.env.CORS_ORIGINS || 'https://drivingschool-3fc49.web.app').split(',').map(v => v.trim()).filter(Boolean),
};
