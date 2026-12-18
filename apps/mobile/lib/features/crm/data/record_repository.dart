import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/db/app_database.dart';

/// Repository for managing maintenance records.
class RecordRepository {
  RecordRepository(this.db);

  final AppDatabase db;

  Future<List<MaintenanceRecord>> getAllRecords() async {
    return (db.select(db.maintenanceRecords)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm(expression: t.date, mode: OrderingMode.desc)]))
        .get();
  }

  Future<List<MaintenanceRecord>> getRecordsForCustomer(String customerId) async {
    return (db.select(db.maintenanceRecords)
          ..where((t) => t.customerId.equals(customerId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm(expression: t.date, mode: OrderingMode.desc)]))
        .get();
  }

  Future<List<MaintenanceRecord>> getRecordsForVehicle(String vehicleId) async {
    return (db.select(db.maintenanceRecords)
          ..where((t) => t.customerVehicleId.equals(vehicleId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm(expression: t.date, mode: OrderingMode.desc)]))
        .get();
  }

  Future<MaintenanceRecord?> getRecord(String id) async {
    return (db.select(db.maintenanceRecords)
          ..where((t) => t.id.equals(id) & t.deletedAt.isNull()))
        .getSingleOrNull();
  }

  Future<({
    MaintenanceRecord record,
    Customer? customer,
    CustomerVehicle? vehicle,
    String? vehicleLabel,
    List<MaintenanceItem> items,
  })?> getRecordFull(String recordId) async {
    final record = await getRecord(recordId);
    if (record == null) return null;

    final customer = await (db.select(db.customers)
          ..where((t) => t.id.equals(record.customerId) & t.deletedAt.isNull()))
        .getSingleOrNull();
    final items = await (db.select(db.maintenanceItems)
          ..where((t) => t.maintenanceRecordId.equals(recordId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm(expression: t.sortOrder)]))
        .get();

    CustomerVehicle? vehicle;
    String? vehicleLabel;
    if (record.customerVehicleId != null) {
      vehicle = await (db.select(db.customerVehicles)
            ..where((t) => t.id.equals(record.customerVehicleId!) & t.deletedAt.isNull()))
          .getSingleOrNull();
      if (vehicle != null) {
        final machine = await (db.select(db.machines)
              ..where((t) => t.id.equals(vehicle!.machineId)))
            .getSingleOrNull();
        final parts = [
          if (vehicle.nickname != null && vehicle.nickname!.trim().isNotEmpty) vehicle.nickname!.trim(),
          if (machine != null) '${machine.brand} ${machine.model}',
          if (vehicle.licensePlate != null && vehicle.licensePlate!.trim().isNotEmpty)
            vehicle.licensePlate!.trim(),
        ];
        vehicleLabel = parts.isEmpty ? 'Vehicle' : parts.join(' · ');
      }
    }

    return (
      record: record,
      customer: customer,
      vehicle: vehicle,
      vehicleLabel: vehicleLabel,
      items: items,
    );
  }

  Future<String> createRecord({
    required String customerId,
    String? customerVehicleId,
    required String type,
    DateTime? date,
    required String description,
    String? technicianId,
    String? clerkId,
    String? invoiceNumber,
    int? totalAmount,
    String? notes,
  }) async {
    final id = const Uuid().v4();
    await db.into(db.maintenanceRecords).insert(
          MaintenanceRecordsCompanion.insert(
            id: id,
            customerId: customerId,
            customerVehicleId: Value(customerVehicleId),
            type: type,
            date: date?.millisecondsSinceEpoch ?? DateTime.now().millisecondsSinceEpoch,
            description: description.trim(),
            technicianId: Value(technicianId),
            clerkId: Value(clerkId),
            invoiceNumber: Value(invoiceNumber),
            totalAmount: Value(totalAmount),
            notes: Value(notes),
            updatedAt: DateTime.now(),
          ),
        );
    return id;
  }

  Future<bool> updateRecord({
    required String id,
    required String customerId,
    String? customerVehicleId,
    required String type,
    DateTime? date,
    required String description,
    String? technicianId,
    String? clerkId,
    String? invoiceNumber,
    int? totalAmount,
    String? notes,
  }) async {
    final query = db.update(db.maintenanceRecords)..where((t) => t.id.equals(id));
    final updates = MaintenanceRecordsCompanion(
      customerId: Value(customerId),
      customerVehicleId: Value(customerVehicleId),
      type: Value(type),
      date: date != null ? Value(date.millisecondsSinceEpoch) : const Value.absent(),
      description: Value(description.trim()),
      technicianId: technicianId != null ? Value(technicianId) : const Value.absent(),
      clerkId: clerkId != null ? Value(clerkId) : const Value.absent(),
      invoiceNumber: Value(invoiceNumber),
      totalAmount: Value(totalAmount),
      notes: Value(notes),
      updatedAt: Value(DateTime.now()),
    );
    return await query.write(updates) > 0;
  }

  Future<bool> deleteRecord(String id) async {
    final now = DateTime.now();
    final query = db.update(db.maintenanceRecords)..where((t) => t.id.equals(id));
    return await query.write(MaintenanceRecordsCompanion(
          deletedAt: Value(now),
          updatedAt: Value(now),
        )) >
        0;
  }

  Future<List<MaintenanceRecord>> getRecentRecords({int limit = 10}) async {
    return (db.select(db.maintenanceRecords)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm(expression: t.date, mode: OrderingMode.desc)])
          ..limit(limit))
        .get();
  }
}
