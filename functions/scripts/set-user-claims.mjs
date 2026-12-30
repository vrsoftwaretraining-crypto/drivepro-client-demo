import { initializeApp, applicationDefault, getApps } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
const [uid, role, locationId = ''] = process.argv.slice(2);
if (!uid || !['admin','instructor','student'].includes(role)) {
  console.error('Usage: node scripts/set-user-claims.mjs <FIREBASE_AUTH_UID> <admin|instructor|student> [locationId]');
  process.exit(2);
}
if (!getApps().length) initializeApp({ credential: applicationDefault(), projectId: process.env.FIREBASE_PROJECT_ID });
await getAuth().setCustomUserClaims(uid, { role, ...(locationId ? { locationId } : {}) });
console.log(`Updated custom claims for ${uid}. The user must sign out/in or refresh the ID token.`);
