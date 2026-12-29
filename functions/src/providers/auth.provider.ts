import { createHmac, timingSafeEqual } from 'node:crypto';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore } from 'firebase-admin/firestore';
import type { AuthPrincipal, AuthProvider } from '../api/contracts';

export class FirebaseTokenAuthProvider implements AuthProvider {
  async verify(token: string): Promise<AuthPrincipal> {
    // First verify the Firebase ID token and revocation status.
    const decoded = await getAuth().verifyIdToken(token, true);

    // Load the trusted user profile from Firestore.
    const profileSnapshot = await getFirestore()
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
    const rawRole = String(
      decoded.role || decoded.accountType || profile.role || profile.accountType || ''
    );

    // Location admins use admin permissions, with location restrictions retained.
    const role = rawRole === 'location_admin' ? 'admin' : rawRole;

    if (!['admin', 'instructor', 'student'].includes(role)) {
      throw new Error('User has no supported role');
    }

    const schoolId = String(decoded.schoolId || profile.schoolId || '');

    return {
      uid: decoded.uid,
      role: role as AuthPrincipal['role'],
      schoolId,
      email: decoded.email,
      locationId:
        typeof decoded.locationId === 'string'
          ? decoded.locationId
          : typeof profile.locationId === 'string'
            ? profile.locationId
            : undefined,
    };
  }
}

export class Hs256JwtAuthProvider implements AuthProvider {
  async verify(token: string): Promise<AuthPrincipal> {
    const secret = process.env.JWT_SECRET;
    if (!secret) throw new Error('JWT_SECRET is required for AUTH_PROVIDER=jwt');

    const parts = token.split('.');
    if (parts.length !== 3) throw new Error('Invalid bearer token');

    const expected = createHmac('sha256', secret)
      .update(`${parts[0]}.${parts[1]}`)
      .digest();

    const actual = Buffer.from(
      parts[2].replace(/-/g, '+').replace(/_/g, '/'),
      'base64'
    );

    if (actual.length !== expected.length || !timingSafeEqual(actual, expected)) {
      throw new Error('Invalid bearer token signature');
    }

    const payload = JSON.parse(
      Buffer.from(
        parts[1].replace(/-/g, '+').replace(/_/g, '/'),
        'base64'
      ).toString()
    ) as Record<string, unknown>;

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
      role: role as AuthPrincipal['role'],
      schoolId: String(payload.schoolId || ''),
      email: typeof payload.email === 'string' ? payload.email : undefined,
      locationId:
        typeof payload.locationId === 'string' ? payload.locationId : undefined,
    };
  }
}
