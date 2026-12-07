/// A food record kept only on this phone.
class FoodItem {
  const FoodItem({
    required this.name,
    required this.productionDate,
    required this.expiryDate,
    required this.method,
    required this.location,
    required this.createdAt,
    this.id,
    this.imagePath,
    this.finishedAt,
    this.shelfYears,
    this.shelfMonths,
    this.shelfDays,
    this.syncId = '',
    this.revision = 1,
    this.updatedAt,
    this.deletedAt,
    this.imageSha,
    this.remindOn,
  });

  final int? id;
  final String name;
  final DateTime productionDate;
  final DateTime expiryDate;
  final StorageMethod method;
  final String location;
  final String? imagePath;
  final DateTime createdAt;
  final DateTime? finishedAt;

  /// Null when this record was saved by picking the expiry date only.
  final int? shelfYears;
  final int? shelfMonths;
  final int? shelfDays;

  bool get hasShelfLife => shelfYears != null || shelfMonths != null || shelfDays != null;

  /// Shared across phones. Empty until the row is saved.
  final String syncId;
  final int revision;
  final DateTime? updatedAt;
  final DateTime? deletedAt;
  final String? imageSha;

  /// The day the first reminder should ring. Null keeps the default, 30 days before expiry.
  final DateTime? remindOn;

  bool get isActive => deletedAt == null && finishedAt == null;

  FoodItem copyWith({
    int? id,
    String? name,
    DateTime? productionDate,
    DateTime? expiryDate,
    StorageMethod? method,
    String? location,
    String? imagePath,
    bool clearImage = false,
    DateTime? createdAt,
    DateTime? finishedAt,
    bool clearFinished = false,
    int? shelfYears,
    int? shelfMonths,
    int? shelfDays,
    bool clearShelf = false,
    String? syncId,
    int? revision,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool clearDeleted = false,
    String? imageSha,
    bool clearImageSha = false,
    DateTime? remindOn,
    bool clearRemind = false,
  }) {
    return FoodItem(
      id: id ?? this.id,
      name: name ?? this.name,
      productionDate: productionDate ?? this.productionDate,
      expiryDate: expiryDate ?? this.expiryDate,
      method: method ?? this.method,
      location: location ?? this.location,
      imagePath: clearImage ? null : (imagePath ?? this.imagePath),
      createdAt: createdAt ?? this.createdAt,
      finishedAt: clearFinished ? null : (finishedAt ?? this.finishedAt),
      shelfYears: clearShelf ? null : (shelfYears ?? this.shelfYears),
      shelfMonths: clearShelf ? null : (shelfMonths ?? this.shelfMonths),
      shelfDays: clearShelf ? null : (shelfDays ?? this.shelfDays),
      syncId: syncId ?? this.syncId,
      revision: revision ?? this.revision,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: clearDeleted ? null : (deletedAt ?? this.deletedAt),
      imageSha: (clearImage || clearImageSha) ? null : (imageSha ?? this.imageSha),
      remindOn: clearRemind ? null : (remindOn ?? this.remindOn),
    );
  }
}

enum StorageMethod { ambient, cold, frozen }

extension StorageMethodText on StorageMethod {
  String get label => switch (this) {
    StorageMethod.ambient => '常温',
    StorageMethod.cold => '冷藏',
    StorageMethod.frozen => '冷冻',
  };

  String get storageKey => switch (this) {
    StorageMethod.ambient => 'ambient',
    StorageMethod.cold => 'cold',
    StorageMethod.frozen => 'frozen',
  };

  static StorageMethod fromKey(String key) => switch (key) {
    'ambient' => StorageMethod.ambient,
    'frozen' => StorageMethod.frozen,
    _ => StorageMethod.cold,
  };
}

/// Names already written on food records, trimmed and without blanks.
List<String> usedPlaceNames(Iterable<String> known) {
  final names = known.map((place) => place.trim()).where((place) => place.isNotEmpty).toSet().toList()..sort();
  return names;
}

/// What the add/edit form hands back to be saved.
class FoodDraft {
  const FoodDraft({
    required this.name,
    required this.productionDate,
    required this.expiryDate,
    required this.method,
    required this.location,
    this.imagePath,
    this.remindOn,
    this.shelfYears,
    this.shelfMonths,
    this.shelfDays,
  });

  final String name;
  final DateTime productionDate;
  final DateTime expiryDate;
  final StorageMethod method;
  final String location;
  final String? imagePath;
  final DateTime? remindOn;
  final int? shelfYears;
  final int? shelfMonths;
  final int? shelfDays;
}
