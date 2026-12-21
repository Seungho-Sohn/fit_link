// N7-3 PT 예약 요청 — 운영자가 트레이너를 올림 → 회원이 희망 시간 1~3개 + 전화번호로 요청 → 운영자 수락(시간 하나)·거절(사유)
import 'package:fit_link/data/catalog.dart';
import 'package:fit_link/data/pt.dart';
import 'package:fit_link/screens/b2b_screen.dart';
import 'package:fit_link/screens/home/trainer_section.dart';
import 'package:fit_link/services/operator_service.dart';
import 'package:fit_link/services/pt_service.dart';
import 'package:fit_link/state/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'operator_test.dart' show FakeOperator;

/// 서버(server/src/pt-api.ts)처럼 동작하는 메모리 PT 서비스 — 운영자 확인은 [operated]로
class FakePt implements PtService {
  final trainerList = <PtTrainer>[];
  final requests = <PtRequest>[];
  final sent = <Map<String, Object?>>[];
  Set<String> operated = {};
  int _n = 0;

  void _op(String gymId) {
    if (!operated.contains(gymId)) throw const PtException('not-operator', '이 헬스장의 승인된 운영자만 할 수 있어요.');
  }

  @override
  bool get ready => true;

  @override
  Future<List<PtTrainer>> trainers() async => [for (final t in trainerList) if (!t.hidden) t];

  @override
  Future<PtRequest> request({required String trainerId, required List<DateTime> slots, required String phone, String goal = '', String note = ''}) async {
    final t = trainerList.where((x) => x.id == trainerId && !x.hidden).firstOrNull ?? (throw const PtException('not-found', '트레이너를 찾을 수 없어요.'));
    if (requests.where((r) => r.status == PtStatus.pending).length >= 3) throw const PtException('too-many', '답을 기다리는 요청은 3개까지예요.');
    sent.add({'trainer': trainerId, 'slots': slots, 'phone': phone, 'goal': goal, 'note': note});
    final r = PtRequest(id: 'r${++_n}', gymId: t.gymId, trainerId: t.id, trainerName: t.name, slots: [...slots]..sort(), goal: goal, note: note, phone: phone, status: PtStatus.pending, createdAt: DateTime(2026, 12, 22, 9));
    requests.insert(0, r);
    return PtRequest(id: r.id, gymId: r.gymId, trainerId: r.trainerId, trainerName: r.trainerName, slots: r.slots, goal: goal, note: note, status: r.status, createdAt: r.createdAt);
  }

  @override
  Future<List<PtRequest>> mine() async => [...requests];

  @override
  Future<void> cancel(String id) async {
    final i = requests.indexWhere((r) => r.id == id && r.status.open);
    if (i < 0) throw const PtException('not-found', '취소할 수 있는 요청이 없어요.');
    requests[i] = requests[i].copyWith(status: PtStatus.canceled);
  }

  @override
  Future<GymPt> gym(String gymId) async {
    _op(gymId);
    return GymPt(trainers: [for (final t in trainerList) if (t.gymId == gymId) t], requests: [for (final r in requests) if (r.gymId == gymId) r]);
  }

  @override
  Future<PtTrainer> saveTrainer(String gymId, TrainerForm f, {String? id}) async {
    _op(gymId);
    final t = PtTrainer(id: id ?? 't${++_n}', gymId: gymId, name: f.name, specialties: f.specialties, price: f.price, intro: f.intro);
    final i = trainerList.indexWhere((x) => x.id == id);
    i < 0 ? trainerList.add(t) : trainerList[i] = t;
    return t;
  }

  @override
  Future<void> deleteTrainer(String id) async {
    final t = trainerList.firstWhere((x) => x.id == id);
    _op(t.gymId);
    trainerList.remove(t);
    for (final (i, r) in requests.indexed) {
      if (r.trainerId == id && r.status == PtStatus.pending) requests[i] = r.copyWith(status: PtStatus.rejected, reason: '트레이너 정보가 내려갔어요. 헬스장에 문의해 주세요.');
    }
  }

  @override
  Future<PtRequest> decide(String id, {DateTime? slot, String? reason}) async {
    final i = requests.indexWhere((r) => r.id == id);
    final r = requests[i];
    _op(r.gymId);
    if (r.status != PtStatus.pending) throw const PtException('wrong-status', '이미 처리됐거나 회원이 취소한 요청이에요.');
    if (slot != null && !r.slots.contains(slot)) throw const PtException('invalid-argument', '회원이 고른 희망 시간 중 하나를 골라 주세요.');
    return requests[i] = r.copyWith(status: slot != null ? PtStatus.accepted : PtStatus.rejected, confirmedAt: slot, reason: reason);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final gym = Catalog.bundledCatalog.gyms.first;
  final now = DateTime(2026, 12, 22, 10, 20); // 화요일
  final slot1 = DateTime(2026, 12, 23, 18), slot2 = DateTime(2026, 12, 24, 9);

  test('시간·전화번호·가격 표시 규칙', () {
    expect(ptDays(now).length, ptDaysAhead);
    expect(ptDayLabel(ptDays(now)[0], now), '오늘');
    expect(ptDayLabel(ptDays(now)[1], now), '내일');
    expect(ptDayLabel(ptDays(now)[2], now), '목');
    expect(ptWhen(slot1), '12월 23일(수) 18:00');
    expect(ptPhone('010-1234-5678'), '01012345678');
    expect(ptPhone('02 123 4567'), '021234567');
    expect(ptPhone('1234'), isNull);
    expect(ptPhoneLabel('01012345678'), '010-1234-5678');
    expect(ptPhoneLabel('0212345678'), '02-1234-5678');
    expect(ptPrice(55000), '회당 55,000원');
    expect(ptPrice(null), '가격 상담');
  });

  test('응답 읽기 — 모르는 상태·빠진 값은 건너뜀, 시간은 기기 시간대로', () {
    final r = PtRequest.fromJson({
      'id': 'r1', 'gym': gym.id, 'trainer': {'id': 't1', 'name': '박강현'}, 'slots': ['2026-12-23T09:00:00.000Z'],
      'status': 'accepted', 'confirmedAt': '2026-12-23T09:00:00.000Z', 'createdAt': '2026-12-22T01:00:00.000Z', 'phone': '01012345678',
    })!;
    expect(r.status, PtStatus.accepted);
    expect(r.confirmedAt, DateTime.utc(2026, 12, 23, 9).toLocal());
    expect(r.phone, '01012345678');
    expect(PtRequest.fromJson({'id': 'r1', 'gym': 'g', 'trainer': {'id': 't'}, 'status': 'weird', 'createdAt': '2026-12-22T01:00:00Z'}), isNull);
    expect(PtTrainer.fromJson({'id': 't1', 'gym': 'g', 'name': '이수민', 'price': null})!.price, isNull);
    expect(PtTrainer.fromJson({'id': 't1'}), isNull);
  });

  test('회원: 트레이너 받기 → 요청 → 운영자 수락 → 내 요청에 확정 시간, 취소', () async {
    final server = FakePt()..operated = {gym.id};
    final s = AppState.fresh()
      ..pt = server
      ..now = (() => now);
    await s.loadPt();
    expect(s.ptTrainers, isEmpty);
    expect(s.ptRequests, isEmpty); // 비회원은 내 요청을 받지 않음

    s.operatorApps = [OperatorApplication(gymId: gym.id, status: OperatorStatus.approved)];
    expect(await s.saveTrainer(gym.name, (name: '박강현', specialties: ['웨이트'], price: 55000, intro: '')), isTrue);
    expect(s.gymPt[gym.name]!.trainers.single.name, '박강현');
    await s.loadPt();
    final t = s.ptTrainers.single;

    s.member = true;
    expect(await s.requestPt(t, slots: [slot2, slot1], phone: '01098765432', goal: '다이어트'), isNull);
    expect(s.ptRequests.single.status, PtStatus.pending);
    expect(s.ptRequests.single.slots, [slot1, slot2]);
    expect(server.sent.single['phone'], '01098765432');

    await s.loadGymPt(gym.name);
    expect(s.ptPendingForMe, 1);
    final r = s.gymPt[gym.name]!.requests.single;
    expect(r.phone, '01098765432'); // 운영자 화면에만
    expect(await s.decidePt(gym.name, r, slot: slot2), isTrue);
    expect(s.ptPendingForMe, 0);
    expect(await s.decidePt(gym.name, r, reason: '마감'), isFalse); // 이미 처리됨
    await s.loadPt();
    expect(s.ptRequests.single.status, PtStatus.accepted);
    expect(s.ptRequests.single.confirmedAt, slot2);

    expect(await s.cancelPt(s.ptRequests.single), isTrue);
    expect(s.ptRequests.single.status, PtStatus.canceled);
  });

  test('운영자: 승인 안 된 헬스장은 거절 + 운영자 정보 다시 받기, 트레이너를 내리면 기다리던 요청은 거절로', () async {
    final server = FakePt();
    final ops = FakeOperator()..decide(gym.id, OperatorStatus.approved);
    final s = AppState.fresh()
      ..pt = server
      ..operators = ops
      ..member = true;
    await s.loadOperator();
    expect(await s.saveTrainer(gym.name, (name: '김하늘', specialties: const [], price: null, intro: '')), isFalse); // 서버에서는 아직 운영자 아님
    expect(s.gymPtError, isNotNull);

    server.operated = {gym.id};
    expect(await s.saveTrainer(gym.name, (name: '김하늘', specialties: const [], price: null, intro: '')), isTrue);
    await s.loadPt();
    expect(await s.requestPt(s.ptTrainers.single, slots: [slot1], phone: '01011112222'), isNull);
    await s.loadGymPt(gym.name);
    expect(await s.removeTrainer(gym.name, s.gymPt[gym.name]!.trainers.single), isTrue);
    expect(s.gymPt[gym.name]!.trainers, isEmpty);
    expect(s.gymPt[gym.name]!.requests.single.status, PtStatus.rejected);
    expect(s.ptTrainers, isEmpty);
  });

  group('화면', () {
    late FakePt server;
    late (PtService, bool, List<OperatorApplication>, DateTime Function()) before;
    setUp(() {
      final s = AppState.I;
      before = (s.pt, s.member, s.operatorApps, s.now);
      server = FakePt()..operated = {gym.id};
      server.trainerList.add(PtTrainer(id: 't1', gymId: gym.id, name: '박강현', specialties: const ['웨이트'], price: 55000, intro: '근비대 전문'));
      s
        ..pt = server
        ..member = true
        ..now = (() => now)
        ..ptTrainers = const []
        ..ptLoaded = false
        ..ptRequests = const []
        ..gymPt.clear();
    });
    tearDown(() {
      final s = AppState.I;
      s
        ..pt = before.$1
        ..member = before.$2
        ..operatorApps = before.$3
        ..now = before.$4
        ..ptTrainers = const []
        ..ptLoaded = false
        ..ptRequests = const []
        ..operatorLoaded = false
        ..gymPt.clear();
    });

    Future<void> pump(WidgetTester t, Widget child) async {
      t.view.physicalSize = const Size(430 * 3, 2400 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
        scaffoldMessengerKey: AppState.I.messengerKey,
        home: Scaffold(body: ListenableBuilder(listenable: AppState.I, builder: (_, _) => SingleChildScrollView(child: child))),
      ));
      await t.pumpAndSettle();
    }

    testWidgets('홈 트레이너 → 요청 시트: 시간·전화번호 검사 → 보내면 내 예약 요청 카드', (t) async {
      await pump(t, const TrainerSection());
      expect(find.text('박강현 트레이너'), findsOneWidget);
      expect(find.textContaining('★'), findsNothing); // 가짜 평점 없음
      await t.tap(find.text('PT 요청하기'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.textContaining('PT 요청 보내기'));
      await t.tap(find.textContaining('PT 요청 보내기'));
      await t.pumpAndSettle();
      expect(find.text('희망 시간을 1개 이상 골라 주세요'), findsOneWidget);
      expect(find.text('전화번호를 확인해 주세요'), findsOneWidget);
      expect(server.sent, isEmpty);

      await t.tap(find.bySemanticsLabel('12월 23일 내일'));
      await t.pumpAndSettle();
      await t.tap(find.bySemanticsLabel('18시'));
      await t.pumpAndSettle();
      expect(find.text('12월 23일(수) 18:00  ✕'), findsOneWidget);
      await t.enterText(find.byType(TextField).first, '010-9876-5432');
      await t.ensureVisible(find.textContaining('희망 시간 1개로'));
      await t.tap(find.textContaining('희망 시간 1개로'));
      await t.pumpAndSettle();
      expect(server.sent.single['slots'], [slot1]);
      expect(server.sent.single['phone'], '01098765432');
      expect(find.text('내 예약 요청 1건 진행 중'), findsOneWidget);
    });

    testWidgets('지난 시간은 고를 수 없고, 비회원은 로그인 안내', (t) async {
      await pump(t, const TrainerSection());
      await t.tap(find.text('PT 요청하기'));
      await t.pumpAndSettle();
      await t.tap(find.bySemanticsLabel('9시 (지난 시간)')); // 오늘 10:20 → 9시는 지남
      await t.pumpAndSettle();
      expect(find.textContaining('✕'), findsNothing);
      Navigator.of(t.element(find.text('박강현 트레이너 PT 요청'))).pop();
      await t.pumpAndSettle();

      AppState.I.member = false;
      AppState.I.notifyListeners();
      await t.pumpAndSettle();
      await t.tap(find.text('PT 요청하기'));
      await t.pumpAndSettle();
      expect(find.text('회원만 요청할 수 있어요'), findsOneWidget);
    });

    testWidgets('전용관 PT 예약 관리 — 요청(전화번호 보임) 수락, 트레이너 올리기', (t) async {
      final s = AppState.I;
      s
        ..operatorApps = [OperatorApplication(gymId: gym.id, status: OperatorStatus.approved)]
        ..operatorLoaded = true;
      server.requests.add(PtRequest(id: 'r1', gymId: gym.id, trainerId: 't1', trainerName: '박강현', slots: [slot1, slot2], phone: '01098765432', goal: '다이어트', status: PtStatus.pending, createdAt: now));
      final filters = B2BFilters();
      addTearDown(filters.dispose);
      t.view.physicalSize = const Size(430 * 3, 2400 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
        scaffoldMessengerKey: s.messengerKey,
        home: Scaffold(body: ListenableBuilder(listenable: s, builder: (_, _) => B2BView(B2BPage.pt, filters))),
      ));
      await t.pumpAndSettle();
      expect(find.text('연락처 010-9876-5432'), findsOneWidget);
      await t.tap(find.text('수락 (시간 고르기)'));
      await t.pumpAndSettle();
      await t.tap(find.bySemanticsLabel('12월 24일(목) 09:00로 수락'));
      await t.pumpAndSettle();
      expect(server.requests.single.status, PtStatus.accepted);
      expect(server.requests.single.confirmedAt, slot2);
      expect(find.text('확정: 12월 24일(목) 09:00'), findsOneWidget);

      await t.tap(find.text('트레이너 올리기'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).at(0), '이수민');
      await t.enterText(find.byType(TextField).at(1), '50,000');
      await t.tap(find.text('저장하고 회원 앱에 보이기'));
      await t.pumpAndSettle();
      expect(server.trainerList.last.name, '이수민');
      expect(server.trainerList.last.price, 50000);
      expect(find.text('이수민 트레이너'), findsOneWidget);
    });
  });
}
