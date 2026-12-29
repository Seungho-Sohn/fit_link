// 내 기록 백업 파일 — 공유(드라이브·메일 등)로 내보내고, 파일을 골라 불러온다. 서버를 거치지 않는다.
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart' as fs;
import 'package:share_plus/share_plus.dart';

/// 백업 파일 내보내기 (테스트에서 바꿔 끼움). 공유 창을 열었으면 true.
typedef SaveBackup = Future<bool> Function(String fileName, String json);

/// 백업 파일 고르기 (테스트에서 바꿔 끼움). 취소하면 null.
typedef OpenBackup = Future<String?> Function();

SaveBackup saveBackup = _share;
OpenBackup openBackup = _open;

/// 백업 파일 최대 크기 — 이보다 크면 백업 파일이 아니다
const maxBackupBytes = 10 * 1024 * 1024;

Future<bool> _share(String fileName, String json) async {
  final bytes = Uint8List.fromList(utf8.encode(json));
  final r = await SharePlus.instance.share(ShareParams(
    files: [XFile.fromData(bytes, mimeType: 'application/json', name: fileName)],
    fileNameOverrides: [fileName],
    subject: '짐파인드 백업 $fileName',
  ));
  return r.status != ShareResultStatus.unavailable || r.raw.isNotEmpty;
}

Future<String?> _open() async {
  final f = await fs.openFile(acceptedTypeGroups: const [
    fs.XTypeGroup(
      label: '짐파인드 백업',
      extensions: ['json'],
      mimeTypes: ['application/json', 'text/plain', 'application/octet-stream'],
      uniformTypeIdentifiers: ['public.json'],
    ),
  ]);
  if (f == null) return null;
  if (await f.length() > maxBackupBytes) throw const FormatException('파일이 너무 커요');
  return utf8.decode(await f.readAsBytes());
}
