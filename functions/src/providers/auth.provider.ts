import { createHmac, timingSafeEqual } from 'node:crypto';
import { getAuth } from 'firebase-admin/auth';
import type { AuthPrincipal, AuthProvider } from '../api/contracts';

export class FirebaseTokenAuthProvider implements AuthProvider {
  async verify(token: string): Promise<AuthPrincipal> {
    const decoded = await getAuth().verifyIdToken(token, true);
    const rawRole = String(decoded.role || decoded.accountType || '');
    // Location admins use the admin permission set while remaining constrained by locationId.
    const role = rawRole === 'location_admin' ? 'admin' : rawRole;
    if (!['admin','instructor','student'].includes(role)) throw new Error('Token has no supported role claim');
    return { uid: decoded.uid, role: role as AuthPrincipal['role'], schoolId: String(decoded.schoolId || ''), email: decoded.email, locationId: typeof decoded.locationId === 'string' ? decoded.locationId : undefined };
  }
}

export class Hs256JwtAuthProvider implements AuthProvider {
  async verify(token: string): Promise<AuthPrincipal> {
    const secret = process.env.JWT_SECRET;
    if (!secret) throw new Error('JWT_SECRET is required for AUTH_PROVIDER=jwt');
    const parts = token.split('.');
    if (parts.length !== 3) throw new Error('Invalid bearer token');
    const expected = createHmac('sha256', secret).update(`${parts[0]}.${parts[1]}`).digest();
    const actual = Buffer.from(parts[2].replace(/-/g,'+').replace(/_/g,'/'), 'base64');
    if (actual.length !== expected.length || !timingSafeEqual(actual, expected)) throw new Error('Invalid bearer token signature');
    const payload = JSON.parse(Buffer.from(parts[1].replace(/-/g,'+').replace(/_/g,'/'), 'base64').toString()) as Record<string, unknown>;
    if (typeof payload.exp === 'number' && payload.exp <= Date.now()/1000) throw new Error('Bearer token expired');
    const rawRole = String(payload.role || '');
    const role = rawRole === 'location_admin' ? 'admin' : rawRole;
    if (!payload.sub || !['admin','instructor','student'].includes(role)) throw new Error('JWT missing required identity/role claims');
    return { uid: String(payload.sub), role: role as AuthPrincipal['role'], schoolId: String(payload.schoolId || ''), email: typeof payload.email === 'string' ? payload.email : undefined, locationId: typeof payload.locationId === 'string' ? payload.locationId : undefined };
  }
}
