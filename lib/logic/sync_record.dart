import 'text_repair.dart';

/// One food row in the shared ledger.
///
/// [localImagePath] is only known on this phone and is never uploaded.
class SyncRecord {
  const SyncRecord({
    required this.syncId,
    required this.name,
    required this.productionDate,
    required this.expiryDate,
    required this.storageMethod,
    required this.location,
    required this.createdAt,
    required this.updatedAt,
    required this.revision,
    this.finishedAt,
    this.deletedAt,
    this.shelfYears,
    this.shelfMonths,
    this.shelfDays,
    this.imageSha,
    this.localImagePath,
    this.remindOn,
  });

  final String syncId;
  final String name;
  final String productionDate;
  final String expiryDate;
  final String storageMethod;
  final String location;
  final String createdAt;
  final String updatedAt;
  final int revision;
  final String? finishedAt;
  final String? deletedAt;
  final int? shelfYears;
  final int? shelfMonths;
  final int? shelfDays;
  final String? imageSha;
  final String? localImagePath;
  final String? remindOn;

  bool get isDeleted => deletedAt != null;

  SyncRecord repaired() {
    return SyncRecord(
      syncId: syncId,
      name: preferReadableText(name, name),
      productionDate: productionDate,
      expiryDate: expiryDate,
      storageMethod: storageMethod,
      location: preferReadableText(location, location),
      createdAt: createdAt,
      updatedAt: updatedAt,
      revision: revision,
      finishedAt: finishedAt,
      deletedAt: deletedAt,
      shelfYears: shelfYears,
      shelfMonths: shelfMonths,
      shelfDays: shelfDays,
      imageSha: imageSha,
      localImagePath: localImagePath,
      remindOn: remindOn,
    );
  }

  SyncRecord copyWith({String? name, String? location, String? localImagePath, String? imageSha, String? remindOn}) {
    return SyncRecord(
      syncId: syncId,
      name: name ?? this.name,
      productionDate: productionDate,
      expiryDate: expiryDate,
      storageMethod: storageMethod,
      location: location ?? this.location,
      createdAt: createdAt,
      updatedAt: updatedAt,
      revision: revision,
      finishedAt: finishedAt,
      deletedAt: deletedAt,
      shelfYears: shelfYears,
      shelfMonths: shelfMonths,
      shelfDays: shelfDays,
      imageSha: imageSha ?? this.imageSha,
      localImagePath: localImagePath ?? this.localImagePath,
      remindOn: remindOn ?? this.remindOn,
    );
  }

  Map<String, Object?> toJson() {
    return {
      'syncId': syncId,
      'name': name,
      'productionDate': productionDate,
      'expiryDate': expiryDate,
      'storageMethod': storageMethod,
      'location': location,
      'createdAt': createdAt,
      'updatedAt': updatedAt,
      'revision': revision,
      'finishedAt': finishedAt,
      'deletedAt': deletedAt,
      'shelfYears': shelfYears,
      'shelfMonths': shelfMonths,
      'shelfDays': shelfDays,
      'imageSha': imageSha,
      'remindOn': remindOn,
    };
  }

  factory SyncRecord.fromJson(Map<String, Object?> json) {
    return SyncRecord(
      syncId: json['syncId'] as String,
      name: json['name'] as String? ?? '',
      productionDate: json['productionDate'] as String? ?? '2020-01-01',
      expiryDate: json['expiryDate'] as String? ?? '2020-01-01',
      storageMethod: json['storageMethod'] as String? ?? 'cold',
      location: json['location'] as String? ?? '',
      createdAt: json['createdAt'] as String? ?? json['updatedAt'] as String? ?? '1970-01-01T00:00:00.000Z',
      updatedAt: json['updatedAt'] as String? ?? json['createdAt'] as String? ?? '1970-01-01T00:00:00.000Z',
      revision: (json['revision'] as num?)?.toInt() ?? 1,
      finishedAt: json['finishedAt'] as String?,
      deletedAt: json['deletedAt'] as String?,
      shelfYears: (json['shelfYears'] as num?)?.toInt(),
      shelfMonths: (json['shelfMonths'] as num?)?.toInt(),
      shelfDays: (json['shelfDays'] as num?)?.toInt(),
      imageSha: json['imageSha'] as String?,
      remindOn: json['remindOn'] as String?,
    );
  }
}

class PlaceRecord {
  const PlaceRecord({required this.name, required this.updatedAt, this.deletedAt});

  final String name;
  final String updatedAt;
  final String? deletedAt;

  bool get isDeleted => deletedAt != null;

  Map<String, Object?> toJson() => {'name': name, 'updatedAt': updatedAt, 'deletedAt': deletedAt};

  factory PlaceRecord.fromJson(Map<String, Object?> json) {
    final rawName = json['name'] as String? ?? '';
    return PlaceRecord(
      name: repairUtf8Mojibake(rawName) ?? rawName,
      updatedAt: json['updatedAt'] as String? ?? '1970-01-01T00:00:00.000Z',
      deletedAt: json['deletedAt'] as String?,
    );
  }
}

/// Later update wins. A deleted name stays deleted when that edit is newer.
List<PlaceRecord> mergePlaces(List<PlaceRecord> local, List<PlaceRecord> remote) {
  final merged = <String, PlaceRecord>{};
  void take(PlaceRecord incoming) {
    final name = incoming.name.trim();
    if (name.isEmpty) return;
    final record = PlaceRecord(name: name, updatedAt: incoming.updatedAt, deletedAt: incoming.deletedAt);
    final current = merged[name];
    if (current == null || record.updatedAt.compareTo(current.updatedAt) >= 0) {
      merged[name] = record;
    }
  }

  for (final place in local) {
    take(place);
  }
  for (final place in remote) {
    take(place);
  }
  return merged.values.toList();
}

/// The record with the higher revision wins. Equal revisions use the later
/// [SyncRecord.updatedAt]. Different ids are both kept.
bool outranks(SyncRecord candidate, SyncRecord current) {
  if (candidate.revision != current.revision) return candidate.revision > current.revision;
  return candidate.updatedAt.compareTo(current.updatedAt) > 0;
}

List<SyncRecord> mergeRecords(List<SyncRecord> local, List<SyncRecord> remote) {
  final merged = <String, SyncRecord>{};
  void take(SyncRecord incoming) {
    final record = incoming.repaired();
    if (record.syncId.isEmpty) return;
    final current = merged[record.syncId];
    if (current == null) {
      merged[record.syncId] = record;
      return;
    }
    final newer = outranks(record, current) ? record : current;
    final older = identical(newer, record) ? current : record;
    final keptPath = newer.localImagePath ?? older.localImagePath;
    merged[record.syncId] = newer.copyWith(
      name: preferReadableText(newer.name, older.name),
      location: preferReadableText(newer.location, older.location),
      localImagePath: keptPath,
    );
  }

  for (final record in local) {
    take(record);
  }
  for (final record in remote) {
    take(record);
  }
  return merged.values.toList();
}

enum PhotoAction { none, upload, download, deleteRemote }

/// Only move a photo when the winning hash is missing on one side.
/// A deleted food, or a food whose photo was removed, drops the remote file.
PhotoAction planPhoto({
  required SyncRecord winner,
  required String? remoteSha,
  required String? localFileSha,
}) {
  final sha = winner.imageSha;
  if (winner.isDeleted) return PhotoAction.deleteRemote;
  if (sha == null || sha.isEmpty) {
    if (remoteSha != null && remoteSha.isNotEmpty) return PhotoAction.deleteRemote;
    return PhotoAction.none;
  }
  final haveLocal = localFileSha != null && localFileSha == sha;
  final haveRemote = remoteSha == sha;
  if (haveLocal && haveRemote) return PhotoAction.none;
  if (haveLocal) return PhotoAction.upload;
  if (haveRemote) return PhotoAction.download;
  return PhotoAction.none;
}

class SettledLedger {
  const SettledLedger({required this.live, required this.removed});

  final List<SyncRecord> live;
  final List<String> removed;
}

/// Live rows stay in the ledger. A delete on either side removes the row
/// everywhere and is not brought back by a later edit. 「已吃完」 is not a delete.
SettledLedger settleLedger({
  required List<SyncRecord> local,
  required List<SyncRecord> remote,
  List<String> remoteRemoved = const [],
}) {
  final removed = <String>{for (final id in remoteRemoved) if (id.isNotEmpty) id};
  for (final record in [...local, ...remote]) {
    if (record.isDeleted && record.syncId.isNotEmpty) removed.add(record.syncId);
  }
  final merged = mergeRecords(
    [for (final record in local) if (!removed.contains(record.syncId)) record],
    [for (final record in remote) if (!removed.contains(record.syncId)) record],
  );
  final live = [for (final record in merged) if (!record.isDeleted && record.syncId.isNotEmpty && !removed.contains(record.syncId)) record];
  final ids = removed.toList()..sort();
  return SettledLedger(live: live, removed: ids);
}
