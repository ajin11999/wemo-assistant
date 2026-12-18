import 'package:flutter/foundation.dart';

import '../../core/db/app_database.dart';
import '../../core/images/image_store.dart';
import '../../core/settings/app_settings.dart';
import 'data/image_sync.dart';
import 'data/sync_api.dart';
import 'data/sync_repository.dart';

enum SyncStatus { idle, syncing, success, error }

/// Drives the delta-sync loop and exposes state for the sync screen.
///
/// Uploads local CRM changes before refreshing the catalog and image cache.
class SyncController extends ChangeNotifier {
  SyncController({required this.db, required this.settings, required this.imageStore})
    : _repo = SyncRepository(db) {
    _load();
  }

  final AppDatabase db;
  final AppSettings settings;
  final ImageStore imageStore;
  final SyncRepository _repo;

  SyncStatus status = SyncStatus.idle;
  String? errorMessage;
  String syncPhase = '';
  int pagesPulled = 0;
  int rowsPulled = 0;
  int rowsPushed = 0;
  int imagesFetched = 0;
  int pendingCrmCount = 0;
  DateTime? lastSyncedAt;
  Map<String, int> tableCounts = const {};

  Future<void> _load() async {
    lastSyncedAt = await _repo.lastSyncedAt();
    tableCounts = await db.tableCounts();
    pendingCrmCount = await _countPendingCrm(lastSyncedAt);
    notifyListeners();
  }

  Future<int> _countPendingCrm(DateTime? since) async {
    final pending = await _repo.getPendingCrmChanges(since);
    return pending.values.fold<int>(0, (sum, list) => sum + list.length);
  }

  Future<void> refreshCounts() async {
    lastSyncedAt = await _repo.lastSyncedAt();
    tableCounts = await db.tableCounts();
    pendingCrmCount = await _countPendingCrm(lastSyncedAt);
    notifyListeners();
  }

  Future<void> syncNow({bool isFullSync = false}) async {
    if (status == SyncStatus.syncing) return;
    status = SyncStatus.syncing;
    errorMessage = null;
    syncPhase = 'Uploading local CRM changes…';
    pagesPulled = 0;
    rowsPulled = 0;
    rowsPushed = 0;
    imagesFetched = 0;
    notifyListeners();

    final api = SyncApi(baseUrl: settings.baseUrl, apiKey: settings.apiKey);
    final imageDeltas = <String, AssemblyImageDelta>{};
    try {
      // 1. Push pending local CRM changes to backend
      final pendingCrm = await _repo.getPendingCrmChanges(await _repo.lastSyncedAt());
      if (pendingCrm.isNotEmpty) {
        final receipt = await api.push(pendingCrm);
        for (final entry in pendingCrm.entries) {
          final counts = receipt['processed']?[entry.key];
          if (counts == null ||
              counts['inserted'] + counts['updated'] + counts['deleted'] != entry.value.length) {
            throw SyncApiException('Some local changes could not be uploaded. Sync again to retry.');
          }
          rowsPushed += entry.value.length;
        }
      }

      // 2. Pull deltas from server
      syncPhase = 'Downloading catalog updates…';
      notifyListeners();
      final unseen = isFullSync ? await _repo.catalogIds() : null;
      final returnedTables = <String>{};
      var cursor = isFullSync ? '0' : await _repo.currentCursor();
      while (true) {
        final page = await api.fetch(cursor: cursor);
        await _repo.applyPage(page.tables);
        cursor = page.cursor;
        if (unseen == null) {
          await _repo.saveCursor(cursor);
        } else {
          returnedTables.addAll(page.tables.keys);
          for (final entry in page.tables.entries) {
            unseen[entry.key]?.removeAll(entry.value.map((row) => row['id']));
          }
          if (!page.hasMore) {
            unseen.removeWhere((name, _) => !returnedTables.contains(name));
            await _repo.finishFullSync(unseen, cursor);
          }
        }

        for (final row in page.tables['assemblies'] ?? const []) {
          imageDeltas[row['id'] as String] = AssemblyImageDelta(
            id: row['id'] as String,
            hasImage: row['imageRef'] != null,
            deleted: row['deletedAt'] != null,
          );
        }

        pagesPulled++;
        rowsPulled += page.tables.values.fold<int>(0, (sum, rows) => sum + rows.length);
        notifyListeners();

        if (!page.hasMore) break;
      }

      // 3. Cache diagram images (best-effort)
      syncPhase = 'Caching diagram images…';
      notifyListeners();
      final imageResult = await ImageSyncService(
        api: api,
        store: imageStore,
      ).sync(imageDeltas.values, skipExisting: isFullSync);
      imagesFetched = imageResult.fetched;

      await _repo.markSynced(DateTime.now());
      lastSyncedAt = await _repo.lastSyncedAt();
      tableCounts = await db.tableCounts();
      pendingCrmCount = await _countPendingCrm(lastSyncedAt);
      syncPhase = '';
      status = SyncStatus.success;
    } catch (e) {
      errorMessage = e is SyncApiException ? e.message : '$e';
      syncPhase = '';
      status = SyncStatus.error;
    } finally {
      api.dispose();
      notifyListeners();
    }
  }

  /// Reconcile the read-only catalog from cursor zero after pushing local edits.
  Future<void> forceFullSync() => syncNow(isFullSync: true);
}
