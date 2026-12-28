import { initializeApp, applicationDefault, getApps } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import pg from 'pg';

const { Pool } = pg;
const direction = process.argv[2];
if (!['firestore-to-postgresql', 'postgresql-to-firestore'].includes(direction)) {
  console.error('Usage: node scripts/migrate-database.mjs firestore-to-postgresql|postgresql-to-firestore');
  process.exit(2);
}
if (!process.env.DATABASE_URL) throw new Error('DATABASE_URL is required');
if (!getApps().length) initializeApp({ credential: applicationDefault(), projectId: process.env.FIREBASE_PROJECT_ID });
const firestore = getFirestore();
const pool = new Pool({ connectionString: process.env.DATABASE_URL, ssl: process.env.PGSSLMODE === 'disable' ? false : { rejectUnauthorized: process.env.PG_SSL_REJECT_UNAUTHORIZED !== 'false' } });
const collections = (process.env.MIGRATION_COLLECTIONS || 'students,instructors,vehicles,payments,attendance,bookings,lessons,certificates,success_stories,locations,expenses,notifications,audit_logs,school_settings').split(',').map(x => x.trim()).filter(Boolean);
const batchSize = Math.min(Math.max(Number(process.env.MIGRATION_BATCH_SIZE || 300), 1), 400);

try {
  await pool.query(`CREATE TABLE IF NOT EXISTS drivepro_records (
    collection text NOT NULL, id text NOT NULL, school_id text, owner_id text,
    data jsonb NOT NULL DEFAULT '{}'::jsonb, created_at timestamptz NOT NULL DEFAULT now(),
    updated_at timestamptz NOT NULL DEFAULT now(), PRIMARY KEY(collection,id))`);
  await pool.query('CREATE INDEX IF NOT EXISTS drivepro_records_school_idx ON drivepro_records(collection,school_id)');
  await pool.query('CREATE INDEX IF NOT EXISTS drivepro_records_owner_idx ON drivepro_records(collection,owner_id)');

  let total = 0;
  if (direction === 'firestore-to-postgresql') {
    for (const name of collections) {
      let cursor;
      do {
        let query = firestore.collection(name).orderBy('__name__').limit(batchSize);
        if (cursor) query = query.startAfter(cursor);
        const page = await query.get();
        for (const doc of page.docs) {
          const data = doc.data();
          await pool.query(`INSERT INTO drivepro_records(collection,id,school_id,owner_id,data) VALUES($1,$2,$3,$4,$5::jsonb)
            ON CONFLICT(collection,id) DO UPDATE SET school_id=EXCLUDED.school_id,owner_id=EXCLUDED.owner_id,data=EXCLUDED.data,updated_at=now()`,
            [name, doc.id, typeof data.schoolId === 'string' ? data.schoolId : null, typeof data.ownerId === 'string' ? data.ownerId : null, JSON.stringify(data)]);
          total++;
        }
        cursor = page.docs.at(-1);
      } while (cursor);
      console.log(`Migrated ${name}`);
    }
  } else {
    for (const name of collections) {
      let lastId = '';
      while (true) {
        const page = await pool.query('SELECT id,data FROM drivepro_records WHERE collection=$1 AND id>$2 ORDER BY id LIMIT $3', [name,lastId,batchSize]);
        if (!page.rowCount) break;
        let batch = firestore.batch();
        for (const row of page.rows) {
          batch.set(firestore.collection(name).doc(row.id), row.data, { merge: false });
          lastId = row.id;
          total++;
        }
        await batch.commit();
      }
      console.log(`Restored ${name}`);
    }
  }
  console.log(`Completed ${direction}: ${total} records processed.`);
} finally {
  await pool.end();
}
