import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/db/app_database.dart';

/// Repository for managing customer vehicles.
class VehicleRepository {
  VehicleRepository(this.db);

  final AppDatabase db;

  Future<List<CustomerVehicle>> getVehiclesForCustomer(String customerId) async {
    return (db.select(db.customerVehicles)
          ..where((t) => t.customerId.equals(customerId) & t.deletedAt.isNull()))
        .get();
  }

  Future<CustomerVehicle?> getVehicle(String id) async {
    return (db.select(db.customerVehicles)
          ..where((t) => t.id.equals(id) & t.deletedAt.isNull()))
        .getSingleOrNull();
  }

  /// Human-readable label for a vehicle (e.g. "Black PCX · Honda PCX 160 · B 1234 XYZ").
  Future<String> vehicleLabel(CustomerVehicle v) async {
    final machine = await (db.select(db.machines)..where((t) => t.id.equals(v.machineId)))
        .getSingleOrNull();
    final machineLabel = machine != null ? '${machine.brand} ${machine.model}' : null;
    final parts = [
      if (v.nickname != null && v.nickname!.trim().isNotEmpty) v.nickname!.trim(),
      if (machineLabel != null) machineLabel,
      if (v.licensePlate != null && v.licensePlate!.trim().isNotEmpty) v.licensePlate!.trim(),
    ];
    return parts.isEmpty ? 'Vehicle' : parts.join(' · ');
  }

  /// Available catalog colors for a machine (for vehicle color picker).
  Future<List<({String id, String code, String name})>> getColorsForMachine(String machineId) async {
    final rows = await (db.select(db.colors)
          ..where((t) => t.machineId.equals(machineId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm(expression: t.code)]))
        .get();
    return rows.map((c) => (id: c.id, code: c.code, name: c.name)).toList();
  }

  Future<({CustomerVehicle vehicle, Customer? customer, Machine? machine, String? colorLabel})?>
      getVehicleWithDetails(String vehicleId) async {
    final vehicle = await getVehicle(vehicleId);
    if (vehicle == null) return null;

    final customer = await (db.select(db.customers)
          ..where((t) => t.id.equals(vehicle.customerId) & t.deletedAt.isNull()))
        .getSingleOrNull();
    final machine = await (db.select(db.machines)..where((t) => t.id.equals(vehicle.machineId)))
        .getSingleOrNull();
    String? colorLabel;
    if (vehicle.colorId != null) {
      final col = await (db.select(db.colors)..where((t) => t.id.equals(vehicle.colorId!)))
          .getSingleOrNull();
      if (col != null) colorLabel = '${col.code} · ${col.name}';
    }

    return (vehicle: vehicle, customer: customer, machine: machine, colorLabel: colorLabel);
  }

  Future<String> createVehicle({
    required String customerId,
    required String machineId,
    String? licensePlate,
    String? frameNumber,
    String? colorId,
    int? year,
    String? nickname,
    String? notes,
  }) async {
    final id = const Uuid().v4();
    await db.into(db.customerVehicles).insert(
          CustomerVehiclesCompanion.insert(
            id: id,
            customerId: customerId,
            machineId: machineId,
            licensePlate: Value(licensePlate),
            frameNumber: Value(frameNumber),
            colorId: Value(colorId),
            year: Value(year),
            nickname: Value(nickname),
            notes: Value(notes),
            updatedAt: DateTime.now(),
          ),
        );
    return id;
  }

  Future<bool> updateVehicle({
    required String id,
    required String customerId,
    required String machineId,
    String? licensePlate,
    String? frameNumber,
    String? colorId,
    int? year,
    String? nickname,
    String? notes,
  }) async {
    final query = db.update(db.customerVehicles)..where((t) => t.id.equals(id));
    final updates = CustomerVehiclesCompanion(
      customerId: Value(customerId),
      machineId: Value(machineId),
      licensePlate: Value(licensePlate),
      frameNumber: Value(frameNumber),
      colorId: Value(colorId),
      year: Value(year),
      nickname: Value(nickname),
      notes: Value(notes),
      updatedAt: Value(DateTime.now()),
    );
    return await query.write(updates) > 0;
  }

  Future<bool> deleteVehicle(String id) async {
    final now = DateTime.now();
    final query = db.update(db.customerVehicles)..where((t) => t.id.equals(id));
    return await query.write(CustomerVehiclesCompanion(
          deletedAt: Value(now),
          updatedAt: Value(now),
        )) >
        0;
  }

  Future<List<({CustomerVehicle vehicle, List<MaintenanceRecord> records})>> getVehiclesWithRecords(
    String customerId,
  ) async {
    final vehicles = await getVehiclesForCustomer(customerId);
    final results = <({CustomerVehicle vehicle, List<MaintenanceRecord> records})>[];
    for (final vehicle in vehicles) {
      final records = await (db.select(db.maintenanceRecords)
            ..where((t) => t.customerVehicleId.equals(vehicle.id) & t.deletedAt.isNull()))
          .get();
      results.add((vehicle: vehicle, records: records));
    }
    return results;
  }
}
