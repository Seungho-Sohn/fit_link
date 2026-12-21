// 기준 데이터(헬스장 · 기구 · 보유 기구 · 운동)의 "지금 쓰는 판".
//
// 기본값은 앱에 넣은 CSV(gym_data.dart, 버전 0). 서버(GET /catalog, N4)의 판이 더 새로우면
// [Catalog.fromServer]로 바꿔 [Catalog.current]에 두고, 기기에 저장해 다음 실행에도 쓴다.
// 앱 코드는 지금처럼 [gyms] · [gearCatalog] · [gymGear] · [exercises]를 쓰면 된다 (여기의 getter).
//
// 앱 안 저장(제보·운영자 등록·내 헬스장)은 아직 헬스장 *이름*을 키로 쓰고, 서버는 고정 ID를 쓴다.
// 관리자가 이름을 바꾸면 [renamedGyms]로 옛 이름 → 새 이름을 알려 AppState가 키를 옮긴다.
import 'package:latlong2/latlong.dart';

import 'equipment.dart';
import 'gym_data.dart' as bundled;
import 'mock_data.dart';

class Catalog {
  /// 서버의 기준 데이터 버전 (앱에 넣은 CSV = 0)
  final int version;
  final List<GearModel> gear;
  final List<Gym> gyms;

  /// 헬스장별 보유 기구 — 키는 [Gym.name]
  final Map<String, List<String>> gymGear;
  final List<Exercise> exercises;

  /// 승인된 운영자가 보유 기구를 등록한 헬스장 이름 (N7-2) — [gymGear]가 운영자 목록이고, 다른 회원 제보로 빼지 않는다
  final Set<String> operatorGyms;

  const Catalog({required this.version, required this.gear, required this.gyms, required this.gymGear, required this.exercises, this.operatorGyms = const {}});

  static const bundledCatalog = Catalog(version: 0, gear: bundled.gearCatalog, gyms: bundled.gyms, gymGear: bundled.gymGear, exercises: bundled.exercises);

  /// 지금 쓰는 판
  static Catalog current = bundledCatalog;

  /// 서버 응답(server/src/catalog.ts loadCatalog) → 앱 데이터. 형식이 틀리면 FormatException.
  /// 앱이 모르는 기구 종류·구동 방식(새 앱에서 추가된 것)은 그 기구·운동만 건너뛴다.
  /// 헬스장 순서는 [order]의 순서를 지키고(거리 같을 때의 순서), 새 헬스장은 뒤에 붙인다.
  factory Catalog.fromServer(Map<String, dynamic> j, {List<Gym> order = const []}) {
    final version = j['version'];
    if (version is! int || version < 1) throw const FormatException('version');
    GearCategory? category(Object? v) => GearCategory.values.where((c) => c.label == v).firstOrNull;
    DriveType? drive(Object? v) => DriveType.values.where((c) => c.label == v).firstOrNull;
    String str(Map m, String k) => m[k] is String ? m[k] as String : throw FormatException(k);
    double num_(Map m, String k, [double? fallback]) => m[k] is num ? (m[k] as num).toDouble() : fallback ?? (throw FormatException(k));

    final gear = <GearModel>[
      for (final g in j['gear'] as List)
        if ((category(g['category']), drive(g['drive'])) case (final GearCategory c, final DriveType d))
          GearModel(str(g, 'id'), str(g, 'brand'), str(g, 'line'), str(g, 'nameKo'), str(g, 'nameEn'), c, d, str(g, 'target')),
    ];
    final gearIds = {for (final g in gear) g.id};

    final list = <Gym>[
      for (final g in j['gyms'] as List)
        Gym(str(g, 'name'), num_(g, 'area', 0).round(), LatLng(num_(g, 'lat'), num_(g, 'lng')),
            rating: num_(g, 'rating', 0), hours: str(g, 'hours'), perk: str(g, 'perk'), chain: str(g, 'chain'), id: str(g, 'id')),
    ];
    if (list.isEmpty) throw const FormatException('gyms');
    final rank = {for (final (i, g) in order.indexed) g.id: i};
    final sorted = [
      for (final (i, g) in list.indexed) (g: g, key: rank[g.id] ?? order.length + i),
    ]..sort((a, b) => a.key.compareTo(b.key));
    final gyms = [for (final x in sorted) x.g];
    if (gyms.map((g) => g.name).toSet().length != gyms.length) throw const FormatException('duplicate gym name');

    final owned = j['gymGear'] as Map<String, dynamic>;
    final gymGear = <String, List<String>>{
      for (final g in gyms) g.name: [for (final id in (owned[g.id] as List? ?? const [])) if (gearIds.contains(id)) id as String],
    };

    final exercises = <Exercise>[
      for (final e in j['exercises'] as List)
        if ([for (final n in e['needs'] as List) category(n)] case final needs when needs.isNotEmpty && !needs.contains(null))
          Exercise(str(e, 'id'), str(e, 'name'), str(e, 'part'), [for (final n in needs) n!]),
    ];
    final operated = {for (final id in j['operatorGyms'] as List? ?? const []) id}; // 2.22.0 서버부터 (없으면 빈 목록)
    final operatorGyms = {for (final g in gyms) if (operated.contains(g.id)) g.name};
    return Catalog(version: version, gear: gear, gyms: gyms, gymGear: gymGear, exercises: exercises, operatorGyms: operatorGyms);
  }
}

/// 같은 고정 ID인데 이름이 바뀐 헬스장: 옛 이름 → 새 이름
Map<String, String> renamedGyms(Catalog from, Catalog to) {
  final now = {for (final g in to.gyms) g.id: g.name};
  return {
    for (final g in from.gyms)
      if (now[g.id] case final String name when name != g.name) g.name: name,
  };
}

/// 기구 카탈로그 (브랜드 · 제품 라인 · 모델) — 지금 쓰는 판
List<GearModel> get gearCatalog => Catalog.current.gear;

/// 헬스장 — 지금 쓰는 판
List<Gym> get gyms => Catalog.current.gyms;

/// 헬스장별 보유 기구. 키는 [Gym.name] — 지금 쓰는 판
Map<String, List<String>> get gymGear => Catalog.current.gymGear;

/// 운동과 필요한 기구 종류 — 지금 쓰는 판
List<Exercise> get exercises => Catalog.current.exercises;
