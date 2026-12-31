"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.FirestoreDatabaseProvider = void 0;
const firestore_1 = require("firebase-admin/firestore");
class FirestoreDatabaseProvider {
    db = (0, firestore_1.getFirestore)();
    async get(collection, id) {
        const snap = await this.db.collection(collection).doc(id).get();
        return snap.exists
            ? { ...(snap.data() || {}), id: snap.id }
            : null;
    }
    async list(collection, query) {
        let ref = this.db.collection(collection);
        if (query.ownerId)
            ref = ref.where('ownerId', '==', query.ownerId);
        if (query.locationId)
            ref = ref.where('locationId', '==', query.locationId);
        if (query.activeOnly)
            ref = ref.where('active', '==', true);
        const limit = Math.min(Math.max(query.limit || 100, 1), 500);
        const offset = Math.max(0, Math.floor(query.offset || 0));
        if (query.startAtFrom && query.startAtTo) {
            const from = new Date(query.startAtFrom);
            const to = new Date(query.startAtTo);
            if (!Number.isFinite(from.getTime()) ||
                !Number.isFinite(to.getTime()) ||
                from >= to) {
                throw new Error('Invalid startAt date range');
            }
            const fetchLimit = Math.min(offset + limit, 500);
            const [timestampSnap, stringSnap] = await Promise.all([
                ref
                    .where('startAt', '>=', firestore_1.Timestamp.fromDate(from))
                    .where('startAt', '<', firestore_1.Timestamp.fromDate(to))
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
                data: d.data(),
            }));
            rows.sort((a, b) => {
                const getTime = (value) => {
                    if (value instanceof firestore_1.Timestamp)
                        return value.toMillis();
                    const parsed = new Date(String(value)).getTime();
                    return Number.isFinite(parsed) ? parsed : 0;
                };
                return getTime(a.data.startAt) - getTime(b.data.startAt);
            });
            return rows.slice(offset, offset + limit);
        }
        if (query.sortBy) {
            ref = ref.orderBy(query.sortBy, query.sortDirection === 'asc' ? 'asc' : 'desc');
        }
        const snap = await ref.offset(offset).limit(limit).get();
        return snap.docs.map(d => ({
            id: d.id,
            data: d.data(),
        }));
    }
    async create(collection, data, id) {
        const ref = id
            ? this.db.collection(collection).doc(id)
            : this.db.collection(collection).doc();
        await ref.create({
            ...data,
            createdAt: firestore_1.FieldValue.serverTimestamp(),
            updatedAt: firestore_1.FieldValue.serverTimestamp(),
        });
        return ref.id;
    }
    async update(collection, id, data) {
        await this.db.collection(collection).doc(id).set({
            ...data,
            updatedAt: firestore_1.FieldValue.serverTimestamp(),
        }, { merge: true });
    }
    async remove(collection, id) {
        await this.db.collection(collection).doc(id).delete();
    }
    async recordPayment(input) {
        const studentRef = this.db.collection('students').doc(input.studentId);
        const paymentRef = this.db.collection('payments').doc();
        await this.db.runTransaction(async (tx) => {
            const snap = await tx.get(studentRef);
            if (!snap.exists) {
                throw Object.assign(new Error('Student not found'), { status: 404 });
            }
            const student = snap.data() || {};
            const total = Number(student.totalFee || 0);
            const paid = Number(student.paidFee || 0);
            if (input.amount <= 0 || input.amount > total - paid + 0.000001) {
                throw Object.assign(new Error('Payment exceeds pending fee or amount is invalid'), { status: 409 });
            }
            tx.update(studentRef, {
                paidFee: paid + input.amount,
                updatedAt: firestore_1.FieldValue.serverTimestamp(),
            });
            tx.create(paymentRef, {
                ...input.payment,
                studentId: input.studentId,
                createdAt: firestore_1.FieldValue.serverTimestamp(),
                updatedAt: firestore_1.FieldValue.serverTimestamp(),
            });
        });
        return paymentRef.id;
    }
    async health() {
        await this.db.collection('_drivepro_health').limit(1).get();
        return { provider: 'firestore', ok: true };
    }
}
exports.FirestoreDatabaseProvider = FirestoreDatabaseProvider;
