import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:fit_link/data/equipment.dart';
import 'package:fit_link/data/mock_data.dart';
import 'package:fit_link/data/workout.dart';
import 'package:fit_link/state/app_state.dart';
import 'package:fit_link/state/persistence.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized(); // toast()가 GlobalKey에 접근

  /// 2026-11-12(목) 10:00 기준 시계
  var clock = DateTime(2026, 11, 12, 10);
  AppState newState(StateStore store) => AppState.fresh()
    ..now = (() => clock)
    ..attachStore(store);

  setUp(() => clock = DateTime(2026, 11, 12, 10));

  test('저장한 상태를 다음 실행에서 그대로 복원한다', () {
    final store = MemoryStore();
    final a = newState(store);
    a.finishOnboard(1);
    a.addPost('운동 인증', '오늘 등 운동');
    a.registerGymGear(AppState.myGym, ['cybex-pulldown']);
    a.reportGear('코어짐24 역삼', 'hs-sel-pulldown', present: false);

    final b = newState(MemoryStore(store.data));
    expect(b.toJson(), a.toJson());
    expect(b.onboarded, isTrue);
    expect(b.goal, '체지방 감량');
    expect(b.feed.first.txt, '오늘 등 운동');
  });

  test('저장 대상이 바뀔 때만 쓴다 (화면 이동은 저장하지 않음)', () {
    final store = MemoryStore();
    final s = newState(store);
    s.go(AppPage.gear);
    s.goB2B(B2BPage.quote);
    s.go(AppPage.my);
    expect(store.writes, 0);

    s.addPost('질문', '분할 추천해 주세요');
    expect(store.writes, 1);
  });

  test('저장본이 깨져 있거나 형식이 다르면 초기 상태로 시작한다', () {
    final defaults = (AppState.fresh()..now = (() => clock)).toJson();
    for (final bad in ['{not json', '[]', jsonEncode({'schema': 999}), jsonEncode({'schema': 1, 'onboarded': 'x'})]) {
      final s = newState(MemoryStore(bad));
      expect(s.toJson(), defaults, reason: bad);
    }
  });

  test('일부 필드만 잘못돼도 반쯤 복원된 상태가 되지 않는다', () {
    final good = AppState.fresh()..finishOnboard(2);
    final j = good.toJson()..['gearReports'] = 'oops'; // 마지막에 읽는 필드만 깨뜨림
    final s = newState(MemoryStore(jsonEncode(j)));
    expect(s.onboarded, isFalse);
  });

  group('커뮤니티 저장', () {
    test('내가 쓴 글 · 댓글 · 좋아요가 다음 실행에도 남는다', () {
      final store = MemoryStore();
      final a = newState(store);
      final mine = a.addPost('운동 인증', '오늘 하체 끝');
      a.addComment(mine, '나도 수고했다');
      final seed = seedPosts[0];
      a.addComment(seed, '멋져요');
      a.toggleLike(seed);
      a.toggleLike(seedPosts[1]); // 원래 좋아요 상태였던 글 → 취소

      final b = newState(MemoryStore(store.data));
      expect(b.feed.first.txt, '오늘 하체 끝');
      expect(b.feed.length, seedPosts.length + 1);
      expect(b.commentsOf(b.feed.first).single.text, '나도 수고했다');
      expect(b.commentsOf(seed).last.text, '멋져요');
      expect((b.isLiked(seed), b.likeCount(seed)), (true, seed.likes + 1));
      expect((b.isLiked(seedPosts[1]), b.likeCount(seedPosts[1])), (false, seedPosts[1].likes - 1));
      expect(b.commentCount(seed), seed.comments + 1);
      expect(b.toJson(), a.toJson());
    });

    test('좋아요를 두 번 누르면 원래대로 (저장할 기록도 없음)', () {
      final s = newState(MemoryStore());
      s.toggleLike(seedPosts[0]);
      s.toggleLike(seedPosts[0]);
      expect(s.likeOverrides, isEmpty);
      expect(s.likeCount(seedPosts[0]), seedPosts[0].likes);
    });

    test('예전 저장본(포인트·미션·장바구니·찜 포함, 새 항목 없음)도 읽고, 빠진 기능의 값은 버린다', () {
      final j = {
        'schema': 1,
        'onboarded': true,
        'goal': '체형 유지',
        'points': 777,
        'earned': 4200,
        'ptHistory': [],
        'missions': {'출석 3일': 3},
        'dealsLeft': {},
        'cart': {'p1': 2},
        'myOrders': '1건',
        'dcart': {},
        'dfavs': ['s2'],
      };
      final s = newState(MemoryStore(jsonEncode(j)));
      expect((s.onboarded, s.goal), (true, '체형 유지'));
      expect(s.feed.length, seedPosts.length);
      expect(s.toJson().keys, isNot(contains('points')));
      expect(s.toJson().keys, isNot(contains('cart')));
    });
  });

  group('헬스장 보유 기구 (운영자 등록 · 이용자 제보)', () {
    const gym = AppState.myGym; // 기본 데이터: hs-pl-pulldown 등 5종
    test('운영자 등록이 기본 데이터를 대체하고 매칭에 반영된다', () {
      final s = newState(MemoryStore());
      expect(s.gearSource(gym, 'hs-pl-pulldown'), GearSource.listed);
      final before = matchGyms(gearById('matrix-leg-press'), gear: s.gymGearNow);
      expect(before.firstWhere((m) => m.gym.name == gym).level, MatchLevel.alternative);

      s.registerGymGear(gym, ['matrix-leg-press', 'hs-pl-pulldown']);
      expect(s.listedGear(gym), ['hs-pl-pulldown', 'matrix-leg-press']); // 카탈로그 순서
      expect(s.gearSource(gym, 'matrix-leg-press'), GearSource.operator);
      final after = matchGyms(gearById('matrix-leg-press'), gear: s.gymGearNow);
      expect(after.first.gym.name, gym);
      expect(after.first.level, MatchLevel.exact);
      // 등록에서 뺀 기구는 더 이상 매칭되지 않음
      expect(matchGyms(gearById('lf-ins-row'), gear: s.gymGearNow).where((m) => m.gym.name == gym && m.level == MatchLevel.exact), isEmpty);
    });

    test('"없어요" 제보는 매칭에서 빼고, 다시 고칠 수 있다', () {
      final s = newState(MemoryStore());
      s.reportGear(gym, 'hs-pl-pulldown', present: true);
      expect(s.gearSource(gym, 'hs-pl-pulldown'), GearSource.member);

      s.reportGear(gym, 'hs-pl-pulldown', present: false);
      expect(s.gymGearNow[gym], isNot(contains('hs-pl-pulldown')));
      expect(s.gearReportCount(gym), (present: 0, missing: 1));

      s.registerGymGear(gym, ['hs-pl-pulldown']); // 운영자가 확인하면 제보는 처리 완료
      expect(s.gearReportCount(gym), (present: 0, missing: 0));
      expect(s.gymGearNow[gym], ['hs-pl-pulldown']);
    });

    test('등록·제보가 다음 실행에도 남고, 사라진 헬스장·기구 기록은 버린다', () {
      final store = MemoryStore();
      final a = newState(store);
      a.registerGymGear(gym, ['cybex-pulldown']);
      a.reportGear('코어짐24 역삼', 'hs-sel-pulldown', present: false);
      final b = newState(MemoryStore(store.data));
      expect(b.toJson(), a.toJson());
      expect(b.listedGear(gym), ['cybex-pulldown']);

      final j = a.toJson()
        ..['operatorGear'] = {gym: ['cybex-pulldown', 'gone'], '없는 헬스장': ['cybex-pulldown']}
        ..['gearReports'] = {'$gym|gone': true, '없는 헬스장|cybex-pulldown': false, 'broken': true, '$gym|cybex-pulldown': true};
      final c = newState(MemoryStore(jsonEncode(j)));
      expect(c.operatorGear, {gym: ['cybex-pulldown']});
      expect(c.gearReports, {'$gym|cybex-pulldown': true});
    });
  });

  test('내 이용권(체인)이 다음 실행에도 남고, 데이터에서 사라진 체인은 버린다', () {
    final store = MemoryStore();
    final a = newState(store);
    a.toggleChain('스틸핏');
    expect(a.gymsForMe.map((g) => g.name), ['스틸핏 강남점', '스틸핏 역삼점']);
    a.toggleChain('코어짐24');
    a.toggleChain('스틸핏'); // 다시 누르면 해제
    final b = newState(MemoryStore(store.data));
    expect(b.myChains, {'코어짐24'});
    expect(b.gymsForMe.every((g) => g.chain == '코어짐24'), isTrue);
    b.clearChains();
    expect(b.gymsForMe.length, gyms.length);

    final j = a.toJson()..['myChains'] = ['스틸핏', '없어진 체인'];
    expect(newState(MemoryStore(jsonEncode(j))).myChains, {'스틸핏'});
  });

  test('온보딩 답(빈도·관심)이 남고, 예전·잘못된 값은 미응답으로 읽는다', () {
    final store = MemoryStore();
    final a = newState(store);
    a.finishOnboard(0, freq: 2, interest: 1);
    a.setProfile(goalIdx: 2);
    final b = newState(MemoryStore(store.data));
    expect((b.goal, b.freq, b.interest), ('체형 유지', 2, 1));

    final old = a.toJson()
      ..remove('freq')
      ..['interest'] = 9;
    final c = newState(MemoryStore(jsonEncode(old)));
    expect((c.onboarded, c.freq, c.interest), (true, null, null));
  });

  test('적용한 프로그램이 남고, 모르는 프로그램이나 깨진 날짜는 적용 안 함', () {
    final store = MemoryStore();
    final a = newState(store);
    a.applyProgram('ppl');
    a.applyProgram('none'); // 무시
    final b = newState(MemoryStore(store.data));
    expect((b.program, b.programStart), ('ppl', '2026-11-12'));
    expect(b.routine.split, 'PPL 푸시·풀·레그');
    for (final bad in [{'program': 'gone', 'programStart': '2026-11-12'}, {'program': 'ppl', 'programStart': 'x'}, {'program': 3}]) {
      final c = newState(MemoryStore(jsonEncode(a.toJson()..addAll(bad))));
      expect((c.program, c.programStart), (null, null), reason: '$bad');
    }
    b.clearProgram();
    expect(b.toJson()['program'], isNull);
  });

  group('물 섭취 · 운동 기록 저장', () {
    const ex = 'lat-pulldown';

    test('다음 실행에도 남는다', () {
      final store = MemoryStore();
      final a = newState(store);
      a.setWater(3);
      a.saveSets(ex, dayKey(clock), const [SetLog(62.5, 10, done: true), SetLog(60, 12)]);
      final b = newState(MemoryStore(store.data));
      expect(b.waterToday, 3);
      expect([for (final s in b.setsOn(ex, dayKey(clock))!) (s.kg, s.reps, s.done)], [(62.5, 10, true), (60.0, 12, false)]);
      expect(b.toJson(), a.toJson());
    });

    test('맨몸 세트(무게 없음)와 고른 종목이 남고, 없는 종목이면 기본값', () {
      final store = MemoryStore();
      final a = newState(store);
      a.saveSets('push-up', dayKey(clock), const [SetLog(0, 15, done: true)]);
      a.selectLogExercise('push-up');
      a.selectLogExercise('no-such'); // 모르는 종목은 무시
      final b = newState(MemoryStore(store.data));
      expect((b.logExercise, b.doneSets('push-up', dayKey(clock))), ('push-up', 1));
      clock = DateTime(2026, 11, 13, 9);
      expect(b.bestRepsBefore('push-up', dayKey(clock)), 15);

      for (final bad in ['gone', null, 3]) {
        expect(newState(MemoryStore(jsonEncode(a.toJson()..['logExercise'] = bad))).logExercise, 'lat-pulldown', reason: '$bad');
      }
    });

    test('날짜가 바뀌면 물은 0컵부터, 운동은 지난 기록이 된다', () {
      final s = newState(MemoryStore());
      expect(s.bestBefore(ex, dayKey(clock)), isNull);
      s.setWater(5);
      s.saveSets(ex, dayKey(clock), const [SetLog(60, 12, done: true), SetLog(70, 5)]); // 70kg는 완료하지 않음
      expect(s.bestBefore(ex, dayKey(clock)), isNull); // 오늘 기록은 비교 기준이 아님
      clock = DateTime(2026, 11, 13, 0, 1);
      expect(s.waterToday, 0);
      expect(s.setsOn(ex, dayKey(clock)), isNull);
      expect(s.previousSets(ex, dayKey(clock)).single.label, '60kg × 12');
      expect(s.bestBefore(ex, dayKey(clock)), 60);

      s.saveSets(ex, dayKey(clock), const [SetLog(50, 12)]); // 완료한 세트가 없는 날은 건너뜀
      clock = DateTime(2026, 11, 14, 10);
      expect(s.previousSets(ex, dayKey(clock)).single.kg, 60);
    });

    test('잘못된 입력은 미입력으로 보고 완료할 수 없다', () {
      for (final bad in ['', 'abc', 'NaN', 'Infinity', '1e999', '-5', '1000']) {
        final s = SetLog.parse(bad, '10', done: true);
        expect((s.kg, s.done), (0.0, false), reason: bad);
      }
      expect(SetLog.parse('62.5', '10', done: true).done, isTrue);
      expect(SetLog.parse('60', '2.5', done: true).done, isFalse);
    });

    test('물은 하루 8컵까지, 0컵이면 기록을 남기지 않고, 최근 90일만 둔다', () {
      final s = newState(MemoryStore());
      s.setWater(99);
      expect(s.waterToday, 8);
      s.setWater(0);
      expect(s.waterLog, isEmpty);
      for (int i = 0; i < 100; i++) {
        clock = DateTime(2026, 1, 1 + i);
        s.setWater(1);
      }
      expect(s.waterLog.length, 90);
      expect(s.waterToday, 1);
      expect(s.waterLog.containsKey('2026-01-01'), isFalse);
    });

    test('2.0.2 이하 저장본(새 항목 없음)도 읽는다', () {
      final j = (AppState.fresh()..finishOnboard(2)).toJson()
        ..remove('water')
        ..remove('workouts');
      final s = newState(MemoryStore(jsonEncode(j)));
      expect((s.onboarded, s.waterToday, s.workoutLog.isEmpty), (true, 0, true));
    });
  });

  test('글·댓글 시각 표시', () {
    final at = DateTime(2026, 11, 13, 10);
    expect(agoLabel(at, DateTime(2026, 11, 13, 10, 0, 30)), '방금');
    expect(agoLabel(at, DateTime(2026, 11, 13, 10, 12)), '12분 전');
    expect(agoLabel(at, DateTime(2026, 11, 13, 13, 5)), '3시간 전');
    expect(agoLabel(at, DateTime(2026, 11, 14, 9)), '11월 13일');
  });

  test('PrefsStore: SharedPreferences에 쓰고 다시 열어 읽는다', () async {
    SharedPreferences.setMockInitialValues({});
    final s = newState(await PrefsStore.open());
    s.addPost('꿀팁', '물 많이 드세요');
    await Future<void>.delayed(Duration.zero); // 비동기 쓰기 완료 대기

    final reopened = newState(await PrefsStore.open());
    expect(reopened.feed.first.txt, '물 많이 드세요');
  });
}
