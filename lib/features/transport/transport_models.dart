class TransportVehicle {
  final String id;
  final String warehouseCode;
  final String plateNo;
  final String vehicleType;
  final num capacityKg;
  final num capacityM3;
  final bool active;

  const TransportVehicle({
    required this.id,
    required this.warehouseCode,
    required this.plateNo,
    required this.vehicleType,
    required this.capacityKg,
    required this.capacityM3,
    required this.active,
  });

  factory TransportVehicle.fromRow(Map<String, dynamic> row) {
    return TransportVehicle(
      id: row['id'] as String,
      warehouseCode: row['warehouse_code'] as String,
      plateNo: (row['plate_no'] as String?) ?? '',
      vehicleType: (row['vehicle_type'] as String?) ?? '',
      capacityKg: (row['capacity_kg'] as num?) ?? 0,
      capacityM3: (row['capacity_m3'] as num?) ?? 0,
      active: (row['active'] as bool?) ?? true,
    );
  }

  Map<String, dynamic> toUpsertRow() => {
        'id': id,
        'warehouse_code': warehouseCode,
        'plate_no': plateNo,
        'vehicle_type': vehicleType,
        'capacity_kg': capacityKg,
        'capacity_m3': capacityM3,
        'active': active,
        'payload': {},
      };
}

class TransportDriver {
  final String id;
  final String warehouseCode;
  final String name;
  final String phone;
  final String licenseNo;
  final bool active;

  const TransportDriver({
    required this.id,
    required this.warehouseCode,
    required this.name,
    required this.phone,
    required this.licenseNo,
    required this.active,
  });

  factory TransportDriver.fromRow(Map<String, dynamic> row) {
    return TransportDriver(
      id: row['id'] as String,
      warehouseCode: row['warehouse_code'] as String,
      name: (row['name'] as String?) ?? '',
      phone: (row['phone'] as String?) ?? '',
      licenseNo: (row['license_no'] as String?) ?? '',
      active: (row['active'] as bool?) ?? true,
    );
  }

  Map<String, dynamic> toUpsertRow() => {
        'id': id,
        'warehouse_code': warehouseCode,
        'name': name,
        'phone': phone,
        'license_no': licenseNo,
        'active': active,
        'payload': {},
      };
}

class TransportTrip {
  final String id;
  final String warehouseCode;
  final String tripNo;
  final String tripDateIso; // YYYY-MM-DD
  final String status; // PLANNED/DISPATCHED/IN_TRANSIT/DELIVERED/CANCELLED
  final String route;
  final String? vehicleId;
  final String? driverId;
  final String notes;

  // Optional join fields (if selected with foreign join)
  final String? vehiclePlate;
  final String? driverName;

  const TransportTrip({
    required this.id,
    required this.warehouseCode,
    required this.tripNo,
    required this.tripDateIso,
    required this.status,
    required this.route,
    required this.vehicleId,
    required this.driverId,
    required this.notes,
    this.vehiclePlate,
    this.driverName,
  });

  factory TransportTrip.fromRow(Map<String, dynamic> row) {
    String? vPlate;
    String? dName;

    final v = row['vehicle'];
    if (v is Map) vPlate = (v['plate_no'] as String?) ?? '';
    final d = row['driver'];
    if (d is Map) dName = (d['name'] as String?) ?? '';

    final tripDate = row['trip_date'];
    final tripDateIso = tripDate == null ? '' : tripDate.toString();

    return TransportTrip(
      id: row['id'] as String,
      warehouseCode: row['warehouse_code'] as String,
      tripNo: (row['trip_no'] as String?) ?? '',
      tripDateIso: tripDateIso,
      status: (row['status'] as String?) ?? 'PLANNED',
      route: (row['route'] as String?) ?? '',
      vehicleId: row['vehicle_id'] as String?,
      driverId: row['driver_id'] as String?,
      notes: (row['notes'] as String?) ?? '',
      vehiclePlate: vPlate,
      driverName: dName,
    );
  }

  Map<String, dynamic> toUpsertRow() => {
        'id': id,
        'warehouse_code': warehouseCode,
        'trip_no': tripNo,
        'trip_date': tripDateIso,
        'status': status,
        'route': route,
        'vehicle_id': vehicleId,
        'driver_id': driverId,
        'notes': notes,
        'payload': {},
      };
}

class TransportTripDoc {
  final String id;
  final String warehouseCode;
  final String tripId;
  final String docId;
  final String docNo;
  final int stopSeq;
  final String stopName;
  final String? docStatus;
  final String? docType;

  const TransportTripDoc({
    required this.id,
    required this.warehouseCode,
    required this.tripId,
    required this.docId,
    required this.docNo,
    required this.stopSeq,
    required this.stopName,
    this.docStatus,
    this.docType,
  });

  factory TransportTripDoc.fromRow(Map<String, dynamic> row) {
    String? dStatus;
    String? dType;

    final doc = row['doc'];
    if (doc is Map) {
      dStatus = (doc['status'] as String?) ?? '';
      dType = (doc['doc_type'] as String?) ?? '';
    }

    return TransportTripDoc(
      id: row['id'] as String,
      warehouseCode: row['warehouse_code'] as String,
      tripId: row['trip_id'] as String,
      docId: row['doc_id'] as String,
      docNo: (row['doc_no'] as String?) ?? '',
      stopSeq: (row['stop_seq'] as int?) ?? 0,
      stopName: (row['stop_name'] as String?) ?? '',
      docStatus: dStatus,
      docType: dType,
    );
  }
}
