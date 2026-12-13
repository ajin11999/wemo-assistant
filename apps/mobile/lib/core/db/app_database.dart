import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import 'tables.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    Machines,
    MachineVariants,
    Colors,
    Assemblies,
    AssemblyItems,
    ItemResolutions,
    Dots,
    AssemblyLinks,
    Parts,
    PartNumbers,
    PartColorVariants,
    Aliases,
    ServiceItems,
    PartSubstitutes,
    SyncStates,
    // CRM tables
    Customers,
    CustomerVehicles,
    MaintenanceRecords,
    MaintenanceItems,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(driftDatabase(name: 'wemo_clerk'));

  /// For tests: pass an in-memory or custom executor.
  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (m, from, to) async {
      // This is a disposable read replica: rather than write per-version
      // migrations, drop and recreate every table, then let the sync cursor
      // (reset to '0' because SyncStates is recreated empty) rebuild the whole
      // catalog from the master — including any new tables/columns.
      for (final table in allTables) {
        await m.deleteTable(table.actualTableName);
      }
      await m.createAll();
    },
  );

  /// The 18 mirrored catalog + CRM tables, keyed by the name the sync API uses
  /// (see apps/backend/src/routes/sync.ts `SYNC_TABLES`). Order matches the
  /// canonical parent-first sequence so a full sync inserts parents before children.
  Map<String, TableInfo> get syncTables => {
    'machines': machines,
    'parts': parts,
    'customers': customers,
    'machineVariants': machineVariants,
    'colors': colors,
    'assemblies': assemblies,
    'partNumbers': partNumbers,
    'aliases': aliases,
    'partSubstitutes': partSubstitutes,
    'partColorVariants': partColorVariants,
    'assemblyItems': assemblyItems,
    'assemblyLinks': assemblyLinks,
    'serviceItems': serviceItems,
    'customerVehicles': customerVehicles,
    'itemResolutions': itemResolutions,
    'dots': dots,
    'maintenanceRecords': maintenanceRecords,
    'maintenanceItems': maintenanceItems,
  };

  /// The server owns these tables. CRM rows can have unsent local changes.
  Map<String, TableInfo> get readOnlyCatalogTables => Map.of(syncTables)
    ..remove('customers')
    ..remove('customerVehicles')
    ..remove('maintenanceRecords')
    ..remove('maintenanceItems');

  /// Live row count per mirrored table (soft-deleted rows are already removed).
  Future<Map<String, int>> tableCounts() async {
    final counts = <String, int>{};
    for (final entry in syncTables.entries) {
      final row = await customSelect(
        'SELECT COUNT(*) AS c FROM ${entry.value.actualTableName}',
      ).getSingle();
      counts[entry.key] = row.read<int>('c');
    }
    return counts;
  }
}
