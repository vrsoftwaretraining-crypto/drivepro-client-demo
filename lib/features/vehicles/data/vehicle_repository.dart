// Developed by @Ramana Code Softwares

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../../core/models/vehicle.dart';
import '../../../core/network/drivepro_api.dart';
import '../../../core/network/api_polling_stream.dart';

class VehicleRepository {
  VehicleRepository(this._db, {this.locationId});

  final FirebaseFirestore _db;

  /// null = every location (main admin).
  final String? locationId;

  CollectionReference<Map<String, dynamic>> get _collection =>
      _db.collection('vehicles');

  Stream<List<SchoolVehicle>> watchAll() {
    if (DriveProApi.instance.enabled) return ApiPollingStream.periodic(() async {
      final rows = await DriveProApi.instance.list('vehicles', limit: 500);
      final list = rows.where((row) => locationId == null || '${row['locationId'] ?? ''}' == locationId).map((row) => SchoolVehicle.fromMap('${row['id'] ?? ''}', row)).toList()..sort((a,b) => a.registrationNumber.compareTo(b.registrationNumber));
      return list;
    });
    final loc = locationId;
    if (loc != null) {
      return _collection.where('locationId', isEqualTo: loc).snapshots().map((snapshot) {
        final list = snapshot.docs.map((doc) => SchoolVehicle.fromMap(doc.id, doc.data())).toList();
        list.sort((a, b) => a.registrationNumber.compareTo(b.registrationNumber));
        return list;
      });
    }
    return _collection.orderBy('registrationNumber').snapshots().map((snapshot) =>
        snapshot.docs.map((doc) => SchoolVehicle.fromMap(doc.id, doc.data())).toList(),);
  }

  Map<String, dynamic> _public(SchoolVehicle v) => {
        'registrationNumber': v.registrationNumber.trim().toUpperCase(),
        'makeModel': v.makeModel.trim(),
        'transmission': v.transmission,
        'fuelType': v.fuelType,
        'photoUrl': v.photoUrl.trim(),
        'active': v.active,
      };

  Map<String, dynamic> _apiMap(SchoolVehicle v) => {'registrationNumber':v.registrationNumber.trim().toUpperCase(),'makeModel':v.makeModel.trim(),'transmission':v.transmission,'fuelType':v.fuelType,'insuranceExpiry':v.insuranceExpiry?.toIso8601String(),'fcExpiry':v.fcExpiry?.toIso8601String(),'photoUrl':v.photoUrl.trim(),'active':v.active};

  Future<void> add(SchoolVehicle vehicle) async {
    if (DriveProApi.instance.enabled) { await DriveProApi.instance.post('/v1/vehicles', {..._apiMap(vehicle),'locationId':locationId ?? ''}); return; }
    final ref = _collection.doc();
    final batch = _db.batch();
    batch.set(ref, {
      ...vehicle.toMap(),
      'locationId': locationId ?? '',
      'createdAt': FieldValue.serverTimestamp(),
    });
    batch.set(_db.collection('public_vehicles').doc(ref.id), {
      ..._public(vehicle),
      'createdAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();
  }

  Future<void> update(SchoolVehicle vehicle) async {
    if (vehicle.id.isEmpty) throw ArgumentError('Vehicle ID is required.');
    if (DriveProApi.instance.enabled) { await DriveProApi.instance.patch('/v1/vehicles/${Uri.encodeComponent(vehicle.id)}', _apiMap(vehicle)); return; }
    final batch = _db.batch();
    batch.update(_collection.doc(vehicle.id), vehicle.toMap());
    batch.set(_db.collection('public_vehicles').doc(vehicle.id), _public(vehicle),
        SetOptions(merge: true));
    await batch.commit();
  }

  Future<void> delete(String id) async {
    if (id.trim().isEmpty) throw ArgumentError('Vehicle ID is required.');
    if (DriveProApi.instance.enabled) {
      await DriveProApi.instance.delete('/v1/vehicles/${Uri.encodeComponent(id)}');
      return;
    }
    final batch = _db.batch();
    batch.delete(_collection.doc(id));
    batch.delete(_db.collection('public_vehicles').doc(id));
    await batch.commit();
  }

  Future<void> archive(String id) async {
    if (DriveProApi.instance.enabled) { await DriveProApi.instance.patch('/v1/vehicles/${Uri.encodeComponent(id)}', {'active':false}); return; }
    final batch = _db.batch();
    batch.update(_collection.doc(id), {
      'active': false,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    batch.set(_db.collection('public_vehicles').doc(id), {'active': false},
        SetOptions(merge: true));
    await batch.commit();
  }
}
