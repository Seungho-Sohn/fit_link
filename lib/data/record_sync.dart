// 기록 서버 보관 (N5, D-031) — 기기 저장 JSON(AppState.toJson)을 서버의 (종류, 키) 줄로 나누고 다시 합친다.
// 날짜별로 나눠서 바뀐 날만 올리고 받는다. 같은 날을 두 기기에서 고치면 나중에 올린 쪽 (아직 안 올린 이 기기의 변경이 이김).
// 서버에 두지 않는 것: 눈바디 사진, 기구 제보(따로 공유), 글·댓글, 알림 설정, 기기 전용 값.
import 'dart:convert';

/// 한 줄로 보관하는 설정 (profile|main)
const profileKeys = ['goal', 'freq', 'interest', 'program', 'programStart', 'kcalGoal', 'customExercises', 'challenges'];

/// 날짜별 기록: 서버 종류 → 기기 저장 키
const dayKinds = {'water': 'water', 'body': 'body', 'meal': 'meals'};

/// "kind|key" → data
Map<String, Object?> splitRecords(Map<String, Object?> state) {
  final out = <String, Object?>{};
  final byDay = <String, Map<String, Object?>>{};
  for (final e in (state['workouts'] as Map? ?? const {}).entries) {
    for (final d in (e.value as Map).entries) {
      byDay.putIfAbsent(d.key as String, () => {})[e.key as String] = d.value;
    }
  }
  for (final e in byDay.entries) {
    out['workout|${e.key}'] = e.value;
  }
  for (final k in dayKinds.entries) {
    for (final e in (state[k.value] as Map? ?? const {}).entries) {
      out['${k.key}|${e.key}'] = e.value;
    }
  }
  out['profile|main'] = {for (final k in profileKeys) if (state[k] != null) k: state[k]};
  return out;
}

/// [state]의 기록 부분을 [records]로 바꾼 새 저장 JSON (나머지는 그대로)
Map<String, Object?> applyRecords(Map<String, Object?> state, Map<String, Object?> records) {
  final out = Map<String, Object?>.of(state);
  final workouts = <String, Map<String, Object?>>{};
  final days = {for (final k in dayKinds.values) k: <String, Object?>{}};
  for (final e in records.entries) {
    final i = e.key.indexOf('|');
    final kind = e.key.substring(0, i), key = e.key.substring(i + 1);
    if (kind == 'workout' && e.value is Map) {
      for (final x in (e.value as Map).entries) {
        workouts.putIfAbsent(x.key as String, () => {})[key] = x.value;
      }
    } else if (dayKinds[kind] case final String k) {
      days[k]![key] = e.value;
    }
  }
  out['workouts'] = workouts;
  out.addAll(days);
  final profile = records['profile|main'];
  for (final k in profileKeys) {
    out.remove(k);
    if (profile is Map && profile[k] != null) out[k] = profile[k];
  }
  // 예전 저장본과 같은 기본값 (없으면 _restore가 기본값을 쓰는 키들)
  out['challenges'] ??= const [];
  out['customExercises'] ??= const [];
  out['goal'] ??= state['goal'];
  return out;
}

/// 키 순서와 상관없는 JSON (서버 jsonb는 키 순서를 바꾼다)
String canonicalJson(Object? v) {
  Object? norm(Object? x) => switch (x) {
        final Map m => {for (final k in (m.keys.map((k) => '$k').toList()..sort())) k: norm(m[k])},
        final List l => [for (final y in l) norm(y)],
        _ => x,
      };
  return jsonEncode(norm(v));
}

/// 짧은 지문 (FNV-1a 32비트 두 번 — 웹에서도 같은 값)
String fingerprint(Object? v) {
  final s = canonicalJson(v);
  int fnv(int seed) {
    var h = seed;
    for (final c in s.codeUnits) {
      h ^= c;
      h = (h * 0x01000193) & 0xffffffff;
    }
    return h;
  }

  return '${fnv(0x811c9dc5).toRadixString(16)}${fnv(0x01000193 ^ 0x5bd1e995).toRadixString(16)}-${s.length}';
}

/// 받은 줄을 기기 기록에 반영할지 — 마지막 동기화 뒤로 이 기기에서 안 바뀌었으면 받은 것으로
/// (바뀌었으면 이 기기 것을 다시 올린다)
({Map<String, Object?> local, Map<String, String> base, bool changed}) mergeRemote(
  Map<String, Object?> local,
  Map<String, String> base,
  Iterable<({String kind, String key, Object? data})> remote,
) {
  final l = Map<String, Object?>.of(local), b = Map<String, String>.of(base);
  var changed = false;
  for (final r in remote) {
    final k = '${r.kind}|${r.key}';
    final mine = l.containsKey(k) ? fingerprint(l[k]) : null;
    if (mine == b[k]) {
      if (r.data == null) {
        if (l.containsKey(k)) {
          l.remove(k);
          changed = true;
        }
        b.remove(k);
      } else {
        final f = fingerprint(r.data);
        if (f != mine) changed = true;
        l[k] = r.data;
        b[k] = f;
      }
    } else if (r.data != null && mine == fingerprint(r.data)) {
      b[k] = mine!; // 내용이 같음
    }
  }
  return (local: l, base: b, changed: changed);
}

/// 올릴 줄 (바뀐 것 + 지운 것은 data null)
List<({String kind, String key, Object? data})> pendingUploads(Map<String, Object?> local, Map<String, String> base) {
  ({String kind, String key, Object? data}) row(String k, Object? data) {
    final i = k.indexOf('|');
    return (kind: k.substring(0, i), key: k.substring(i + 1), data: data);
  }

  return [
    for (final e in local.entries)
      if (fingerprint(e.value) != base[e.key]) row(e.key, e.value),
    for (final k in base.keys)
      if (!local.containsKey(k)) row(k, null),
  ];
}
