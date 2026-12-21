// N7-2 헬스장 운영자 — 신청 → 운영팀 승인 → 보유 기구를 서버에 등록 (모든 회원에게 바로), 운영자 목록이 회원 제보보다 우선.
import 'package:fit_link/data/catalog.dart';
import 'package:fit_link/data/equipment.dart';
import 'package:fit_link/screens/b2b_screen.dart';
import 'package:fit_link/services/operator_service.dart';
import 'package:fit_link/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'catalog_test.dart' show serverJson;

/// 서버(server/src/operator-api.ts)처럼 동작하는 메모리 운영자 서비스
class FakeOperator implements OperatorService {
  final apps = <String, OperatorApplication>{};
  final saved = <String, List<String>>{};
  final applied = <Map<String, String>>[];

  void decide(String gymId, OperatorStatus status, {String? reason}) =>
      apps[gymId] = OperatorApplication(gymId: gymId, status: status, reason: reason, gear: saved[gymId]);

  @override
  bool get ready => true;

  @override
  Future<List<OperatorApplication>> mine() async => [...apps.values];

  @override
  Future<OperatorApplication> apply({required String gymId, required String businessNo, required String contact, String note = ''}) async {
    final a = apps[gymId];
    if (a != null && a.status == OperatorStatus.pending) throw const OperatorException('already-applied', '이미 신청해서 확인 중이에요');
    applied.add({'gym': gymId, 'businessNo': businessNo, 'contact': contact, 'note': note});
    return apps[gymId] = OperatorApplication(gymId: gymId, status: OperatorStatus.pending);
  }

  @override
  Future<List<String>> saveGear(String gymId, List<String> gear) async {
    if (apps[gymId]?.status != OperatorStatus.approved) throw const OperatorException('not-operator', '승인된 운영자만 바꿀 수 있어요');
    return saved[gymId] = [...{...gear}];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() => Catalog.current = Catalog.bundledCatalog);
  const b = Catalog.bundledCatalog;
  final gym = b.gyms.first;

  test('서버 기준 데이터의 operatorGyms → 헬스장 이름, 운영자 목록은 다른 회원 "없어요"로 빼지 않음', () {
    final s = AppState.fresh();
    final j = serverJson(version: 2)..['operatorGyms'] = [gym.id, 'unknown'];
    expect(s.applyCatalog(j), isTrue);
    expect(Catalog.current.operatorGyms, {gym.name});
    final gearId = s.listedGear(gym.name).first;
    expect(s.gearSource(gym.name, gearId), GearSource.operator);
    s.sharedReports = [
      for (final u in ['u1', 'u2', 'u3']) (uid: u, gym: gym.name, gear: gearId, present: false, at: null),
    ];
    expect(s.gearMissing(gym.name, gearId), isFalse); // 운영자 목록이 이김 (D-035)
    s.gearReports['${gym.name}|$gearId'] = false;
    expect(s.gearMissing(gym.name, gearId), isTrue); // 내 "없어요"는 나에게만 빠짐

    // 예전 서버(operatorGyms 없음) → 빈 목록, 다른 헬스장은 그대로 정족수 규칙
    expect(Catalog.fromServer(serverJson(), order: b.gyms).operatorGyms, isEmpty);
  });

  test('신청 → 확인 중 → 승인 → 보유 기구 서버 등록 (이 기기 등록·내 제보 정리), 승인 전에는 거절', () async {
    final server = FakeOperator();
    final s = AppState.fresh()
      ..operators = server
      ..member = true;
    await s.loadOperator();
    expect(s.operatorLoaded, isTrue);
    expect(s.operatedGyms, isEmpty);

    expect(await s.applyOperator(gym: gym.name, businessNo: '220-81-62517', contact: '김대표 010-1234-5678', note: '대표'), isNull);
    expect(s.operatorApps.single.status, OperatorStatus.pending);
    expect(server.applied.single['gym'], gym.id);
    expect(await s.applyOperator(gym: gym.name, businessNo: '220-81-62517', contact: '010-1234-5678'), '이미 신청해서 확인 중이에요');
    expect(await s.saveOperatorGear(gym.name, ['x']), isFalse);

    server.decide(gym.id, OperatorStatus.approved);
    await s.loadOperator();
    expect(s.operatedGyms, [gym.name]);

    final ids = b.gear.take(2).map((m) => m.id).toList();
    s.registerGymGear(gym.name, {b.gear.last.id}); // 예전 방식으로 이 기기에만 등록해 둔 목록
    s.gearReports['${gym.name}|${ids.first}'] = false;
    expect(await s.saveOperatorGear(gym.name, ids.reversed), isTrue);
    expect(server.saved[gym.id], ids); // 기구 목록 순서로 정리해 보냄
    expect(s.operatorGear.containsKey(gym.name), isFalse);
    expect(s.gearReports.keys.where((k) => k.startsWith('${gym.name}|')), isEmpty);
    expect(s.operatorApps.single.gear, ids);
  });

  testWidgets('전용관 보유 기구 — 비회원은 로그인 안내, 신청서 검사 → 확인 중, 승인되면 기구 편집', (t) async {
    final s = AppState.I;
    final server = FakeOperator();
    final before = (s.operators, s.member);
    s
      ..operators = server
      ..member = false
      ..operatorApps = const []
      ..operatorLoaded = false;
    addTearDown(() {
      s
        ..operators = before.$1
        ..member = before.$2
        ..operatorApps = const []
        ..operatorLoaded = false;
    });
    t.view.physicalSize = const Size(430 * 3, 2400 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final filters = B2BFilters();
    addTearDown(filters.dispose);
    await t.pumpWidget(MaterialApp(
      scaffoldMessengerKey: s.messengerKey,
      home: Scaffold(body: ListenableBuilder(listenable: s, builder: (_, _) => B2BView(B2BPage.gear, filters))),
    ));
    await t.pumpAndSettle();
    expect(find.textContaining('카카오 회원만 운영자 신청'), findsOneWidget);

    s.member = true;
    s.notifyListeners();
    await t.pumpAndSettle();
    expect(find.text('운영자 신청 보내기'), findsOneWidget);
    await t.tap(find.text('운영자 신청 보내기'));
    await t.pumpAndSettle();
    expect(find.text('헬스장을 골라 주세요'), findsOneWidget);
    expect(find.text('사업자등록번호 10자리를 확인해 주세요'), findsOneWidget);
    expect(server.applied, isEmpty);

    await t.tap(find.text(gym.name));
    await t.enterText(find.byType(TextField).at(0), '220-81-62517');
    await t.enterText(find.byType(TextField).at(1), '김대표 010-1234-5678');
    await t.pumpAndSettle();
    await t.tap(find.text('운영자 신청 보내기'));
    await t.pumpAndSettle();
    expect(server.applied.single, {'gym': gym.id, 'businessNo': '220-81-62517', 'contact': '김대표 010-1234-5678', 'note': ''});
    expect(find.text('확인 중'), findsOneWidget);

    server.decide(gym.id, OperatorStatus.approved);
    await s.loadOperator();
    await t.pumpAndSettle();
    expect(find.textContaining('승인된 운영자예요.'), findsOneWidget);
    final first = gearCatalog.first;
    final wasOn = s.listedGear(gym.name).contains(first.id);
    await t.tap(find.text(first.nameKo).first);
    await t.pumpAndSettle();
    await t.tap(find.textContaining('저장하고 매칭에 반영'));
    await t.pumpAndSettle();
    expect(server.saved[gym.id]!.contains(first.id), !wasOn); // 누른 기구만 바뀌어 저장
  });
}
