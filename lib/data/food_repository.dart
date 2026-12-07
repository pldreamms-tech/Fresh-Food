import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../logic/expiry.dart';
import '../logic/sync_id.dart';
import '../logic/sync_record.dart';
import '../logic/text_repair.dart';
import '../models/food_item.dart';

class SyncApplyResult {
  const SyncApplyResult({required this.remindNowIds, required this.cancelIds});

  final Set<int> remindNowIds;
  final Set<int> cancelIds;

  static const empty = SyncApplyResult(remindNowIds: {}, cancelIds: {});
}

class FoodRepository {
  Database? _db;

  Future<Database> _database() async {
    final existing = _db;
    if (existing != null) return existing;
    final path = p.join(await getDatabasesPath(), 'baoxianji.db');
    final opened = await openDatabase(
      path,
      version: 4,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE foods (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            production_date TEXT NOT NULL,
            expiry_date TEXT NOT NULL,
            storage_method TEXT NOT NULL,
            location TEXT NOT NULL,
            image_path TEXT,
            created_at TEXT NOT NULL,
            finished_at TEXT,
            shelf_years INTEGER,
            shelf_months INTEGER,
            shelf_days INTEGER,
            sync_id TEXT,
            updated_at TEXT,
            revision INTEGER NOT NULL DEFAULT 1,
            deleted_at TEXT,
            image_sha TEXT,
            remind_on TEXT
          )
        ''');
        await db.execute('''
          CREATE TABLE places (
            name TEXT PRIMARY KEY,
            updated_at TEXT NOT NULL,
            deleted_at TEXT
          )
        ''');
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          await db.execute('ALTER TABLE foods ADD COLUMN shelf_years INTEGER');
          await db.execute('ALTER TABLE foods ADD COLUMN shelf_months INTEGER');
          await db.execute('ALTER TABLE foods ADD COLUMN shelf_days INTEGER');
        }
        if (oldVersion < 3) {
          await db.execute('ALTER TABLE foods ADD COLUMN sync_id TEXT');
          await db.execute('ALTER TABLE foods ADD COLUMN updated_at TEXT');
          await db.execute('ALTER TABLE foods ADD COLUMN revision INTEGER NOT NULL DEFAULT 1');
          await db.execute('ALTER TABLE foods ADD COLUMN deleted_at TEXT');
          await db.execute('ALTER TABLE foods ADD COLUMN image_sha TEXT');
        }
        if (oldVersion < 4) {
          await db.execute('ALTER TABLE foods ADD COLUMN remind_on TEXT');
          await db.execute('''
            CREATE TABLE IF NOT EXISTS places (
              name TEXT PRIMARY KEY,
              updated_at TEXT NOT NULL,
              deleted_at TEXT
            )
          ''');
          final rows = await db.rawQuery(
            "SELECT DISTINCT location FROM foods WHERE deleted_at IS NULL AND trim(location) != ''",
          );
          final now = DateTime.now().toUtc().toIso8601String();
          for (final row in rows) {
            final name = (row['location'] as String).trim();
            if (name.isEmpty) continue;
            await db.insert('places', {'name': name, 'updated_at': now}, conflictAlgorithm: ConflictAlgorithm.ignore);
          }
        }
      },
    );
    await _ensureSyncIdentity(opened);
    await _repairStoredText(opened);
    _db = opened;
    return opened;
  }

  Future<void> _ensureSyncIdentity(Database db) async {
    final rows = await db.query('foods');
    for (final row in rows) {
      final syncId = row['sync_id'] as String?;
      if (syncId != null && syncId.isNotEmpty && row['updated_at'] != null) continue;
      await db.update(
        'foods',
        {
          'sync_id': (syncId == null || syncId.isEmpty) ? newSyncId() : syncId,
          'updated_at': row['updated_at'] ?? row['created_at'],
          'revision': row['revision'] ?? 1,
        },
        where: 'id = ?',
        whereArgs: [row['id']],
      );
    }
  }

  Future<void> _repairStoredText(Database db) async {
    final rows = await db.query('foods');
    for (final row in rows) {
      final name = row['name'] as String? ?? '';
      final location = row['location'] as String? ?? '';
      final fixedName = repairUtf8Mojibake(name);
      final fixedLocation = repairUtf8Mojibake(location);
      if (fixedName == null && fixedLocation == null) continue;
      final revision = (row['revision'] as int?) ?? 1;
      await db.update(
        'foods',
        {
          'name': ?fixedName,
          'location': ?fixedLocation,
          'revision': revision + 1,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [row['id']],
      );
    }
  }

  Future<List<FoodItem>> all() async {
    final db = await _database();
    final rows = await db.query('foods', where: 'deleted_at IS NULL', orderBy: 'id ASC');
    return rows.map(_fromRow).toList();
  }

  Future<List<SyncRecord>> allForSync() async {
    final db = await _database();
    final rows = await db.query('foods', orderBy: 'id ASC');
    return rows.map(_toSync).toList();
  }

  Future<FoodItem> insert(FoodItem item) async {
    final db = await _database();
    final ready = _withIdentity(item);
    final id = await db.insert('foods', _toRow(ready));
    return ready.copyWith(id: id);
  }

  Future<void> update(FoodItem item) async {
    final id = item.id;
    if (id == null) {
      throw StateError('不能更新还没有记下的食物');
    }
    final db = await _database();
    await db.update('foods', _toRow(_withIdentity(item)), where: 'id = ?', whereArgs: [id]);
  }

  Future<SyncApplyResult> applyMerged(List<SyncRecord> merged, Iterable<String> removed, Map<String, String> downloadedPaths) async {
    final db = await _database();
    final existing = await db.query('foods');
    final bySync = <String, Map<String, Object?>>{};
    for (final row in existing) {
      final syncId = row['sync_id'] as String?;
      if (syncId != null && syncId.isNotEmpty) bySync[syncId] = row;
    }
    final remindNow = <int>{};
    final cancel = <int>{};
    for (final syncId in removed) {
      final row = bySync[syncId];
      if (row == null) continue;
      final id = row['id'] as int;
      final path = row['image_path'] as String?;
      if (row['deleted_at'] == null || path != null) {
        await db.update(
          'foods',
          {
            'deleted_at': row['deleted_at'] ?? DateTime.now().toUtc().toIso8601String(),
            'image_path': null,
            'image_sha': null,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          },
          where: 'id = ?',
          whereArgs: [id],
        );
        if (path != null) await _deleteOwned(path);
      }
      cancel.add(id);
      bySync[syncId] = {...row, 'deleted_at': row['deleted_at'] ?? DateTime.now().toUtc().toIso8601String(), 'image_path': null};
    }
    for (final record in merged) {
      if (record.syncId.isEmpty) continue;
      final row = bySync[record.syncId];
      final previousExpiry = row?['expiry_date'] as String?;
      final previousPath = row?['image_path'] as String?;
      final previousSha = row?['image_sha'] as String?;
      final keepPhoto = record.imageSha != null && record.imageSha!.isNotEmpty && record.imageSha == previousSha;
      if ((record.imageSha == null || record.imageSha!.isEmpty) && previousPath != null) {
        await _deleteOwned(previousPath);
      }
      final resolvedPath = downloadedPaths[record.syncId] ?? (keepPhoto ? previousPath : null);
      final values = _rowFromSync(record, resolvedPath);
      if (row == null) {
        final id = await db.insert('foods', values);
        if (record.deletedAt != null || record.finishedAt != null) {
          cancel.add(id);
        } else {
          remindNow.add(id);
        }
      } else {
        final id = row['id'] as int;
        await db.update('foods', values, where: 'id = ?', whereArgs: [id]);
        final removed = record.deletedAt != null || record.finishedAt != null;
        if (removed) {
          cancel.add(id);
          if (previousPath != null && previousPath != resolvedPath) {
            await _deleteOwned(previousPath);
          }
        } else if (previousExpiry != record.expiryDate || row['finished_at'] != null || _remindInstant(previousExpiry, row['remind_on'] as String?) != _remindInstant(record.expiryDate, record.remindOn)) {
          remindNow.add(id);
        }
      }
      if (record.deletedAt == null) await noteFoodPlace(record.location);
    }
    return SyncApplyResult(remindNowIds: remindNow, cancelIds: cancel);
  }

  FoodItem _withIdentity(FoodItem item) {
    final now = DateTime.now().toUtc();
    return item.copyWith(
      syncId: item.syncId.isEmpty ? newSyncId() : item.syncId,
      updatedAt: item.updatedAt ?? now,
      revision: item.revision < 1 ? 1 : item.revision,
    );
  }

  Map<String, Object?> _toRow(FoodItem item) {
    final updated = item.updatedAt ?? item.createdAt;
    return {
      'name': item.name,
      'production_date': formatYmd(item.productionDate),
      'expiry_date': formatYmd(item.expiryDate),
      'storage_method': item.method.storageKey,
      'location': item.location,
      'image_path': item.imagePath,
      'created_at': item.createdAt.toUtc().toIso8601String(),
      'finished_at': item.finishedAt?.toUtc().toIso8601String(),
      'shelf_years': item.shelfYears,
      'shelf_months': item.shelfMonths,
      'shelf_days': item.shelfDays,
      'sync_id': item.syncId,
      'updated_at': updated.toUtc().toIso8601String(),
      'revision': item.revision < 1 ? 1 : item.revision,
      'deleted_at': item.deletedAt?.toUtc().toIso8601String(),
      'image_sha': item.imageSha,
      'remind_on': item.remindOn == null ? null : formatYmd(item.remindOn!),
    };
  }

  Map<String, Object?> _rowFromSync(SyncRecord record, String? imagePath) {
    return {
      'name': record.name,
      'production_date': record.productionDate,
      'expiry_date': record.expiryDate,
      'storage_method': record.storageMethod,
      'location': record.location,
      'image_path': record.deletedAt == null ? imagePath : null,
      'created_at': record.createdAt,
      'finished_at': record.finishedAt,
      'shelf_years': record.shelfYears,
      'shelf_months': record.shelfMonths,
      'shelf_days': record.shelfDays,
      'sync_id': record.syncId,
      'updated_at': record.updatedAt,
      'revision': record.revision,
      'deleted_at': record.deletedAt,
      'image_sha': record.deletedAt == null ? record.imageSha : null,
      'remind_on': record.remindOn,
    };
  }

  FoodItem _fromRow(Map<String, Object?> row) {
    return FoodItem(
      id: row['id'] as int,
      name: row['name'] as String,
      productionDate: _parseDate(row['production_date'] as String),
      expiryDate: _parseDate(row['expiry_date'] as String),
      method: StorageMethodText.fromKey(row['storage_method'] as String),
      location: row['location'] as String,
      imagePath: row['image_path'] as String?,
      shelfYears: row['shelf_years'] as int?,
      shelfMonths: row['shelf_months'] as int?,
      shelfDays: row['shelf_days'] as int?,
      createdAt: DateTime.parse(row['created_at'] as String).toLocal(),
      finishedAt: row['finished_at'] == null ? null : DateTime.parse(row['finished_at'] as String).toLocal(),
      syncId: row['sync_id'] as String? ?? '',
      revision: (row['revision'] as int?) ?? 1,
      updatedAt: row['updated_at'] == null ? null : DateTime.parse(row['updated_at'] as String).toLocal(),
      deletedAt: row['deleted_at'] == null ? null : DateTime.parse(row['deleted_at'] as String).toLocal(),
      imageSha: row['image_sha'] as String?,
      remindOn: row['remind_on'] == null ? null : _parseDate(row['remind_on'] as String),
    );
  }

  SyncRecord _toSync(Map<String, Object?> row) {
    final item = _fromRow(row);
    final path = item.imagePath;
    final fileExists = path != null && File(path).existsSync();
    return SyncRecord(
      syncId: item.syncId,
      name: item.name,
      productionDate: formatYmd(item.productionDate),
      expiryDate: formatYmd(item.expiryDate),
      storageMethod: item.method.storageKey,
      location: item.location,
      createdAt: item.createdAt.toUtc().toIso8601String(),
      updatedAt: (item.updatedAt ?? item.createdAt).toUtc().toIso8601String(),
      revision: item.revision,
      finishedAt: item.finishedAt?.toUtc().toIso8601String(),
      deletedAt: item.deletedAt?.toUtc().toIso8601String(),
      shelfYears: item.shelfYears,
      shelfMonths: item.shelfMonths,
      shelfDays: item.shelfDays,
      imageSha: item.imageSha,
      localImagePath: fileExists ? path : null,
      remindOn: item.remindOn == null ? null : formatYmd(item.remindOn!),
    );
  }

  DateTime _remindInstant(String? expiry, String? remindOn) {
    final expiryDay = expiry == null ? DateTime(1970) : _parseDate(expiry);
    if (remindOn == null || remindOn.isEmpty) return defaultRemindDay(expiryDay);
    return _parseDate(remindOn);
  }

  Future<List<PlaceRecord>> places() async {
    final db = await _database();
    final rows = await db.query('places', orderBy: 'name COLLATE NOCASE ASC');
    return rows
        .map(
          (row) => PlaceRecord(
            name: row['name'] as String,
            updatedAt: row['updated_at'] as String,
            deletedAt: row['deleted_at'] as String?,
          ),
        )
        .toList();
  }

  Future<List<String>> activePlaceNames() async {
    final all = await places();
    return [for (final place in all) if (!place.isDeleted) place.name];
  }

  Future<void> addPlace(String rawName) async {
    final name = rawName.trim();
    if (name.isEmpty) return;
    final db = await _database();
    final now = DateTime.now().toUtc().toIso8601String();
    await db.insert('places', {
      'name': name,
      'updated_at': now,
      'deleted_at': null,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> renamePlace(String from, String to) async {
    final next = to.trim();
    final previous = from.trim();
    if (next.isEmpty || previous.isEmpty || next == previous) return;
    final db = await _database();
    final now = DateTime.now().toUtc().toIso8601String();
    await db.insert('places', {
      'name': previous,
      'updated_at': now,
      'deleted_at': now,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    await db.insert('places', {
      'name': next,
      'updated_at': now,
      'deleted_at': null,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    final rows = await db.query('foods', where: 'location = ? AND deleted_at IS NULL', whereArgs: [previous]);
    for (final row in rows) {
      final revision = ((row['revision'] as int?) ?? 1) + 1;
      await db.update(
        'foods',
        {'location': next, 'revision': revision, 'updated_at': now},
        where: 'id = ?',
        whereArgs: [row['id']],
      );
    }
  }

  Future<void> deletePlace(String rawName) async {
    final name = rawName.trim();
    if (name.isEmpty) return;
    final db = await _database();
    final now = DateTime.now().toUtc().toIso8601String();
    await db.insert('places', {
      'name': name,
      'updated_at': now,
      'deleted_at': now,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> applyPlaces(List<PlaceRecord> records) async {
    final db = await _database();
    for (final place in records) {
      final name = place.name.trim();
      if (name.isEmpty) continue;
      await db.insert('places', {
        'name': name,
        'updated_at': place.updatedAt,
        'deleted_at': place.deletedAt,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    }
  }

  /// Adds a location seen on a synced food only when the user has not deleted that name.
  Future<void> noteFoodPlace(String rawName) async {
    final name = rawName.trim();
    if (name.isEmpty) return;
    final db = await _database();
    final existing = await db.query('places', where: 'name = ?', whereArgs: [name], limit: 1);
    if (existing.isNotEmpty) return;
    await db.insert('places', {
      'name': name,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  DateTime _parseDate(String value) {
    final parts = value.split('-');
    return DateTime(int.parse(parts[0]), int.parse(parts[1]), int.parse(parts[2]));
  }

  Future<void> _deleteOwned(String path) async {
    if (!(path.contains('/photos/') || path.contains('\\photos\\'))) return;
    final file = File(path);
    if (await file.exists()) {
      try {
        await file.delete();
      } catch (_) {}
    }
  }
}
