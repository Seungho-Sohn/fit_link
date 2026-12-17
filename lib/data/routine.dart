// 온보딩 답(목표 · 빈도 · 관심 운동)으로 만드는 홈 맞춤 루틴 (F-HOME-11, F-APP-1.2/1.3).
// AI가 아니라 정해진 규칙이다. 분할은 온보딩 미리보기(obSteps)의 약속을 따른다.
import 'catalog.dart';
import 'equipment.dart';
import 'mock_data.dart';

const goalNames = ['근육량 증가', '체지방 감량', '체형 유지'];
const defaultFreq = 1, defaultInterest = 0; // 답하지 않았을 때: 주 3–4회 · 웨이트

enum BodyPart {
  chest('가슴'),
  back('등'),
  legs('하체'),
  shoulders('어깨'),
  biceps('이두'),
  triceps('삼두'),
  cardio('유산소');

  const BodyPart(this.label);
  final String label;
}

/// 루틴의 운동 하나. [id]는 운동 기록([logExercises])의 id이고, 기구 운동이면 기구 데이터(exercises)의 id와 같다.
class RoutineMove {
  final String name, detail;
  final BodyPart part;
  final String? id;
  const RoutineMove(this.name, this.detail, this.part, {this.id});
}

class RoutineDay {
  final String title;
  final List<RoutineMove> moves;
  final int minutes;
  const RoutineDay(this.title, this.moves, this.minutes);

  /// 헬스장 기구가 필요한 운동
  List<Exercise> get machines => [
        for (final m in moves) ...exercises.where((e) => e.id == m.id),
      ];
}

class RoutinePlan {
  final String split; // '밀기·당기기·하체 3분할'
  final List<RoutineDay> days;

  /// 프로그램을 시작한 날 — 이날이 1일차. 없으면 달력 날짜로 돈다.
  final DateTime? start;
  const RoutinePlan(this.split, this.days, {this.start});

  /// 날짜에 따라 순서대로 돌아가는 날의 번호
  int dayIndex(DateTime date) {
    final from = start == null ? DateTime.utc(2026) : DateTime.utc(start!.year, start!.month, start!.day);
    return DateTime.utc(date.year, date.month, date.day).difference(from).inDays % days.length;
  }
}

typedef _Pick = ({String name, String id});

const _weight = <BodyPart, List<_Pick>>{
  // 바벨 3종목은 5×5 프로그램용으로 각 부위 맨 뒤에 둔다 — 루틴은 앞에서부터 고르므로 기존 루틴은 그대로
  BodyPart.chest: [(name: '머신 체스트 프레스', id: 'chest-press'), (name: '덤벨 플라이', id: 'db-fly'), (name: '인클라인 덤벨 프레스', id: 'db-incline-press'), (name: '바벨 벤치프레스', id: 'barbell-bench')],
  BodyPart.back: [(name: '랫풀다운', id: 'lat-pulldown'), (name: '시티드 로우', id: 'seated-row'), (name: '덤벨 풀오버', id: 'db-pullover'), (name: '데드리프트', id: 'deadlift')],
  BodyPart.legs: [(name: '레그 프레스', id: 'leg-press'), (name: '고블릿 스쿼트', id: 'goblet-squat'), (name: '덤벨 런지', id: 'db-lunge'), (name: '바벨 스쿼트', id: 'barbell-squat')],
  BodyPart.shoulders: [(name: '덤벨 숄더 프레스', id: 'db-shoulder-press'), (name: '사이드 래터럴 레이즈', id: 'side-raise'), (name: '리어 델트 레이즈', id: 'rear-delt-raise')],
  BodyPart.biceps: [(name: '덤벨 컬', id: 'db-curl'), (name: '해머 컬', id: 'hammer-curl')],
  BodyPart.triceps: [(name: '덤벨 킥백', id: 'db-kickback'), (name: '오버헤드 익스텐션', id: 'overhead-extension')],
};

const _home = <BodyPart, List<_Pick>>{
  BodyPart.chest: [(name: '푸시업', id: 'push-up'), (name: '인클라인 푸시업', id: 'incline-push-up'), (name: '와이드 푸시업', id: 'wide-push-up')],
  BodyPart.back: [(name: '슈퍼맨', id: 'superman'), (name: '리버스 스노 엔젤', id: 'reverse-snow-angel'), (name: '타월 로우', id: 'towel-row')],
  BodyPart.legs: [(name: '맨몸 스쿼트', id: 'bw-squat'), (name: '런지', id: 'bw-lunge'), (name: '글루트 브리지', id: 'glute-bridge')],
  BodyPart.shoulders: [(name: '파이크 푸시업', id: 'pike-push-up'), (name: '플랭크 숄더 탭', id: 'plank-shoulder-tap'), (name: '암 서클', id: 'arm-circle')],
  BodyPart.biceps: [(name: '타월 컬', id: 'towel-curl'), (name: '도어 프레임 로우', id: 'door-frame-row')],
  BodyPart.triceps: [(name: '다이아몬드 푸시업', id: 'diamond-push-up'), (name: '의자 딥스', id: 'chair-dips')],
};

/// 분할: 날마다 부위별 운동 수
typedef RoutineSplit = ({String name, List<({String title, Map<BodyPart, int> parts})> days});

const _full = (
  name: '전신(무분할)',
  days: [(title: '전신', parts: {BodyPart.legs: 1, BodyPart.chest: 1, BodyPart.back: 1, BodyPart.shoulders: 1})],
);
const _upperLower = (
  name: '상·하체 2분할',
  days: [
    (title: '상체', parts: {BodyPart.chest: 1, BodyPart.back: 1, BodyPart.shoulders: 1, BodyPart.biceps: 1}),
    (title: '하체', parts: {BodyPart.legs: 3}),
  ],
);
const _ppl = (
  name: '밀기·당기기·하체 3분할',
  days: [
    (title: '밀기(가슴·어깨·삼두)', parts: {BodyPart.chest: 2, BodyPart.shoulders: 1, BodyPart.triceps: 1}),
    (title: '당기기(등·이두)', parts: {BodyPart.back: 3, BodyPart.biceps: 1}),
    (title: '하체', parts: {BodyPart.legs: 3}),
  ],
);
const _five = (
  name: '5분할',
  days: [
    (title: '가슴', parts: {BodyPart.chest: 3}),
    (title: '등', parts: {BodyPart.back: 3}),
    (title: '하체', parts: {BodyPart.legs: 3}),
    (title: '어깨', parts: {BodyPart.shoulders: 3}),
    (title: '팔', parts: {BodyPart.biceps: 2, BodyPart.triceps: 2}),
  ],
);

const _minutesPerSet = 3; // 세트 + 휴식

/// 홈 "운동 프로그램". 적용하면 맞춤 루틴이 이 분할을 따른다 (F-HOME-18).
class Program {
  final String id, level, name, schedule, desc;
  final int? weeks; // null = 상시
  final int perWeek; // 주당 운동 일수 (진행률·주간 리포트 목표)

  /// 5×5처럼 종목을 정해 둔 날 (종목 id) — 없으면 [parts]로 부위별 운동을 고른다
  final List<({String title, List<String> ids})>? fixedDays;
  final RoutineSplit? parts;
  const Program(this.id, this.level, this.name, this.schedule, this.desc, {required this.perWeek, this.weeks, this.fixedDays, this.parts});
}

const _beginner3 = (
  name: '초보 3분할',
  days: [
    (title: '가슴·삼두', parts: {BodyPart.chest: 2, BodyPart.triceps: 1}),
    (title: '등·이두', parts: {BodyPart.back: 2, BodyPart.biceps: 1}),
    (title: '하체', parts: {BodyPart.legs: 3}),
  ],
);

const programs = [
  Program('beginner-3', '초급', '초보 3분할', '주 3회 · 8주', '가슴 · 등 · 하체를 하루씩 나눠 기본기를 잡는 입문 루틴', perWeek: 3, weeks: 8, parts: _beginner3),
  Program('bro-5', '중급', '브로스플릿 5분할', '주 5회 · 12주', '가슴·등·어깨·팔·하체를 부위별로 집중 공략하는 볼륨 루틴', perWeek: 5, weeks: 12, parts: _five),
  Program('ppl', '중상급', 'PPL 푸시·풀·레그', '주 6회 · 상시', '밀기·당기기·하체를 2사이클 돌려 주간 볼륨을 극대화', perWeek: 6, parts: _ppl),
  Program('5x5', '초중급', '5×5 스트렝스', '주 3회 · 상시', '스쿼트·벤치·데드 3대 중량을 5×5로 꾸준히 올리는 근력 프로그램', perWeek: 3, fixedDays: [
    (title: 'A', ids: ['barbell-squat', 'barbell-bench', 'seated-row']),
    (title: 'B', ids: ['barbell-squat', 'db-shoulder-press', 'deadlift']),
  ]),
  Program('upper-lower', '초급', '상하체 2분할', '주 4회 · 8주', '상체·하체를 번갈아 균형 있게 키우는 회복 친화 루틴', perWeek: 4, weeks: 8, parts: _upperLower),
];

Program? programById(String? id) => programs.where((p) => p.id == id).firstOrNull;

RoutinePlan _programPlan(Program p, String goal, DateTime? start) {
  if (p.fixedDays case final fixed?) {
    final all = {for (final l in _weight.entries) for (final x in l.value) x.id: (name: x.name, part: l.key)};
    return RoutinePlan(p.name, [
      for (final d in fixed)
        RoutineDay(d.title, [for (final id in d.ids) RoutineMove(all[id]!.name, '5세트 × 5회', all[id]!.part, id: id)], d.ids.length * 5 * _minutesPerSet),
    ], start: start);
  }
  final plan = _strengthPlan(goal, 1, home: false, split: p.parts);
  return RoutinePlan(p.name, plan.days, start: start);
}

/// 프로그램을 시작한 뒤 몇 주차인지 (1부터)
int programWeek(DateTime start, DateTime now) => DateTime.utc(now.year, now.month, now.day).difference(DateTime.utc(start.year, start.month, start.day)).inDays ~/ 7 + 1;

/// [goal]은 [goalNames] 중 하나, [freq]·[interest]는 온보딩 2·3단계 보기 번호(0~2). null이면 기본값.
/// [program]을 적용했으면 온보딩 답 대신 그 프로그램을 따른다 (항상 헬스장 웨이트).
RoutinePlan buildRoutine({required String goal, int? freq, int? interest, String? program, DateTime? programStart}) {
  if (programById(program) case final p?) return _programPlan(p, goal, programStart);
  final f = freq ?? defaultFreq;
  return (interest ?? defaultInterest) == 2 ? _cardioPlan(goal, f) : _strengthPlan(goal, f, home: interest == 1);
}

/// 목표에 따른 근력 운동의 세트 수 · 횟수
(int sets, int reps) setsAndReps(String goal, int? freq) => switch (goal) {
      '체지방 감량' => (3, 15),
      '체형 유지' => (3, 12),
      _ => ((freq ?? defaultFreq) == 0 ? 3 : 4, 10),
    };

RoutinePlan _strengthPlan(String goal, int freq, {required bool home, RoutineSplit? split}) {
  split ??= switch (freq) {
    0 => _full,
    2 => _five,
    _ => goal == goalNames[2] ? _upperLower : _ppl, // 체형 유지는 상·하체 2분할
  };
  final (sets, reps) = setsAndReps(goal, freq);
  final pool = home ? _home : _weight;
  final days = [
    for (final d in split.days)
      () {
        final moves = [
          for (final e in d.parts.entries)
            for (final p in pool[e.key]!.take(e.value)) RoutineMove(p.name, '$sets세트 × $reps회', e.key, id: p.id),
        ];
        var minutes = moves.length * sets * _minutesPerSet;
        if (goal == goalNames[1]) {
          moves.add(RoutineMove(home ? '제자리 걷기·뛰기' : '빠르게 걷기', '15분', BodyPart.cardio, id: 'walking'));
          minutes += 15;
        }
        return RoutineDay(d.title, moves, minutes);
      }(),
  ];
  return RoutinePlan(split.name, days);
}

RoutinePlan _cardioPlan(String goal, int freq) {
  const all = [
    (title: '편안한 달리기', main: '편안하게 달리기', minutes: 20),
    (title: '인터벌', main: '1분 빠르게 · 2분 걷기 반복', minutes: 18),
    (title: '장거리', main: '천천히 오래 달리기', minutes: 40),
    (title: '템포', main: '조금 숨찬 속도로 달리기', minutes: 20),
    (title: '회복 걷기', main: '가볍게 걷기', minutes: 30),
  ];
  final use = switch (freq) { 0 => all.take(1), 2 => all, _ => all.take(3) };
  final extra = goal == goalNames[1] ? 10 : 0; // 감량: 본운동 10분 더
  return RoutinePlan(freq == 0 ? '유산소 기본' : '유산소 ${use.length}가지', [
    for (final d in use)
      RoutineDay(
        d.title,
        [
          const RoutineMove('준비 걷기', '5분', BodyPart.cardio, id: 'walking'),
          RoutineMove(d.main, '${d.minutes + extra}분', BodyPart.cardio, id: d.main.contains('걷기') && !d.main.contains('빠르게') ? 'walking' : 'running'),
          if (goal == goalNames[0]) const RoutineMove('맨몸 스쿼트', '3세트 × 10회', BodyPart.legs, id: 'bw-squat'),
          const RoutineMove('마무리 걷기', '5분', BodyPart.cardio, id: 'walking'),
        ],
        d.minutes + extra + 10 + (goal == goalNames[0] ? 3 * _minutesPerSet : 0),
      ),
  ]);
}

/// '근육량 증가 · 주 3–4회 · 웨이트 트레이닝'
String routineBasis({required String goal, int? freq, int? interest}) =>
    [goal, obSteps[1].opts[freq ?? defaultFreq].title, obSteps[2].opts[interest ?? defaultInterest].title].join(' · ');

/// 운동 기록에 남길 수 있는 종목. [bodyweight]면 무게 없이 횟수만 기록한다.
class LogExercise {
  final String id, name, part;
  final bool bodyweight;

  /// 유산소: 한 줄이 한 번의 운동 — 시간(분)은 [SetLog.reps], 거리(km, 선택)는 [SetLog.kg]에 담는다.
  /// 볼륨·최고 기록·신기록에는 넣지 않는다.
  final bool cardio;
  const LogExercise(this.id, this.name, this.part, {this.bodyweight = false, this.cardio = false});
}

const cardioPart = '유산소';

/// 기본 유산소 종목 (id는 저장 키 — 바꾸지 않는다). 루틴의 달리기·걷기는 running·walking으로 이어진다.
const _cardio = [
  (id: 'running', name: '달리기'),
  (id: 'walking', name: '걷기'),
  (id: 'treadmill', name: '러닝머신'),
  (id: 'indoor-bike', name: '실내 사이클'),
  (id: 'elliptical', name: '일립티컬'),
  (id: 'rowing-machine', name: '로잉머신'),
  (id: 'stair-climber', name: '천국의 계단'),
];

const defaultLogExercise = 'lat-pulldown';

/// 웨이트(루틴의 운동 + 기구 데이터에 더 있는 운동) → 맨몸 순서
final List<LogExercise> logExercises = () {
  final weight = [
    for (final e in _weight.entries)
      for (final p in e.value) LogExercise(p.id, p.name, e.key.label),
  ];
  final ids = {for (final e in weight) e.id};
  return [
    ...weight,
    // 여러 기구 중 하나로 하는 묶음 운동(등 당기기)은 종목이 아니므로 뺀다
    // 종목 ID는 저장 키라 앱에 넣은 데이터로만 만든다 (서버 판이 바뀌어도 그대로)
    for (final e in Catalog.bundledCatalog.exercises)
      if (e.needs.length == 1 && !ids.contains(e.id)) LogExercise(e.id, e.name, e.part),
    for (final e in _home.entries)
      for (final p in e.value) LogExercise(p.id, p.name, e.key.label, bodyweight: true),
    for (final c in _cardio) LogExercise(c.id, c.name, cardioPart, cardio: true),
  ];
}();

/// 회원이 직접 만든 종목 (AppState가 저장·복원하며 채운다)
final List<LogExercise> customLogExercises = [];

/// 기본 종목 + 직접 만든 종목
List<LogExercise> get allLogExercises => [...logExercises, ...customLogExercises];

bool isLogExercise(Object? id) => allLogExercises.any((e) => e.id == id);

LogExercise logExerciseById(String id) =>
    allLogExercises.firstWhere((e) => e.id == id, orElse: () => logExercises.firstWhere((e) => e.id == defaultLogExercise));

/// 직접 만드는 종목의 부위 (근육 밸런스는 복근·기타를 세지 않는다)
const customParts = ['가슴', '등', '하체', '어깨', '이두', '삼두', '복근', '기타'];
const customNameMax = 20;
final customIdPattern = RegExp(r'^custom-\d+$');

String _nameKey(String s) => s.replaceAll(RegExp(r'\s'), '').toLowerCase();

/// 종목 이름 검사. 문제가 없으면 null, 있으면 안내 문구.
String? customNameError(String name) {
  final n = name.trim();
  if (n.isEmpty) return '종목 이름을 적어 주세요';
  if (n.length > customNameMax) return '이름은 $customNameMax자까지 쓸 수 있어요';
  if (allLogExercises.any((e) => _nameKey(e.name) == _nameKey(n))) return '이미 있는 종목이에요';
  return null;
}
