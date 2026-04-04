import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../core/supabase/wms_tables.dart';
import 'transport_models.dart';

class TransportRepo {
  final SupabaseClient client;
  TransportRepo(this.client);

  // ---------------- Vehicles ----------------
  Future<List<TransportVehicle>> listVehicles({
    required String warehouseCode,
    int limit = 500,
  }) async {
    final res = await client
        .from(WmsTables.transportVehicles)
        .select('id, warehouse_code, plate_no, vehicle_type, capacity_kg, capacity_m3, active')
        .eq('warehouse_code', warehouseCode)
        .order('plate_no', ascending: true)
        .limit(limit);

    return (res as List)
        .cast<Map<String, dynamic>>()
        .map(TransportVehicle.fromRow)
        .toList();
  }

  Future<String> upsertVehicle({
    required String warehouseCode,
    required String plateNo,
    String vehicleType = '',
    num capacityKg = 0,
    num capacityM3 = 0,
    bool active = true,
    String? id,
  }) async {
    final vid = id ?? const Uuid().v4();
    await client.from(WmsTables.transportVehicles).upsert({
      'id': vid,
      'warehouse_code': warehouseCode,
      'plate_no': plateNo,
      'vehicle_type': vehicleType,
      'capacity_kg': capacityKg,
      'capacity_m3': capacityM3,
      'active': active,
      'payload': {},
    });
    return vid;
  }

  Future<void> deleteVehicle(String id) async {
    await client.from(WmsTables.transportVehicles).delete().eq('id', id);
  }

  // ---------------- Drivers ----------------
  Future<List<TransportDriver>> listDrivers({
    required String warehouseCode,
    int limit = 500,
  }) async {
    final res = await client
        .from(WmsTables.transportDrivers)
        .select('id, warehouse_code, name, phone, license_no, active')
        .eq('warehouse_code', warehouseCode)
        .order('name', ascending: true)
        .limit(limit);

    return (res as List)
        .cast<Map<String, dynamic>>()
        .map(TransportDriver.fromRow)
        .toList();
  }

  Future<String> upsertDriver({
    required String warehouseCode,
    required String name,
    String phone = '',
    String licenseNo = '',
    bool active = true,
    String? id,
  }) async {
    final did = id ?? const Uuid().v4();
    await client.from(WmsTables.transportDrivers).upsert({
      'id': did,
      'warehouse_code': warehouseCode,
      'name': name,
      'phone': phone,
      'license_no': licenseNo,
      'active': active,
      'payload': {},
    });
    return did;
  }

  Future<void> deleteDriver(String id) async {
    await client.from(WmsTables.transportDrivers).delete().eq('id', id);
  }

  // ---------------- Trips ----------------
  Future<List<TransportTrip>> listTrips({
    required String warehouseCode,
    int limit = 200,
  }) async {
    final res = await client
        .from(WmsTables.transportTrips)
        .select('id, warehouse_code, trip_no, trip_date, status, route, vehicle_id, driver_id, notes, '
            'vehicle:vehicle_id(plate_no), driver:driver_id(name)')
        .eq('warehouse_code', warehouseCode)
        .order('trip_date', ascending: false)
        .order('created_at', ascending: false)
        .limit(limit);

    return (res as List)
        .cast<Map<String, dynamic>>()
        .map(TransportTrip.fromRow)
        .toList();
  }

  Future<TransportTrip> getTrip(String tripId) async {
    final row = await client
        .from(WmsTables.transportTrips)
        .select('id, warehouse_code, trip_no, trip_date, status, route, vehicle_id, driver_id, notes, '
            'vehicle:vehicle_id(plate_no), driver:driver_id(name)')
        .eq('id', tripId)
        .single();

    return TransportTrip.fromRow((row as Map).cast<String, dynamic>());
  }

  Future<String> upsertTrip({
    required String warehouseCode,
    required String tripNo,
    required String tripDateIso,
    String status = 'PLANNED',
    String route = '',
    String? vehicleId,
    String? driverId,
    String notes = '',
    String? id,
  }) async {
    final tid = id ?? const Uuid().v4();
    await client.from(WmsTables.transportTrips).upsert({
      'id': tid,
      'warehouse_code': warehouseCode,
      'trip_no': tripNo,
      'trip_date': tripDateIso,
      'status': status,
      'route': route,
      'vehicle_id': vehicleId,
      'driver_id': driverId,
      'notes': notes,
      'payload': {},
    });
    return tid;
  }

  Future<void> deleteTrip(String tripId) async {
    await client.from(WmsTables.transportTrips).delete().eq('id', tripId);
  }

  // ---------------- Trip docs (link WMS outbound docs into a trip) ----------------

  Future<List<TransportTripDoc>> listTripDocs(String tripId, {int limit = 500}) async {
    final res = await client
        .from(WmsTables.transportTripDocs)
        .select('id, warehouse_code, trip_id, doc_id, doc_no, stop_seq, stop_name, '
            'doc:doc_id(doc_no, status, doc_type)')
        .eq('trip_id', tripId)
        .order('stop_seq', ascending: true)
        .order('created_at', ascending: true)
        .limit(limit);

    return (res as List).cast<Map<String, dynamic>>().map(TransportTripDoc.fromRow).toList();
  }

  /// Find a document by doc_no in the current warehouse (used by UI to link).
  Future<Map<String, dynamic>?> findDocumentByNo({
    required String warehouseCode,
    required String docNo,
  }) async {
    final rows = await client
        .from(WmsTables.documents)
        .select('id, doc_no, doc_type, status')
        .eq('warehouse_code', warehouseCode)
        .eq('doc_no', docNo)
        .limit(1);

    final list = (rows as List).cast<Map<String, dynamic>>();
    if (list.isEmpty) return null;
    return list.first;
  }

  Future<String> linkDocumentToTrip({
    required String warehouseCode,
    required String tripId,
    required String docId,
    required String docNo,
    int stopSeq = 0,
    String stopName = '',
    String? id,
  }) async {
    final rid = id ?? const Uuid().v4();
    await client.from(WmsTables.transportTripDocs).upsert({
      'id': rid,
      'warehouse_code': warehouseCode,
      'trip_id': tripId,
      'doc_id': docId,
      'doc_no': docNo,
      'stop_seq': stopSeq,
      'stop_name': stopName,
      'payload': {},
    });
    return rid;
  }

  Future<void> unlinkTripDoc(String tripDocId) async {
    await client.from(WmsTables.transportTripDocs).delete().eq('id', tripDocId);
  }
}
