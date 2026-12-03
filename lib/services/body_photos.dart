// 눈바디 사진 (F-HOME-14) — 이 기기에만 저장한다. 서버로 보내지 않는다.
import 'package:flutter/foundation.dart';

import 'body_photos_stub.dart' if (dart.library.io) 'body_photos_io.dart' as impl;

/// 사진 파일 저장소. 메타데이터(날짜 → id)는 AppState.bodyPhotos가 갖는다.
abstract class BodyPhotoStore {
  Future<void> save(String id, Uint8List bytes);
  Future<Uint8List?> load(String id);
  Future<void> delete(String id);
}

/// 메모리 저장 — 웹(앱을 닫으면 사라짐)과 테스트용
class MemoryBodyPhotoStore implements BodyPhotoStore {
  final Map<String, Uint8List> files = {};
  @override
  Future<void> save(String id, Uint8List bytes) async => files[id] = bytes;
  @override
  Future<Uint8List?> load(String id) async => files[id];
  @override
  Future<void> delete(String id) async => files.remove(id);
}

/// 지금 쓰는 저장소 (테스트에서 바꿔 끼움). 앱 문서 폴더의 파일, 웹은 메모리.
BodyPhotoStore bodyPhotoStore = kIsWeb ? MemoryBodyPhotoStore() : impl.fileStore();

/// 웹에서는 앱을 닫으면 사진이 사라진다
bool get bodyPhotosPersist => !kIsWeb;

/// 화면에서 여러 번 읽지 않도록 한 번 읽은 사진을 기억한다
final Map<String, Future<Uint8List?>> _cache = {};
Future<Uint8List?> loadBodyPhoto(String id) => _cache[id] ??= bodyPhotoStore.load(id).catchError((Object _) => null);

Future<void> saveBodyPhoto(String id, Uint8List bytes) async {
  await bodyPhotoStore.save(id, bytes);
  _cache[id] = Future.value(bytes);
}

Future<void> deleteBodyPhoto(String id) async {
  _cache.remove(id);
  try {
    await bodyPhotoStore.delete(id);
  } catch (_) {
    // 이미 없는 파일
  }
}

@visibleForTesting
void clearBodyPhotoCache() => _cache.clear();
