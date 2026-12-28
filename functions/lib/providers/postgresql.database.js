"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.PostgreSqlDatabaseProvider = void 0;
/** Generic JSONB record store preserves Firestore document IDs and payloads during initial migration.
 * Production clients can later normalize hot tables without changing the API contract. */
class PostgreSqlDatabaseProvider {
    pool;
    constructor() {
        if (!process.env.DATABASE_URL)
            throw new Error('DATABASE_URL is required for DATABASE_PROVIDER=postgresql');
        // pg is loaded only when PostgreSQL is selected, so Firestore deployments do not need a live PG connection.
        // eslint-disable-next-line @typescript-eslint/no-var-requires
        const { Pool: PgPool } = require('pg');
        this.pool = new PgPool({ connectionString: process.env.DATABASE_URL, ssl: process.env.PGSSLMODE === 'disable' ? false : { rejectUnauthorized: process.env.PG_SSL_REJECT_UNAUTHORIZED !== 'false' }, max: Number(process.env.PG_POOL_MAX || 5), connectionTimeoutMillis: 10000 });
    }
    async ensureSchema() {
        await this.pool.query(`CREATE TABLE IF NOT EXISTS drivepro_records (
      collection text NOT NULL, id text NOT NULL, school_id text, owner_id text,
      data jsonb NOT NULL DEFAULT '{}'::jsonb, created_at timestamptz NOT NULL DEFAULT now(),
      updated_at timestamptz NOT NULL DEFAULT now(), PRIMARY KEY(collection,id)
    )`);
        await this.pool.query('CREATE INDEX IF NOT EXISTS drivepro_records_school_idx ON drivepro_records(collection,school_id)');
        await this.pool.query('CREATE INDEX IF NOT EXISTS drivepro_records_owner_idx ON drivepro_records(collection,owner_id)');
    }
    async get(collection, id) {
        const r = await this.pool.query('SELECT id,data FROM drivepro_records WHERE collection=$1 AND id=$2', [collection, id]);
        return r.rowCount ? { ...r.rows[0].data, id: r.rows[0].id } : null;
    }
    async list(collection, query) {
        const sortColumn = query.sortBy ? `data->>'${query.sortBy}'` : 'updated_at';
        const sortDirection = query.sortDirection === 'asc' ? 'ASC' : 'DESC';
        const r = await this.pool.query(`SELECT id,data FROM drivepro_records WHERE collection=$1
      AND ($2::text IS NULL OR school_id=$2) AND ($3::text IS NULL OR owner_id=$3) AND ($4::text IS NULL OR data->>'locationId'=$4)
      AND (NOT $7::boolean OR data->>'active'='true')
      ORDER BY ${sortColumn} ${sortDirection} NULLS LAST, id ASC LIMIT $5 OFFSET $6`, [collection, query.schoolId || null, query.ownerId || null, query.locationId || null, Math.min(Math.max(query.limit || 100, 1), 500), Math.max(0, Math.floor(query.offset || 0)), query.activeOnly === true]);
        return r.rows.map((row) => ({ id: row.id, data: row.data }));
    }
    async create(collection, data, id) {
        const recordId = id || crypto.randomUUID();
        const now = new Date().toISOString();
        const record = { createdAt: now, updatedAt: now, ...data };
        await this.pool.query('INSERT INTO drivepro_records(collection,id,school_id,owner_id,data) VALUES($1,$2,$3,$4,$5::jsonb)', [collection, recordId, typeof record.schoolId === 'string' ? record.schoolId : null, typeof record.ownerId === 'string' ? record.ownerId : null, JSON.stringify(record)]);
        return recordId;
    }
    async update(collection, id, data) {
        const patch = { updatedAt: new Date().toISOString(), ...data };
        await this.pool.query(`INSERT INTO drivepro_records(collection,id,school_id,owner_id,data) VALUES($1,$2,$3,$4,$5::jsonb)
      ON CONFLICT(collection,id) DO UPDATE SET school_id=COALESCE(EXCLUDED.school_id,drivepro_records.school_id), owner_id=COALESCE(EXCLUDED.owner_id,drivepro_records.owner_id),
      data=drivepro_records.data || EXCLUDED.data, updated_at=now()`, [collection, id, typeof patch.schoolId === 'string' ? patch.schoolId : null, typeof patch.ownerId === 'string' ? patch.ownerId : null, JSON.stringify(patch)]);
    }
    async remove(collection, id) { await this.pool.query('DELETE FROM drivepro_records WHERE collection=$1 AND id=$2', [collection, id]); }
    async recordPayment(input) {
        const client = await this.pool.connect();
        const paymentId = crypto.randomUUID();
        try {
            await client.query('BEGIN');
            const result = await client.query('SELECT data FROM drivepro_records WHERE collection=$1 AND id=$2 FOR UPDATE', ['students', input.studentId]);
            if (!result.rowCount)
                throw Object.assign(new Error('Student not found'), { status: 404 });
            const student = result.rows[0].data;
            if (student.schoolId !== input.schoolId)
                throw Object.assign(new Error('Student belongs to another school'), { status: 403 });
            const total = Number(student.totalFee || 0);
            const paid = Number(student.paidFee || 0);
            if (input.amount <= 0 || input.amount > total - paid + 0.000001)
                throw Object.assign(new Error('Payment exceeds pending fee or amount is invalid'), { status: 409 });
            const updatedStudent = { ...student, paidFee: paid + input.amount, updatedAt: new Date().toISOString() };
            await client.query('UPDATE drivepro_records SET data=$3::jsonb, updated_at=now() WHERE collection=$1 AND id=$2', ['students', input.studentId, JSON.stringify(updatedStudent)]);
            await client.query('INSERT INTO drivepro_records(collection,id,school_id,owner_id,data) VALUES($1,$2,$3,$4,$5::jsonb)', ['payments', paymentId, input.schoolId, input.studentId, JSON.stringify({ ...input.payment, schoolId: input.schoolId, studentId: input.studentId })]);
            await client.query('COMMIT');
            return paymentId;
        }
        catch (error) {
            await client.query('ROLLBACK');
            throw error;
        }
        finally {
            client.release();
        }
    }
    async health() { await this.pool.query('SELECT 1'); return { provider: 'postgresql', ok: true }; }
    async close() { await this.pool.end(); }
}
exports.PostgreSqlDatabaseProvider = PostgreSqlDatabaseProvider;
