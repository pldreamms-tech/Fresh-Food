import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/food_repository.dart';
import '../logic/sync_record.dart';
import '../services/nutstore_exception.dart';
import '../services/photo_store.dart';
import '../services/webdav_client.dart';

class ShareStatus {
  const ShareStatus({
    required this.enabled,
    required this.email,
    this.lastSync,
    this.lastError,
  });

  final bool enabled;
  final String email;
  final DateTime? lastSync;
  final String? lastError;
}

/// Keeps the Nutstore app password in Android keystore, not in plain preferences.
class NutstoreCredentials {
  NutstoreCredentials({FlutterSecureStorage? secure, this._preferences})
    : _secure = secure ?? const FlutterSecureStorage();

  static const webDavUrl = 'https://dav.jianguoyun.com/dav/';
  static const _emailKey = 'nutstore_email';
  static const _enabledKey = 'nutstore_enabled';
  static const _passwordKey = 'nutstore_app_password';
  static const _lastSyncKey = 'nutstore_last_sync';
  static const _lastErrorKey = 'nutstore_last_error';

  final FlutterSecureStorage _secure;
  SharedPreferences? _preferences;

  Future<SharedPreferences> get _prefs async => _preferences ??= await SharedPreferences.getInstance();

  Future<ShareStatus> status() async {
    final prefs = await _prefs;
    final last = prefs.getString(_lastSyncKey);
    return ShareStatus(
      enabled: prefs.getBool(_enabledKey) ?? false,
      email: prefs.getString(_emailKey) ?? '',
      lastSync: last == null ? null : DateTime.tryParse(last)?.toLocal(),
      lastError: prefs.getString(_lastErrorKey),
    );
  }

  Future<({String email, String password})?> readSecret() async {
    final prefs = await _prefs;
    if (!(prefs.getBool(_enabledKey) ?? false)) return null;
    final email = prefs.getString(_emailKey) ?? '';
    final password = await _secure.read(key: _passwordKey) ?? '';
    if (email.isEmpty || password.isEmpty) return null;
    return (email: email, password: password);
  }

  Future<void> save({required String email, required String appPassword}) async {
    final prefs = await _prefs;
    await prefs.setString(_emailKey, email.trim());
    await prefs.setBool(_enabledKey, true);
    await _secure.write(key: _passwordKey, value: appPassword.trim());
    await prefs.remove(_lastErrorKey);
  }

  Future<void> disconnect() async {
    final prefs = await _prefs;
    await prefs.setBool(_enabledKey, false);
    await _secure.delete(key: _passwordKey);
  }

  Future<void> rememberSuccess() async {
    final prefs = await _prefs;
    await prefs.setString(_lastSyncKey, DateTime.now().toUtc().toIso8601String());
    await prefs.remove(_lastErrorKey);
  }

  Future<void> rememberError(String message) async {
    final prefs = await _prefs;
    await prefs.setString(_lastErrorKey, message);
  }
}

class HouseholdSync {
  HouseholdSync({required this.repository, NutstoreCredentials? credentials, WebDavClient Function(String email, String password)? clientBuilder})
    : credentials = credentials ?? NutstoreCredentials(),
      _clientBuilder = clientBuilder ?? ((email, password) => WebDavClient(baseUrl: NutstoreCredentials.webDavUrl, email: email, appPassword: password));

  final FoodRepository repository;
  final NutstoreCredentials credentials;
  final WebDavClient Function(String email, String password) _clientBuilder;
  bool _running = false;

  Future<void> testConnection({required String email, required String appPassword}) async {
    _checkPair(email, appPassword);
    final client = _clientBuilder(email.trim(), appPassword.trim());
    await client.probe();
    await client.ensureFolders();
  }

  Future<void> enable({required String email, required String appPassword}) async {
    await testConnection(email: email, appPassword: appPassword);
    await credentials.save(email: email, appPassword: appPassword);
  }

  Future<void> disconnect() => credentials.disconnect();

  /// Returns null when sharing is off.
  /// Throws [NutstoreException] when the ledger itself could not be saved.
  /// A photo problem is returned in [SyncRun.warning] after the ledger is applied.
  Future<SyncRun?> syncIfEnabled() async {
    final secret = await credentials.readSecret();
    if (secret == null) return null;
    if (_running) return null;
    _running = true;
    try {
      final client = _clientBuilder(secret.email, secret.password);
      await client.ensureFolders();
      final local = await repository.allForSync();
      final downloaded = <String, String>{};
      final exchanged = await _exchange(client, local, downloaded);
      final applied = await repository.applyMerged(exchanged.records, exchanged.removed, downloaded);
      await repository.applyPlaces(exchanged.places);
      if (exchanged.warning == null) {
        await credentials.rememberSuccess();
      } else {
        await credentials.rememberError(exchanged.warning!);
      }
      return SyncRun(applied: applied, warning: exchanged.warning);
    } on NutstoreException catch (error) {
      await credentials.rememberError(error.message);
      rethrow;
    } catch (_) {
      const message = '同步没成功。这台手机上的记录还在。';
      await credentials.rememberError(message);
      throw NutstoreException(message);
    } finally {
      _running = false;
    }
  }

  Future<({List<SyncRecord> records, List<String> removed, List<PlaceRecord> places, String? warning})> _exchange(
    WebDavClient client,
    List<SyncRecord> local,
    Map<String, String> downloaded,
  ) async {
    var remote = await client.fetchLedger();
    for (var attempt = 0; attempt < 3; attempt++) {
      final settled = settleLedger(local: local, remote: remote.records, remoteRemoved: remote.removed);
      final places = mergePlaces(await repository.places(), remote.places);
      final localById = {for (final record in local) record.syncId: record};
      final remoteById = {for (final record in remote.records) record.syncId: record};
      final warnings = <String>[];
      for (final syncId in settled.removed) {
        try {
          await client.deletePhoto(syncId);
        } on NutstoreException catch (error) {
          warnings.add(error.message);
        }
        final path = localById[syncId]?.localImagePath;
        if (path != null) await PhotoStore.deleteIfOwned(path);
      }
      for (final winner in settled.live) {
        final localRecord = localById[winner.syncId];
        final path = winner.localImagePath ?? localRecord?.localImagePath;
        final fileReady = path != null && File(path).existsSync();
        final fileSha = fileReady ? (localRecord?.imageSha ?? winner.imageSha) : null;
        final action = planPhoto(
          winner: winner,
          remoteSha: remoteById[winner.syncId]?.imageSha,
          localFileSha: fileSha,
        );
        try {
          if (action == PhotoAction.upload && path != null) {
            await client.uploadPhoto(winner.syncId, await File(path).readAsBytes());
          } else if (action == PhotoAction.download) {
            final bytes = await client.downloadPhoto(winner.syncId);
            downloaded[winner.syncId] = await PhotoStore.writeBytes(winner.syncId, bytes);
          } else if (action == PhotoAction.deleteRemote) {
            await client.deletePhoto(winner.syncId);
            if (path != null) await PhotoStore.deleteIfOwned(path);
          }
        } on NutstoreException catch (error) {
          warnings.add(error.message);
        }
      }
      final body = jsonEncode({
        'version': 3,
        'records': [for (final record in settled.live) record.toJson()],
        'removed': settled.removed,
        'places': [for (final place in places) place.toJson()],
      });
      try {
        await client.uploadLedger(body, ifMatch: remote.etag);
        return (
          records: settled.live,
          removed: settled.removed,
          places: places,
          warning: warnings.isEmpty ? null : '账本已经对齐，但有照片没传完。下次同步会再试。',
        );
      } on ManifestConflict {
        remote = await client.fetchLedger();
      }
    }
    throw NutstoreException('另一台手机正在同步，请稍后再试。这台手机上的记录还在。');
  }

  void _checkPair(String email, String appPassword) {
    if (!email.contains('@') || appPassword.trim().length < 4) {
      throw NutstoreException('请填写坚果云注册邮箱，以及在「第三方应用管理」里生成的应用密码。');
    }
  }
}

class SyncRun {
  const SyncRun({required this.applied, this.warning});

  final SyncApplyResult applied;
  final String? warning;
}
