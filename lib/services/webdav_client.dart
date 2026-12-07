import 'dart:convert';

import 'package:http/http.dart' as http;

import '../logic/sync_record.dart';
import 'nutstore_exception.dart';

/// Nutstore WebDAV. The free plan is enough when only changed files are sent.
class WebDavClient {
  WebDavClient({
    required this.baseUrl,
    required this.email,
    required this.appPassword,
    http.Client? httpClient,
  }) : _client = httpClient ?? http.Client();

  static const folderName = '保鲜记';

  final String baseUrl;
  final String email;
  final String appPassword;
  final http.Client _client;

  String get _basic => 'Basic ${base64Encode(utf8.encode('$email:$appPassword'))}';

  Uri _uri(String child) {
    final root = baseUrl.endsWith('/') ? baseUrl : '$baseUrl/';
    return Uri.parse('$root${Uri.encodeComponent(folderName)}/$child');
  }

  Uri get _folderUri {
    final root = baseUrl.endsWith('/') ? baseUrl : '$baseUrl/';
    return Uri.parse('$root${Uri.encodeComponent(folderName)}/');
  }

  Future<void> probe() async {
    final root = baseUrl.endsWith('/') ? baseUrl : '$baseUrl/';
    final response = await _send(
      'PROPFIND',
      Uri.parse(root),
      depth: '0',
      body: _propfind,
      contentType: 'application/xml; charset=utf-8',
    );
    _throwIfBad(response, authHint: true);
  }

  Future<void> ensureFolders() async {
    await _mkcol(_folderUri);
    await _mkcol(_uri('photos/'));
  }

  Future<RemoteLedger> fetchLedger() async {
    final response = await _send('GET', _uri('ledger.json'));
    if (response.statusCode == 404) {
      return const RemoteLedger(records: [], etag: null);
    }
    _throwIfBad(response, authHint: true);
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    if (decoded is! Map) {
      throw NutstoreException('坚果云上的账本读不懂。这台手机上的记录还在。');
    }
    final raw = decoded['records'];
    final records = <SyncRecord>[];
    if (raw is List) {
      for (final item in raw) {
        if (item is Map) {
          records.add(SyncRecord.fromJson(Map<String, Object?>.from(item)));
        }
      }
    }
    final removed = <String>[];
    final rawRemoved = decoded['removed'];
    if (rawRemoved is List) {
      for (final id in rawRemoved) {
        if (id is String && id.isNotEmpty) removed.add(id);
      }
    }
    final places = <PlaceRecord>[];
    final rawPlaces = decoded['places'];
    if (rawPlaces is List) {
      for (final item in rawPlaces) {
        if (item is Map) places.add(PlaceRecord.fromJson(Map<String, Object?>.from(item)));
      }
    }
    return RemoteLedger(records: records, removed: removed, places: places, etag: _etag(response));
  }

  Future<void> deletePhoto(String syncId) async {
    final response = await _send('DELETE', _uri('photos/$syncId.jpg'));
    if (response.statusCode == 404) return;
    _throwIfBad(response, authHint: false);
  }

  Future<String?> uploadLedger(String json, {String? ifMatch}) async {
    final response = await _send(
      'PUT',
      _uri('ledger.json'),
      body: json,
      contentType: 'application/json; charset=utf-8',
      ifMatch: ifMatch,
    );
    if (response.statusCode == 412) throw ManifestConflict();
    _throwIfBad(response, authHint: true);
    return _etag(response);
  }

  Future<void> uploadPhoto(String syncId, List<int> bytes) async {
    final response = await _send(
      'PUT',
      _uri('photos/$syncId.jpg'),
      bodyBytes: bytes,
      contentType: 'image/jpeg',
    );
    _throwIfBad(response, authHint: false);
  }

  Future<List<int>> downloadPhoto(String syncId) async {
    final response = await _send('GET', _uri('photos/$syncId.jpg'));
    if (response.statusCode == 404) {
      throw NutstoreException('有一张照片在坚果云上找不到，下次同步会再试。');
    }
    _throwIfBad(response, authHint: false);
    return response.bodyBytes;
  }

  Future<void> _mkcol(Uri uri) async {
    final response = await _send('MKCOL', uri);
    if (response.statusCode == 201 || response.statusCode == 200 || response.statusCode == 204 || response.statusCode == 405 || response.statusCode == 301) {
      return;
    }
    _throwIfBad(response, authHint: true);
  }

  Future<http.Response> _send(
    String method,
    Uri uri, {
    String? depth,
    String? body,
    List<int>? bodyBytes,
    String? contentType,
    String? ifMatch,
  }) async {
    final request = http.Request(method, uri);
    request.headers['Authorization'] = _basic;
    if (depth != null) request.headers['Depth'] = depth;
    if (contentType != null) request.headers['Content-Type'] = contentType;
    if (ifMatch != null && ifMatch.isNotEmpty) request.headers['If-Match'] = ifMatch;
    if (bodyBytes != null) {
      request.bodyBytes = bodyBytes;
    } else if (body != null) {
      // Never use request.body: some servers answer with charset=ISO-8859-1,
      // and the matching upload must still be raw UTF-8 bytes.
      request.bodyBytes = utf8.encode(body);
    }
    try {
      final streamed = await _client.send(request).timeout(const Duration(seconds: 30));
      return await http.Response.fromStream(streamed);
    } on ManifestConflict {
      rethrow;
    } catch (error) {
      if (error is NutstoreException) rethrow;
      throw NutstoreException('连不上坚果云。请检查网络。这台手机上的记录还在。');
    }
  }

  void _throwIfBad(http.Response response, {required bool authHint}) {
    final code = response.statusCode;
    if (code >= 200 && code < 300) return;
    if (code == 401 || code == 403) {
      throw NutstoreException(authHint ? '账号或应用密码不对。请填坚果云生成的应用密码，不是登录密码。' : '坚果云拒绝了这次同步。请核对应用密码。');
    }
    throw NutstoreException('坚果云没有完成同步（$code）。这台手机上的记录还在。');
  }

  String? _etag(http.Response response) {
    final value = response.headers['etag'];
    if (value == null || value.isEmpty) return null;
    return value;
  }

  static const _propfind = '''
<?xml version="1.0" encoding="utf-8"?>
<d:propfind xmlns:d="DAV:"><d:prop><d:getetag/></d:prop></d:propfind>
''';
}

class RemoteLedger {
  const RemoteLedger({required this.records, required this.etag, this.removed = const [], this.places = const []});

  final List<SyncRecord> records;
  final List<String> removed;
  final List<PlaceRecord> places;
  final String? etag;
}
