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
        await this.pool.query('CREATE INDEX IF NOT EXISTS drivepro_records_owner_idx ON drivepro_records(collection,owner_id)');
    }
    async get(collection, id) {
        const r = await this.pool.query('SELECT id,data FROM drivepro_records WHERE collection=$1 AND id=$2', [collection, id]);
        return r.rowCount ? { ...r.rows[0].data, id: r.rows[0].id } : null;
    }
    async list(collection, query) {
        const sortColumn = query.sortBy
            ? `data->>'${query.sortBy}'`
            : 'updated_at';
        const sortDirection = query.sortDirection === 'asc' ? 'ASC' : 'DESC';
        const hasDateRange = Boolean(query.startAtFrom && query.startAtTo);
        const r = await this.pool.query(`SELECT id, data FROM drivepro_records
       WHERE collection = $1
         AND ($2::text IS NULL OR owner_id = $2)
         AND ($3::text IS NULL OR data->>'locationId' = $3)
         AND (NOT $6::boolean OR data->>'active' = 'true')
         AND (
           NOT $7::boolean
           OR (
             data->>'startAt' >= $8
             AND data->>'startAt' < $9
           )
         )
       ORDER BY ${sortColumn} ${sortDirection} NULLS LAST, id ASC
       LIMIT $4 OFFSET $5`, [
            collection,
            query.ownerId || null,
            query.locationId || null,
            Math.min(Math.max(query.limit || 100, 1), 500),
            Math.max(0, Math.floor(query.offset || 0)),
            query.activeOnly === true,
            hasDateRange,
            query.startAtFrom || null,
            query.startAtTo || null,
        ]);
        return r.rows.map((row) => ({
            id: row.id,
            data: row.data,
        }));
    }
    async create(collection, data, id) {
        const recordId = id || crypto.randomUUID();
        const now = new Date().toISOString();
        const record = { createdAt: now, updatedAt: now, ...data };
        await this.pool.query('INSERT INTO drivepro_records(collection,id,owner_id,data) VALUES($1,$2,$3,$4::jsonb)', [collection, recordId, typeof record.ownerId === 'string' ? record.ownerId : null, JSON.stringify(record)]);
        return recordId;
    }
    async update(collection, id, data) {
        const patch = { updatedAt: new Date().toISOString(), ...data };
        await this.pool.query(`INSERT INTO drivepro_records(collection,id,owner_id,data) VALUES($1,$2,$3,$4::jsonb)
      ON CONFLICT(collection,id) DO UPDATE SET owner_id=COALESCE(EXCLUDED.owner_id,drivepro_records.owner_id),
      data=drivepro_records.data || EXCLUDED.data, updated_at=now()`, [collection, id, typeof patch.ownerId === 'string' ? patch.ownerId : null, JSON.stringify(patch)]);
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
            const total = Number(student.totalFee || 0);
            const paid = Number(student.paidFee || 0);
            if (input.amount <= 0 || input.amount > total - paid + 0.000001)
                throw Object.assign(new Error('Payment exceeds pending fee or amount is invalid'), { status: 409 });
            const updatedStudent = { ...student, paidFee: paid + input.amount, updatedAt: new Date().toISOString() };
            await client.query('UPDATE drivepro_records SET data=$3::jsonb, updated_at=now() WHERE collection=$1 AND id=$2', ['students', input.studentId, JSON.stringify(updatedStudent)]);
            await client.query('INSERT INTO drivepro_records(collection,id,owner_id,data) VALUES($1,$2,$3,$4::jsonb)', ['payments', paymentId, input.studentId, JSON.stringify({ ...input.payment, studentId: input.studentId })]);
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
