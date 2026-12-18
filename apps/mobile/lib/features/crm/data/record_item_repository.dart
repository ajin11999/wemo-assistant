import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/db/app_database.dart';
import '../../../core/util/format.dart';

/// Repository for managing maintenance record items and warranty lookups.
class RecordItemRepository {
  RecordItemRepository(this.db);

  final AppDatabase db;

  Future<List<MaintenanceItem>> getItemsForRecord(String recordId) async {
    return (db.select(db.maintenanceItems)
          ..where((t) => t.maintenanceRecordId.equals(recordId) & t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm(expression: t.sortOrder)]))
        .get();
  }

  Future<MaintenanceItem?> getItem(String id) async {
    return (db.select(db.maintenanceItems)
          ..where((t) => t.id.equals(id) & t.deletedAt.isNull()))
        .getSingleOrNull();
  }

  Future<String> createItem({
    required String maintenanceRecordId,
    required String category,
    String? partId,
    String? partNumberId,
    String? partNumber,
    String? brand,
    int quantity = 1,
    bool hasWarranty = false,
    int? warrantyPeriodValue,
    String? warrantyPeriodUnit,
    DateTime? warrantyStartDate,
    int? warrantyExpiryDateMs,
    String? warrantyNotes,
    int? unitPrice,
    String? notes,
    int sortOrder = 0,
  }) async {
    final startMs = hasWarranty
        ? (warrantyStartDate?.millisecondsSinceEpoch ?? DateTime.now().millisecondsSinceEpoch)
        : null;
    final expiryMs = hasWarranty && startMs != null && warrantyPeriodValue != null && warrantyPeriodUnit != null
        ? calculateWarrantyExpiryMs(startMs, warrantyPeriodValue, warrantyPeriodUnit)
        : (hasWarranty ? warrantyExpiryDateMs : null);

    final id = const Uuid().v4();
    await db.into(db.maintenanceItems).insert(
          MaintenanceItemsCompanion.insert(
            id: id,
            maintenanceRecordId: maintenanceRecordId,
            category: category,
            partId: Value(partId),
            partNumberId: Value(partNumberId),
            partNumber: Value(partNumber),
            brand: Value(brand),
            quantity: Value(quantity),
            hasWarranty: Value(hasWarranty),
            warrantyPeriodValue: Value(hasWarranty ? warrantyPeriodValue : null),
            warrantyPeriodUnit: Value(hasWarranty ? warrantyPeriodUnit : null),
            warrantyStartDate: Value(startMs),
            warrantyExpiryDate: Value(expiryMs),
            warrantyNotes: Value(hasWarranty ? warrantyNotes : null),
            unitPrice: Value(unitPrice),
            notes: Value(notes),
            sortOrder: Value(sortOrder),
            updatedAt: DateTime.now(),
          ),
        );
    return id;
  }

  Future<bool> updateItem({
    required String id,
    required String category,
    String? partId,
    String? partNumberId,
    String? partNumber,
    String? brand,
    required int quantity,
    required bool hasWarranty,
    int? warrantyPeriodValue,
    String? warrantyPeriodUnit,
    DateTime? warrantyStartDate,
    int? warrantyExpiryDateMs,
    String? warrantyNotes,
    int? unitPrice,
    String? notes,
  }) async {
    final startMs = hasWarranty
        ? (warrantyStartDate?.millisecondsSinceEpoch ?? DateTime.now().millisecondsSinceEpoch)
        : null;
    final expiryMs = hasWarranty && startMs != null && warrantyPeriodValue != null && warrantyPeriodUnit != null
        ? calculateWarrantyExpiryMs(startMs, warrantyPeriodValue, warrantyPeriodUnit)
        : (hasWarranty ? warrantyExpiryDateMs : null);

    final query = db.update(db.maintenanceItems)..where((t) => t.id.equals(id));
    final updates = MaintenanceItemsCompanion(
      category: Value(category),
      partId: Value(partId),
      partNumberId: Value(partNumberId),
      partNumber: Value(partNumber),
      brand: Value(brand),
      quantity: Value(quantity),
      hasWarranty: Value(hasWarranty),
      warrantyPeriodValue: Value(hasWarranty ? warrantyPeriodValue : null),
      warrantyPeriodUnit: Value(hasWarranty ? warrantyPeriodUnit : null),
      warrantyStartDate: Value(startMs),
      warrantyExpiryDate: Value(expiryMs),
      warrantyNotes: Value(hasWarranty ? warrantyNotes : null),
      unitPrice: Value(unitPrice),
      notes: Value(notes),
      updatedAt: Value(DateTime.now()),
    );
    return await query.write(updates) > 0;
  }

  Future<bool> deleteItem(String id) async {
    final now = DateTime.now();
    final query = db.update(db.maintenanceItems)..where((t) => t.id.equals(id));
    return await query.write(MaintenanceItemsCompanion(
          deletedAt: Value(now),
          updatedAt: Value(now),
        )) >
        0;
  }

  /// Returns live warranty items expiring within [days] (or recently expired within 14 days),
  /// enriched with customer and record details, ordered soonest-first.
  Future<List<({MaintenanceItem item, String? customerName, String? customerPhone, String? recordDescription})>>
      getWarrantyOverview({int days = 30}) async {
    final now = DateTime.now();
    final pastWindow = now.subtract(const Duration(days: 14)).millisecondsSinceEpoch;
    final futureWindow = now.add(Duration(days: days)).millisecondsSinceEpoch;

    final allItems = await (db.select(db.maintenanceItems)
          ..where((t) =>
              t.deletedAt.isNull() & t.hasWarranty.equals(true) & t.warrantyExpiryDate.isNotNull()))
        .get();

    final matching = allItems.where((item) {
      final exp = item.warrantyExpiryDate;
      return exp != null && exp >= pastWindow && exp <= futureWindow;
    }).toList()
      ..sort((a, b) => (a.warrantyExpiryDate ?? 0).compareTo(b.warrantyExpiryDate ?? 0));

    final results = <({MaintenanceItem item, String? customerName, String? customerPhone, String? recordDescription})>[];
    for (final item in matching) {
      final rec = await (db.select(db.maintenanceRecords)
            ..where((t) => t.id.equals(item.maintenanceRecordId) & t.deletedAt.isNull()))
          .getSingleOrNull();
      if (rec == null) continue;
      final cust = await (db.select(db.customers)
            ..where((t) => t.id.equals(rec.customerId) & t.deletedAt.isNull()))
          .getSingleOrNull();
      results.add((
        item: item,
        customerName: cust?.name,
        customerPhone: cust?.phone,
        recordDescription: rec.description,
      ));
    }
    return results;
  }
}
