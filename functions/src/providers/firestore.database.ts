
import { getFirestore, FieldValue, Timestamp } from 'firebase-admin/firestore';
import type { DatabaseProvider, JsonMap, RecordQuery } from '../api/contracts';

export class FirestoreDatabaseProvider implements DatabaseProvider {
  private db = getFirestore();

  async get(collection: string, id: string): Promise<JsonMap | null> {
    const snap = await this.db.collection(collection).doc(id).get();
    return snap.exists
      ? ({ ...(snap.data() || {}), id: snap.id } as JsonMap)
      : null;
  }

  async list(collection: string, query: RecordQuery) {
    let ref: FirebaseFirestore.Query = this.db.collection(collection);

    if (query.ownerId) ref = ref.where('ownerId', '==', query.ownerId);
    if (query.locationId) ref = ref.where('locationId', '==', query.locationId);
    if (query.activeOnly) ref = ref.where('active', '==', true);

    const limit = Math.min(Math.max(query.limit || 100, 1), 500);
    const offset = Math.max(0, Math.floor(query.offset || 0));

    if (query.startAtFrom && query.startAtTo) {
      const from = new Date(query.startAtFrom);
      const to = new Date(query.startAtTo);
      if (
        !Number.isFinite(from.getTime()) ||
        !Number.isFinite(to.getTime()) ||
        from >= to
      ) {
        throw new Error('Invalid startAt date range');
      }

      const fetchLimit = Math.min(offset + limit, 500);

      const [timestampSnap, stringSnap] = await Promise.all([
        ref
          .where('startAt', '>=', Timestamp.fromDate(from))
          .where('startAt', '<', Timestamp.fromDate(to))
          .limit(fetchLimit)
          .get(),

        ref
          .where('startAt', '>=', query.startAtFrom)
          .where('startAt', '<', query.startAtTo)
          .limit(fetchLimit)
          .get(),
      ]);

      const rows = [
        ...timestampSnap.docs,
        ...stringSnap.docs,
      ].map(d => ({
        id: d.id,
        data: d.data() as JsonMap,
      }));

      rows.sort((a, b) => {
        const getTime = (value: unknown) => {
          if (value instanceof Timestamp) return value.toMillis();
          const parsed = new Date(String(value)).getTime();
          return Number.isFinite(parsed) ? parsed : 0;
        };

        return getTime(a.data.startAt) - getTime(b.data.startAt);
      });

      return rows.slice(offset, offset + limit);
    }

    if (query.sortBy) {
      ref = ref.orderBy(
        query.sortBy,
        query.sortDirection === 'asc' ? 'asc' : 'desc',
      );
    }

    const snap = await ref.offset(offset).limit(limit).get();

    return snap.docs.map(d => ({
      id: d.id,
      data: d.data() as JsonMap,
    }));
  }

  async create(collection: string, data: JsonMap, id?: string) {
    const ref = id
      ? this.db.collection(collection).doc(id)
      : this.db.collection(collection).doc();

    await ref.create({
      ...data,
      createdAt: FieldValue.serverTimestamp(),
      updatedAt: FieldValue.serverTimestamp(),
    });

    return ref.id;
  }

  async update(collection: string, id: string, data: JsonMap) {
    await this.db.collection(collection).doc(id).set(
      {
        ...data,
        updatedAt: FieldValue.serverTimestamp(),
      },
      { merge: true },
    );
  }

  async remove(collection: string, id: string) {
    await this.db.collection(collection).doc(id).delete();
  }

  async recordPayment(input: {
    studentId: string;
    amount: number;
    payment: JsonMap;
  }) {
    const studentRef = this.db.collection('students').doc(input.studentId);
    const paymentRef = this.db.collection('payments').doc();

    await this.db.runTransaction(async tx => {
      const snap = await tx.get(studentRef);

      if (!snap.exists) {
        throw Object.assign(new Error('Student not found'), { status: 404 });
      }

      const student = snap.data() || {};
      const total = Number(student.totalFee || 0);
      const paid = Number(student.paidFee || 0);

      if (input.amount <= 0 || input.amount > total - paid + 0.000001) {
        throw Object.assign(
          new Error('Payment exceeds pending fee or amount is invalid'),
          { status: 409 },
        );
      }

      tx.update(studentRef, {
        paidFee: paid + input.amount,
        updatedAt: FieldValue.serverTimestamp(),
      });

      tx.create(paymentRef, {
        ...input.payment,
        studentId: input.studentId,
        createdAt: FieldValue.serverTimestamp(),
        updatedAt: FieldValue.serverTimestamp(),
      });
    });

    return paymentRef.id;
  }

  async health() {
    await this.db.collection('_drivepro_health').limit(1).get();
    return { provider: 'firestore', ok: true };
  }
}
