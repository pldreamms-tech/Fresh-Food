class NutstoreException implements Exception {
  NutstoreException(this.message);

  final String message;

  @override
  String toString() => message;
}

class ManifestConflict extends NutstoreException {
  ManifestConflict() : super('另一台手机刚同步过，正在重新合并。');
}
