import 'dart:convert';
import 'dart:ui';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wemo_clerk/core/db/app_database.dart';
import 'package:wemo_clerk/core/images/image_store.dart';
import 'package:wemo_clerk/core/settings/app_settings.dart';
import 'package:wemo_clerk/features/browse/data/catalog_repository.dart';
import 'package:wemo_clerk/features/sync/data/sync_repository.dart';
import 'package:wemo_clerk/features/sync/sync_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late SyncRepository repo;
  final timestamp = DateTime.utc(2026);

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = SyncRepository(db);
  });
  tearDown(() => db.close());

  test('parts list includes unmapped positions and groups repeated callouts', () async {
    for (final ref in ['1', '2']) {
      await db.into(db.assemblyItems).insert(AssemblyItemsCompanion.insert(
        id: 'item$ref', assemblyId: 'diagram', refNo: ref, updatedAt: timestamp,
      ));
    }
    for (final n in [1, 2]) {
      await db.into(db.dots).insert(DotsCompanion.insert(
        id: 'dot$n', assemblyItemId: 'item1', x: n / 4, y: 0.5, updatedAt: timestamp,
      ));
    }
    final items = await CatalogRepository(db).diagramItems('diagram');
    expect(items, hasLength(2));
    expect(items.singleWhere((i) => i.refNo == '1').centers,
        unorderedEquals([const Offset(0.25, 0.5), const Offset(0.5, 0.5)]));
    expect(items.singleWhere((i) => i.refNo == '2').centers, isEmpty);
  });

  test('full sync preserves local data through rejected push and interrupted pull', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = AppSettings(await SharedPreferences.getInstance());
    await db.into(db.customers).insert(CustomersCompanion.insert(
      id: 'local', name: 'Offline customer', updatedAt: timestamp,
    ));
    await db.into(db.parts).insert(PartsCompanion.insert(
      id: 'old', nameRaw: 'Old part', updatedAt: timestamp,
    ));
    await repo.saveCursor('123');
    final sync = SyncController(db: db, settings: settings, imageStore: ImageStore());
    var mode = 'reject';
    final calls = <String>[];
    final api = MockClient((request) async {
      calls.add(request.method);
      if (request.method == 'POST') {
        expect(jsonDecode(request.body)['tables']['customers'].single['id'], 'local');
        return http.Response(jsonEncode({
          'ok': true,
          'processed': {'customers': {'inserted': mode == 'reject' ? 0 : 1, 'updated': 0, 'deleted': 0}},
        }), 200);
      }
      if (request.url.queryParameters['cursor'] == '0') {
        return http.Response(jsonEncode({
          'tables': {'parts': []}, 'cursor': 'page2', 'hasMore': true,
        }), 200);
      }
      if (mode == 'interrupt') return http.Response('offline', 503);
      return http.Response(jsonEncode({'tables': {}, 'cursor': '456', 'hasMore': false}), 200);
    });

    await http.runWithClient(sync.forceFullSync, () => api);
    expect(calls, ['POST']);
    expect(sync.status, SyncStatus.error);
    mode = 'interrupt';
    await http.runWithClient(sync.forceFullSync, () => api);
    expect(sync.status, SyncStatus.error);
    expect(await repo.currentCursor(), '123');
    expect(await db.select(db.parts).get(), hasLength(1));
    expect(await db.select(db.customers).get(), hasLength(1));

    mode = 'complete';
    await http.runWithClient(sync.forceFullSync, () => api);
    expect(sync.status, SyncStatus.success, reason: sync.errorMessage);
    expect(await repo.currentCursor(), '456');
    expect(await db.select(db.parts).get(), isEmpty);
    expect(await db.select(db.customers).get(), hasLength(1));
    sync.dispose();
  });
}
