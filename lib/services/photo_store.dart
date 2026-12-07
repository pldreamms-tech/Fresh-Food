import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Copies a camera or gallery picture into app storage and shrinks it
/// so recognition stays quick and the photo survives restarts.
class PhotoStore {
  static Future<Directory> _dir() async {
    final root = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(root.path, 'photos'));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  static Future<String> persist(String sourcePath) async {
    final dir = await _dir();
    final dest = p.join(dir.path, '${DateTime.now().microsecondsSinceEpoch}.jpg');
    try {
      await compute(_resizePhoto, {'src': sourcePath, 'dest': dest});
    } catch (_) {
      await File(sourcePath).copy(dest);
    }
    if (sourcePath != dest && sourcePath.contains('/cache/')) {
      try {
        await File(sourcePath).delete();
      } catch (_) {}
    }
    return dest;
  }

  static Future<String?> sha256Of(String? path) async {
    if (path == null) return null;
    final file = File(path);
    if (!await file.exists()) return null;
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString();
  }

  static Future<String> writeBytes(String syncId, List<int> bytes) async {
    final dir = await _dir();
    final dest = File(p.join(dir.path, 'sync-$syncId.jpg'));
    await dest.writeAsBytes(bytes, flush: true);
    return dest.path;
  }

  static Future<void> deleteIfOwned(String? path) async {
    if (path == null || !(path.contains('/photos/') || path.contains('\\photos\\'))) {
      return;
    }
    final file = File(path);
    if (await file.exists()) {
      try {
        await file.delete();
      } catch (_) {}
    }
  }

  /// Drops pictures that were taken but never saved onto a food record.
  static Future<void> sweepUnreferenced(Iterable<String?> referenced) async {
    final dir = await _dir();
    final keep = referenced.whereType<String>().toSet();
    await for (final entity in dir.list()) {
      if (entity is! File || keep.contains(entity.path)) continue;
      try {
        await entity.delete();
      } catch (_) {}
    }
  }
}

Future<void> _resizePhoto(Map<String, String> args) async {
  final source = args['src']!;
  final dest = args['dest']!;
  final bytes = await File(source).readAsBytes();
  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    await File(dest).writeAsBytes(bytes, flush: true);
    return;
  }
  final baked = img.bakeOrientation(decoded);
  final resized = baked.width > 1600 ? img.copyResize(baked, width: 1600) : baked;
  await File(dest).writeAsBytes(img.encodeJpg(resized, quality: 85), flush: true);
}
