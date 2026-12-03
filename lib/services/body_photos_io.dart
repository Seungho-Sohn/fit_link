import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'body_photos.dart';

BodyPhotoStore fileStore() => _FileStore();

/// 앱 문서 폴더/body_photos/{id}.jpg — 앱을 지우면 함께 지워진다
class _FileStore implements BodyPhotoStore {
  Future<File> _file(String id) async {
    final dir = Directory('${(await getApplicationDocumentsDirectory()).path}/body_photos');
    await dir.create(recursive: true);
    return File('${dir.path}/$id.jpg');
  }

  @override
  Future<void> save(String id, Uint8List bytes) async => (await _file(id)).writeAsBytes(bytes, flush: true);

  @override
  Future<Uint8List?> load(String id) async {
    final f = await _file(id);
    return await f.exists() ? f.readAsBytes() : null;
  }

  @override
  Future<void> delete(String id) async {
    final f = await _file(id);
    if (await f.exists()) await f.delete();
  }
}
