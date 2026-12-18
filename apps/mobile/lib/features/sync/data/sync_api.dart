import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

/// One page of the delta-sync response from `GET /sync`.
class SyncPage {
  SyncPage({required this.cursor, required this.hasMore, required this.tables});

  final String cursor;
  final bool hasMore;

  /// tableName -> list of row maps.
  final Map<String, List<Map<String, dynamic>>> tables;
}

class SyncApiException implements Exception {
  SyncApiException(this.message);
  final String message;
  @override
  String toString() => 'SyncApiException: $message';
}

/// Thin HTTP client for sync & auth-check endpoints.
class SyncApi {
  SyncApi({
    required this.baseUrl,
    this.apiKey = '',
    http.Client? client,
    this.timeout = const Duration(seconds: 30),
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null;

  final String baseUrl;
  final String apiKey;
  final Duration timeout;
  final http.Client _client;
  final bool _ownsClient;

  Map<String, String> get _headers =>
      apiKey.isEmpty ? const {} : {'Authorization': 'Bearer $apiKey'};

  String get _cleanBase => baseUrl.endsWith('/') ? baseUrl.substring(0, baseUrl.length - 1) : baseUrl;

  /// Verifies the backend URL and API key via `GET /auth/clerk-check`.
  Future<void> checkAuth() async {
    final uri = Uri.parse('$_cleanBase/auth/clerk-check');
    final http.Response res;
    try {
      res = await _client.get(uri, headers: _headers).timeout(const Duration(seconds: 10));
    } catch (e) {
      throw SyncApiException('Cannot reach $_cleanBase ($e)');
    }
    if (res.statusCode == 401) {
      throw SyncApiException('Not authorized — check your API key.');
    }
    if (res.statusCode != 200) {
      throw SyncApiException('Server returned HTTP ${res.statusCode}');
    }
  }

  Future<SyncPage> fetch({required String cursor, int? limit}) async {
    final uri = Uri.parse('$_cleanBase/sync').replace(
      queryParameters: {
        'cursor': cursor.isEmpty ? '0' : cursor,
        if (limit != null) 'limit': '$limit',
      },
    );

    final http.Response res;
    try {
      res = await _client.get(uri, headers: _headers).timeout(timeout);
    } catch (e) {
      throw SyncApiException('cannot reach $_cleanBase ($e)');
    }
    if (res.statusCode == 401) {
      throw SyncApiException('Not authorized — check the API key on the Sync screen.');
    }
    if (res.statusCode != 200) {
      throw SyncApiException('HTTP ${res.statusCode} from $uri');
    }

    final Map<String, dynamic> body;
    try {
      body = jsonDecode(res.body) as Map<String, dynamic>;
    } catch (e) {
      throw SyncApiException('bad JSON from $uri ($e)');
    }

    final rawTables = body['tables'];
    final nextCursor = body['cursor'];
    final hasMore = body['hasMore'];
    if (rawTables is! Map<String, dynamic> || hasMore is! bool ||
        (nextCursor is! int && nextCursor is! String) || '$nextCursor'.isEmpty ||
        (hasMore && '$nextCursor' == cursor)) {
      throw SyncApiException('Incomplete sync page from $uri');
    }
    final tables = <String, List<Map<String, dynamic>>>{
      for (final entry in rawTables.entries)
        entry.key: (entry.value as List<dynamic>).cast<Map<String, dynamic>>(),
    };

    return SyncPage(
      cursor: '$nextCursor',
      hasMore: hasMore,
      tables: tables,
    );
  }

  /// Fetch an assembly's diagram image bytes. Returns null on 404 (no image).
  Future<Uint8List?> fetchImage(String assemblyId) async {
    final uri = Uri.parse('$_cleanBase/assemblies/$assemblyId/image');

    final http.Response res;
    try {
      res = await _client.get(uri, headers: _headers).timeout(timeout);
    } catch (e) {
      throw SyncApiException('cannot reach $_cleanBase ($e)');
    }
    if (res.statusCode == 404) return null;
    if (res.statusCode != 200) throw SyncApiException('HTTP ${res.statusCode} from $uri');
    return res.bodyBytes;
  }

  void dispose() {
    if (_ownsClient) _client.close();
  }

  /// Push local CRM changes back to the server (`POST /sync/push`).
  Future<Map<String, dynamic>> push(Map<String, List<Map<String, dynamic>>> tables) async {
    final uri = Uri.parse('$_cleanBase/sync/push');

    final http.Response res;
    try {
      res = await _client.post(
        uri,
        headers: {..._headers, 'Content-Type': 'application/json'},
        body: jsonEncode({'tables': tables}),
      ).timeout(timeout);
    } catch (e) {
      throw SyncApiException('cannot reach $_cleanBase ($e)');
    }
    if (res.statusCode == 401) {
      throw SyncApiException('Not authorized — check the API key on the Sync screen.');
    }
    if (res.statusCode != 200) {
      String msg = 'HTTP ${res.statusCode} from $uri';
      try {
        final body = jsonDecode(res.body);
        if (body is Map && body.containsKey('error')) {
          msg = '${body['error']}${body['details'] != null ? ': ${body['details']}' : ''}';
        }
      } catch (_) {}
      throw SyncApiException(msg);
    }

    try {
      return jsonDecode(res.body) as Map<String, dynamic>;
    } catch (e) {
      throw SyncApiException('bad JSON from $uri ($e)');
    }
  }
}
