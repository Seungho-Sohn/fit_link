// 서버 기준 데이터(GET /catalog)와 앱 설정·공지(GET /app-config)를 앱에 반영하는 규칙 (N4).
import 'dart:convert';

import 'package:fit_link/data/app_config.dart';
import 'package:fit_link/data/catalog.dart';
import 'package:fit_link/data/mock_data.dart';
import 'package:fit_link/state/app_state.dart';
import 'package:fit_link/state/persistence.dart';
import 'package:flutter_test/flutter_test.dart';

/// 앱에 넣은 데이터를 서버 응답 형식(server/src/catalog.ts loadCatalog — 헬스장은 ID 순)으로
Map<String, dynamic> serverJson({int version = 1, Gym Function(Gym g)? edit, List<Map<String, Object?>> extraGyms = const [], List<Map<String, Object?>> extraGear = const []}) {
  const b = Catalog.bundledCatalog;
  final list = [for (final g in b.gyms) edit?.call(g) ?? g]..sort((a, c) => a.id.compareTo(c.id));
  return jsonDecode(jsonEncode({
    'version': version,
    'gyms': [
      for (final g in list)
        {'id': g.id, 'name': g.name, 'lat': g.pos.latitude, 'lng': g.pos.longitude, 'area': g.area, 'rating': g.rating, 'hours': g.hours, 'perk': g.perk, 'chain': g.chain},
      ...extraGyms,
    ],
    'gear': [
      for (final m in b.gear)
        {'id': m.id, 'brand': m.brand, 'line': m.line, 'nameKo': m.nameKo, 'nameEn': m.nameEn, 'category': m.category.label, 'drive': m.drive.label, 'target': m.targetMuscle},
      ...extraGear,
    ],
    'exercises': [for (final e in b.exercises) {'id': e.id, 'name': e.name, 'part': e.part, 'needs': [for (final n in e.needs) n.label]}],
    'gymGear': {for (final g in b.gyms) g.id: b.gymGear[g.name]},
    'changed': true,
  })) as Map<String, dynamic>;
}

Gym renamed(Gym g, String name) =>
    Gym(name, g.area, g.pos, rating: g.rating, hours: g.hours, perk: g.perk, chain: g.chain, id: g.id);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() => Catalog.current = Catalog.bundledCatalog);
  const b = Catalog.bundledCatalog;

  group('Catalog.fromServer', () {
    test('앱에 넣은 데이터와 같은 내용 → 같은 결과 (헬스장 순서는 앱 순서 유지)', () {
      final c = Catalog.fromServer(serverJson(), order: b.gyms);
      expect(c.version, 1);
      expect([for (final g in c.gyms) g.name], [for (final g in b.gyms) g.name]);
      expect(c.gymGear, b.gymGear);
      expect([for (final m in c.gear) m.id], [for (final m in b.gear) m.id]);
      expect([for (final e in c.exercises) '${e.id}:${e.needs}'], [for (final e in b.exercises) '${e.id}:${e.needs}']);
    });

    test('새 헬스장은 뒤에 · 앱이 모르는 기구 종류는 건너뜀 · 형식이 틀리면 FormatException', () {
      final j = serverJson(
        extraGyms: [
          {'id': 'aaa-new', 'name': '새 헬스장', 'lat': 37.5, 'lng': 127.0, 'area': null, 'rating': null, 'hours': '24시간', 'perk': '', 'chain': ''},
        ],
        extraGear: [
          {'id': 'x-smith', 'brand': 'X', 'line': 'L', 'nameKo': '스미스', 'nameEn': 'Smith', 'category': '스미스 머신', 'drive': '플레이트 로디드', 'target': '전신'},
        ],
      );
      (j['gymGear'] as Map)['aaa-new'] = ['x-smith', 'hs-pl-chest'];
      final c = Catalog.fromServer(j, order: b.gyms);
      expect(c.gyms.last.name, '새 헬스장');
      expect(c.gyms.last.area, 0);
      expect(c.gymGear['새 헬스장'], ['hs-pl-chest']); // 모르는 기구는 빠짐
      expect(c.gear.any((m) => m.id == 'x-smith'), isFalse);

      expect(() => Catalog.fromServer({...serverJson(), 'version': 0}), throwsFormatException);
      expect(() => Catalog.fromServer({...serverJson(), 'gyms': []}), throwsFormatException);
      expect(() => Catalog.fromServer({...serverJson(), 'gyms': [{'id': 'x'}]}), throwsFormatException);
    });
  });

  group('AppState.applyCatalog', () {
    final first = b.gyms.first;

    test('새 판을 쓰고 저장 · 이름이 바뀌면 제보·운영자 등록 키도 옮김 · 같거나 옛 판은 무시', () {
      final store = MemoryStore();
      final s = AppState.fresh()..attachStore(store);
      s.registerGymGear(first.name, ['hs-pl-chest']); // 등록하면 그 헬스장 제보는 지워지므로 먼저
      s.reportGear(first.name, 'hs-pl-chest', present: false);

      expect(s.applyCatalog(serverJson(version: 2, edit: (g) => g.id == first.id ? renamed(g, '새 이름') : g)), isTrue);
      expect(gyms.first.name, '새 이름');
      expect(s.gearReport('새 이름', 'hs-pl-chest'), isFalse);
      expect(s.operatorGear.keys, ['새 이름']);
      expect(s.gymGearNow['새 이름'], isEmpty); // 내가 "없어요"라고 함

      expect(s.applyCatalog(serverJson(version: 2)), isFalse);
      expect(s.applyCatalog({'version': 3}), isFalse); // 형식 틀림
      expect(gyms.first.name, '새 이름');

      // 다음 실행: 저장된 판으로 시작
      Catalog.current = b;
      final again = AppState.fresh()..attachStore(MemoryStore(store.data));
      expect(Catalog.current.version, 2);
      expect(gyms.first.name, '새 이름');
      expect(again.gearReport('새 이름', 'hs-pl-chest'), isFalse);
    });

    test('서버 판에서 빠진 기구는 운영자 등록에 남아 있어도 보이지 않음', () {
      final s = AppState.fresh()..attachStore(MemoryStore());
      s.registerGymGear(first.name, ['hs-pl-chest', 'cybex-pulldown']);
      final j = serverJson(version: 2);
      (j['gear'] as List).removeWhere((m) => (m as Map)['id'] == 'cybex-pulldown');
      for (final v in (j['gymGear'] as Map).values) {
        (v as List).remove('cybex-pulldown');
      }
      expect(s.applyCatalog(j), isTrue);
      expect(s.listedGear(first.name), ['hs-pl-chest']);
      expect(() => s.gymGearNow, returnsNormally);
    });

    test('백업에는 기준 데이터가 들어가지 않고, 불러와도 이 기기의 판을 그대로 둠', () {
      final s = AppState.fresh()..attachStore(MemoryStore());
      s.applyCatalog(serverJson(version: 5));
      final backup = s.backupJson();
      expect((backup['data'] as Map).containsKey('catalog'), isFalse);
      expect(s.importBackup(jsonDecode(jsonEncode(backup['data'])) as Map<String, dynamic>), isTrue);
      expect(Catalog.current.version, 5);
    });
  });

  group('앱 설정 · 공지', () {
    test('버전 비교', () {
      expect(needsUpdate('2.14.0', '2.15.0'), isTrue);
      expect(needsUpdate('2.15.0', '2.15.0'), isFalse);
      expect(needsUpdate('2.16.1', '2.15.9'), isFalse);
      expect(needsUpdate('2.9.0', '2.10.0'), isTrue); // 글자가 아니라 숫자로
      expect(needsUpdate('', '2.15.0'), isFalse); // 개발 빌드
      expect(needsUpdate('2.14.0', null), isFalse);
      expect(needsUpdate('2.14.0', 'abc'), isFalse);
    });

    test('서버 응답 → 공지 · 최소 버전, 닫은 공지는 저장되어 다시 안 보임', () {
      final c = ServerConfig.fromJson({
        'config': {'minAppVersion': '2.15.0', 'features': {'x': true}},
        'notices': [
          {'id': 1, 'title': '점검 안내', 'body': '오늘 밤 점검해요', 'startsAt': '2026-12-11T00:00:00Z', 'endsAt': null},
          {'id': 'bad'},
        ],
      });
      expect(c.minAppVersion, '2.15.0');
      expect([for (final n in c.notices) n.title], ['점검 안내']);

      final store = MemoryStore();
      final s = AppState.fresh()..attachStore(store);
      s.applyServerConfig(c);
      expect(s.updateNeeded, isFalse); // 개발 빌드는 버전을 모름
      s.currentVersion = '2.14.0';
      expect(s.updateNeeded, isTrue);
      expect(s.visibleNotices.length, 1);
      s.dismissNotice(1);
      expect(s.visibleNotices, isEmpty);
      final again = AppState.fresh()..attachStore(MemoryStore(store.data));
      again.applyServerConfig(c);
      expect(again.visibleNotices, isEmpty);
    });
  });
}
