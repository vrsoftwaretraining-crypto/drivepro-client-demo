"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.FirestoreDatabaseProvider = void 0;
const firestore_1 = require("firebase-admin/firestore");
class FirestoreDatabaseProvider {
    db = (0, firestore_1.getFirestore)();
    async get(collection, id) {
        const snap = await this.db.collection(collection).doc(id).get();
        return snap.exists ? { ...(snap.data() || {}), id: snap.id } : null;
    }
    async list(collection, query) {
        let ref = this.db.collection(collection);
        if (query.schoolId)
            ref = ref.where('schoolId', '==', query.schoolId);
        if (query.ownerId)
            ref = ref.where('ownerId', '==', query.ownerId);
        if (query.locationId)
            ref = ref.where('locationId', '==', query.locationId);
        if (query.activeOnly)
            ref = ref.where('active', '==', true);
        if (query.sortBy)
            ref = ref.orderBy(query.sortBy, query.sortDirection === 'asc' ? 'asc' : 'desc');
        const limit = Math.min(Math.max(query.limit || 100, 1), 500);
        const offset = Math.max(0, Math.floor(query.offset || 0));
        const snap = await ref.offset(offset).limit(limit).get();
        return snap.docs.map(d => ({ id: d.id, data: d.data() }));
    }
    async create(collection, data, id) {
        const ref = id ? this.db.collection(collection).doc(id) : this.db.collection(collection).doc();
        await ref.create({ ...data, createdAt: firestore_1.FieldValue.serverTimestamp(), updatedAt: firestore_1.FieldValue.serverTimestamp() });
        return ref.id;
    }
    async update(collection, id, data) {
        await this.db.collection(collection).doc(id).set({ ...data, updatedAt: firestore_1.FieldValue.serverTimestamp() }, { merge: true });
    }
    async remove(collection, id) { await this.db.collection(collection).doc(id).delete(); }
    async recordPayment(input) {
        const studentRef = this.db.collection('students').doc(input.studentId);
        const paymentRef = this.db.collection('payments').doc();
        await this.db.runTransaction(async (tx) => {
            const snap = await tx.get(studentRef);
            if (!snap.exists)
                throw Object.assign(new Error('Student not found'), { status: 404 });
            const student = snap.data() || {};
            if (student.schoolId !== input.schoolId)
                throw Object.assign(new Error('Student belongs to another school'), { status: 403 });
            const total = Number(student.totalFee || 0);
            const paid = Number(student.paidFee || 0);
            if (input.amount <= 0 || input.amount > total - paid + 0.000001)
                throw Object.assign(new Error('Payment exceeds pending fee or amount is invalid'), { status: 409 });
            tx.update(studentRef, { paidFee: paid + input.amount, updatedAt: firestore_1.FieldValue.serverTimestamp() });
            tx.create(paymentRef, { ...input.payment, schoolId: input.schoolId, studentId: input.studentId, createdAt: firestore_1.FieldValue.serverTimestamp(), updatedAt: firestore_1.FieldValue.serverTimestamp() });
        });
        return paymentRef.id;
    }
    async health() { await this.db.collection('_drivepro_health').limit(1).get(); return { provider: 'firestore', ok: true }; }
}
exports.FirestoreDatabaseProvider = FirestoreDatabaseProvider;
