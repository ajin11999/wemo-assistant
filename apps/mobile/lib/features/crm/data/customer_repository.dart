import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/db/app_database.dart';

/// Repository for managing customers.
class CustomerRepository {
  CustomerRepository(this.db);

  final AppDatabase db;

  /// Reactive stream of live customers sorted by most recently updated.
  Stream<List<Customer>> watchAllCustomers() {
    return (db.select(db.customers)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm(expression: t.updatedAt, mode: OrderingMode.desc)]))
        .watch();
  }

  /// Get all live customers sorted by last updated.
  Future<List<Customer>> getAllCustomers() async {
    return (db.select(db.customers)
          ..where((t) => t.deletedAt.isNull())
          ..orderBy([(t) => OrderingTerm(expression: t.updatedAt, mode: OrderingMode.desc)]))
        .get();
  }

  /// Get a live customer by ID.
  Future<Customer?> getCustomer(String id) async {
    return (db.select(db.customers)..where((t) => t.id.equals(id) & t.deletedAt.isNull()))
        .getSingleOrNull();
  }

  /// Search live customers by name, phone, email, tag, or address.
  Future<List<Customer>> searchCustomers(String query) async {
    if (query.trim().isEmpty) return getAllCustomers();

    final searchPattern = '%${query.trim()}%';
    return (db.select(db.customers)
          ..where(
            (t) =>
                t.deletedAt.isNull() &
                (t.name.like(searchPattern) |
                    t.phone.like(searchPattern) |
                    t.phoneAlt.like(searchPattern) |
                    t.email.like(searchPattern) |
                    t.tag.like(searchPattern) |
                    t.address.like(searchPattern)),
          )
          ..orderBy([(t) => OrderingTerm(expression: t.updatedAt, mode: OrderingMode.desc)])
          ..limit(50))
        .get();
  }

  Future<String> createCustomer({
    required String name,
    String? phone,
    String? phoneAlt,
    String? email,
    String? address,
    String? notes,
    String? tag,
  }) async {
    final id = const Uuid().v4();
    await db.into(db.customers).insert(
          CustomersCompanion.insert(
            id: id,
            name: name.trim(),
            phone: Value(phone),
            phoneAlt: Value(phoneAlt),
            email: Value(email),
            address: Value(address),
            notes: Value(notes),
            tag: Value(tag),
            updatedAt: DateTime.now(),
          ),
        );
    return id;
  }

  Future<bool> updateCustomer({
    required String id,
    required String name,
    String? phone,
    String? phoneAlt,
    String? email,
    String? address,
    String? notes,
    String? tag,
  }) async {
    final query = db.update(db.customers)..where((t) => t.id.equals(id));
    final updates = CustomersCompanion(
      name: Value(name.trim()),
      phone: Value(phone),
      phoneAlt: Value(phoneAlt),
      email: Value(email),
      address: Value(address),
      notes: Value(notes),
      tag: Value(tag),
      updatedAt: Value(DateTime.now()),
    );
    return await query.write(updates) > 0;
  }

  Future<bool> deleteCustomer(String id) async {
    final now = DateTime.now();
    final query = db.update(db.customers)..where((t) => t.id.equals(id));
    return await query.write(CustomersCompanion(
          deletedAt: Value(now),
          updatedAt: Value(now),
        )) >
        0;
  }

  /// Get a live customer with all of their live vehicles.
  Future<({Customer customer, List<CustomerVehicle> vehicles})?> getCustomerWithVehicles(
    String customerId,
  ) async {
    final customer = await getCustomer(customerId);
    if (customer == null) return null;

    final vehicles = await (db.select(db.customerVehicles)
          ..where((t) => t.customerId.equals(customerId) & t.deletedAt.isNull()))
        .get();

    return (customer: customer, vehicles: vehicles);
  }
}
