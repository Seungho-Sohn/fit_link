// CSV 4종 → 서버 /admin/catalog/import 형식 — 검사는 앱과 같은 규칙(package:fit_link/data/gym_data_csv.dart)
import 'package:fit_link/data/gym_data_csv.dart';

import 'api.dart';

/// 파일 이름 → 내용 에서 4종을 찾아 검사. 빠진 파일·검사 오류는 errors로.
({Json? body, List<String> errors}) csvToImport(Map<String, String> files) {
  String? find(String name) {
    for (final e in files.entries) {
      if (e.key.toLowerCase().endsWith(name)) return e.value;
    }
    return null;
  }

  final names = [catalogFile, gymsFile, gymGearFile, exercisesFile];
  final missing = [
    for (final n in names)
      if (find(n) == null) n,
  ];
  if (missing.isNotEmpty) return (body: null, errors: ['파일이 없어요: ${missing.join(', ')} — 4개를 함께 골라 주세요.']);
  final r = importGymData(catalog: find(catalogFile)!, gyms: find(gymsFile)!, gymGear: find(gymGearFile)!, exercises: find(exercisesFile)!);
  if (r.errors.isNotEmpty || r.data == null) return (body: null, errors: r.errors);
  final d = r.data!;
  final idByName = {for (final g in d.gyms) g.name: g.id};
  return (
    body: {
      'gear': [
        for (final g in d.catalog) {'id': g.id, 'brand': g.brand, 'line': g.line, 'nameKo': g.nameKo, 'nameEn': g.nameEn, 'category': g.category.label, 'drive': g.drive.label, 'target': g.target},
      ],
      'gyms': [
        for (final g in d.gyms) {'id': g.id, 'name': g.name, 'lat': g.lat, 'lng': g.lng, 'area': g.area, 'rating': g.rating, 'hours': g.hours, 'perk': g.perk, 'chain': g.chain},
      ],
      'exercises': [
        for (final e in d.exercises)
          {
            'id': e.id,
            'name': e.name,
            'part': e.part,
            'needs': [for (final n in e.needs) n.label],
          },
      ],
      'gymGear': {for (final e in d.gymGear.entries) idByName[e.key]!: e.value},
    },
    errors: const <String>[],
  );
}
