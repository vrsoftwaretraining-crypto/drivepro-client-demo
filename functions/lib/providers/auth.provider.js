"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.Hs256JwtAuthProvider = exports.FirebaseTokenAuthProvider = void 0;
const node_crypto_1 = require("node:crypto");
const auth_1 = require("firebase-admin/auth");
const firestore_1 = require("firebase-admin/firestore");
class FirebaseTokenAuthProvider {
    async verify(token) {
        // First verify the Firebase ID token and revocation status.
        const decoded = await (0, auth_1.getAuth)().verifyIdToken(token, true);
        // Load the trusted user profile from Firestore.
        const profileSnapshot = await (0, firestore_1.getFirestore)()
            .collection('users')
            .doc(decoded.uid)
            .get();
        const profile = profileSnapshot.exists
            ? profileSnapshot.data() || {}
            : {};
        // Reject explicitly inactive accounts.
        if (profileSnapshot.exists && profile.active === false) {
            throw new Error('User account is inactive');
        }
        // Prefer token claims; use the trusted Firestore profile as fallback.
        const rawRole = String(decoded.role || decoded.accountType || profile.role || profile.accountType || '');
        // Location admins use admin permissions, with location restrictions retained.
        const role = rawRole === 'location_admin' ? 'admin' : rawRole;
        if (!['admin', 'instructor', 'student'].includes(role)) {
            throw new Error('User has no supported role');
        }
        const schoolId = String(decoded.schoolId || profile.schoolId || '');
        return {
            uid: decoded.uid,
            role: role,
            schoolId,
            email: decoded.email,
            locationId: typeof decoded.locationId === 'string'
                ? decoded.locationId
                : typeof profile.locationId === 'string'
                    ? profile.locationId
                    : undefined,
        };
    }
}
exports.FirebaseTokenAuthProvider = FirebaseTokenAuthProvider;
class Hs256JwtAuthProvider {
    async verify(token) {
        const secret = process.env.JWT_SECRET;
        if (!secret)
            throw new Error('JWT_SECRET is required for AUTH_PROVIDER=jwt');
        const parts = token.split('.');
        if (parts.length !== 3)
            throw new Error('Invalid bearer token');
        const expected = (0, node_crypto_1.createHmac)('sha256', secret)
            .update(`${parts[0]}.${parts[1]}`)
            .digest();
        const actual = Buffer.from(parts[2].replace(/-/g, '+').replace(/_/g, '/'), 'base64');
        if (actual.length !== expected.length || !(0, node_crypto_1.timingSafeEqual)(actual, expected)) {
            throw new Error('Invalid bearer token signature');
        }
        const payload = JSON.parse(Buffer.from(parts[1].replace(/-/g, '+').replace(/_/g, '/'), 'base64').toString());
        if (typeof payload.exp === 'number' && payload.exp <= Date.now() / 1000) {
            throw new Error('Bearer token expired');
        }
        const rawRole = String(payload.role || '');
        const role = rawRole === 'location_admin' ? 'admin' : rawRole;
        if (!payload.sub || !['admin', 'instructor', 'student'].includes(role)) {
            throw new Error('JWT missing required identity/role claims');
        }
        return {
            uid: String(payload.sub),
            role: role,
            schoolId: String(payload.schoolId || ''),
            email: typeof payload.email === 'string' ? payload.email : undefined,
            locationId: typeof payload.locationId === 'string' ? payload.locationId : undefined,
        };
    }
}
exports.Hs256JwtAuthProvider = Hs256JwtAuthProvider;
