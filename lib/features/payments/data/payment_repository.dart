// Developed by @Ramana Code Softwares

import 'package:cloud_firestore/cloud_firestore.dart';
import '../../../core/models/payment.dart';
import '../../../core/network/drivepro_api.dart';
import '../../../core/network/api_polling_stream.dart';

class PaymentRepository {
  PaymentRepository(this.db, {this.locationId});
  final FirebaseFirestore db;

  /// null = every location (main admin).
  final String? locationId;
  Stream<List<FeePayment>> watchPayments() {
    if (DriveProApi.instance.enabled) return ApiPollingStream.periodic(() async {
      final rows = await DriveProApi.instance.list('payments', limit: 500);
      final list = rows.where((row) => locationId == null || '${row['locationId'] ?? ''}' == locationId).map((row) => FeePayment.fromMap('${row['id'] ?? ''}', row)).toList()..sort((a,b) => b.paidAt.compareTo(a.paidAt));
      return list;
    });
    final loc = locationId;
    if (loc != null) {
      return db.collection('payments').where('locationId', isEqualTo: loc).snapshots().map((s) {
        final list = s.docs.map((d) => FeePayment.fromMap(d.id, d.data())).toList();
        list.sort((a, b) => b.paidAt.compareTo(a.paidAt));
        return list;
      });
    }
    return db.collection('payments').orderBy('paidAt', descending: true).snapshots().map((s) =>
        s.docs.map((d) => FeePayment.fromMap(d.id, d.data())).toList(),);
  }
  Future<void> record(
      {required String studentId,
      required String studentName,
      required double amount,
      required String method,
      required String receiptNo,
      required String notes,}) async {
    if (amount <= 0) {
      throw ArgumentError('Payment amount must be greater than zero.');
    }
    if (DriveProApi.instance.enabled) {
      await DriveProApi.instance.post('/v1/payments/record', {'studentId':studentId,'studentName':studentName,'amount':amount,'method':method,'receiptNo':receiptNo,'notes':notes,'currency':'GBP'});
      return;
    }
    final student = db.collection('students').doc(studentId);
    final payment = db.collection('payments').doc();
    await db.runTransaction((tx) async {
      final snap = await tx.get(student);
      if (!snap.exists) throw StateError('Student not found.');
      final data = snap.data()!;
      final total = (data['totalFee'] as num?)?.toDouble() ?? 0;
      final paid = (data['paidFee'] as num?)?.toDouble() ?? 0;
      if (amount > total - paid + 0.000001) {
        throw StateError('Payment exceeds pending fee.');
      }
      tx.update(student, {
        'paidFee': paid + amount,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      tx.set(payment, {
        'studentId': studentId,
        'studentName': studentName,
        'locationId': (data['locationId'] as String?) ?? locationId ?? '',
        'amount': amount,
        'currency': 'GBP',
        'method': method,
        'receiptNo': receiptNo,
        'notes': notes.trim(),
        'paidAt': Timestamp.now(),
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }
}
