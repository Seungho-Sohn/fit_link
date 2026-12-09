// 헬스장 · 기구 · 운동 (기준 데이터) — 고치면 버전이 올라가고 앱이 새로 받아 감(N4부터)
import 'package:fit_link/data/equipment.dart' show DriveType, GearCategory;
import 'package:flutter/material.dart';

import '../api.dart';
import '../session.dart';
import '../widgets.dart';

final _idPattern = RegExp(r'^[a-z0-9][a-z0-9-]{0,63}$');

class CatalogScreen extends StatelessWidget {
  const CatalogScreen({super.key, required this.session});
  final Session session;

  @override
  Widget build(BuildContext context) => Loader<Json>(
    load: () => session.call((api) => api.get('/admin/catalog')),
    builder: (context, cat, reload) {
      final gyms = (cat['gyms'] as List).cast<Json>();
      final gear = (cat['gear'] as List).cast<Json>();
      final exercises = (cat['exercises'] as List).cast<Json>();
      final owned = (cat['gymGear'] as Map).map((k, v) => MapEntry(k as String, (v as List).cast<String>()));
      final edit = session.me!.canEdit;
      Future<void> remove(String path, String what, String warning) async {
        final reason = await askReason(context, title: '$what 지우기', warning: warning, action: '지우기');
        if (reason == null || !context.mounted) return;
        if (await runAction(context, () => session.call((api) => api.delete(path, {'reason': reason})), done: '지웠어요')) reload();
      }

      return DefaultTabController(
        length: 3,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PageHeader(
              '헬스장 · 기구',
              subtitle: '기준 데이터 버전 ${cat['version']} — 고치면 버전이 올라가요',
              actions: [IconButton(onPressed: reload, icon: const Icon(Icons.refresh), tooltip: '새로고침')],
            ),
            TabBar(
              tabs: [
                Tab(text: '헬스장 ${gyms.length}'),
                Tab(text: '기구 ${gear.length}'),
                Tab(text: '운동 ${exercises.length}'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _List(
                    addLabel: edit ? '헬스장 추가' : null,
                    onAdd: () async => (await _editGym(context, session, null, gear, const [])) ? reload() : null,
                    items: [
                      for (final g in gyms)
                        ListTile(
                          title: Text('${g['name']}  ·  ${g['id']}'),
                          subtitle: Text('${g['chain'] == '' ? '단독' : g['chain']} · ${g['hours']} · 기구 ${owned[g['id']]?.length ?? 0}개 · (${g['lat']}, ${g['lng']})'),
                          onTap: edit ? () async => (await _editGym(context, session, g, gear, owned[g['id']] ?? const [])) ? reload() : null : null,
                          trailing: edit
                              ? IconButton(
                                  icon: const Icon(Icons.delete_outline),
                                  tooltip: '지우기',
                                  onPressed: () => remove('/admin/gyms/${g['id']}', '헬스장 "${g['name']}"', '이 헬스장의 보유 기구와 회원 제보도 함께 지워져요.'),
                                )
                              : null,
                        ),
                    ],
                  ),
                  _List(
                    addLabel: edit ? '기구 추가' : null,
                    onAdd: () async => (await _editGear(context, session, null)) ? reload() : null,
                    items: [
                      for (final g in gear)
                        ListTile(
                          title: Text('${g['nameKo']} (${g['brand']} ${g['line']})'),
                          subtitle: Text('${g['id']} · ${g['category']} · ${g['drive']} · ${g['target']}'),
                          onTap: edit ? () async => (await _editGear(context, session, g)) ? reload() : null : null,
                          trailing: edit
                              ? IconButton(
                                  icon: const Icon(Icons.delete_outline),
                                  tooltip: '지우기',
                                  onPressed: () => remove('/admin/gear/${g['id']}', '기구 "${g['nameKo']}"', '모든 헬스장의 보유 목록과 이 기구의 제보도 함께 지워져요.'),
                                )
                              : null,
                        ),
                    ],
                  ),
                  _List(
                    addLabel: edit ? '운동 추가' : null,
                    onAdd: () async => (await _editExercise(context, session, null)) ? reload() : null,
                    items: [
                      for (final e in exercises)
                        ListTile(
                          title: Text('${e['name']}  ·  ${e['id']}'),
                          subtitle: Text('${e['part']} · 필요 기구: ${(e['needs'] as List).join(' / ')}'),
                          onTap: edit ? () async => (await _editExercise(context, session, e)) ? reload() : null : null,
                          trailing: edit
                              ? IconButton(icon: const Icon(Icons.delete_outline), tooltip: '지우기', onPressed: () => remove('/admin/exercises/${e['id']}', '운동 "${e['name']}"', '"오늘 할 운동으로 찾기"에서 빠져요.'))
                              : null,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _List extends StatelessWidget {
  const _List({required this.items, this.addLabel, this.onAdd});
  final List<Widget> items;
  final String? addLabel;
  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      if (addLabel != null)
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.tonalIcon(onPressed: onAdd, icon: const Icon(Icons.add), label: Text(addLabel!)),
        ),
      const SizedBox(height: 8),
      if (items.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Text('아직 없어요. CSV 가져오기로 한 번에 넣을 수 있어요.')),
      ...items,
    ],
  );
}

/// 저장 대화상자 공통 — 저장 성공이면 true
Future<bool> _dialog(BuildContext context, String title, List<Widget> Function(StateSetter set) fields, Future<void> Function() save, List<TextEditingController> controllers) async {
  String? error;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => Disposer(
      controllers,
      child: StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(title),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ...fields(set),
                  if (error != null) Text(error!, style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('취소')),
            FilledButton(
              onPressed: () async {
                try {
                  await save();
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } on ApiException catch (e) {
                  set(() => error = e.message);
                } on FormatException catch (e) {
                  set(() => error = e.message);
                }
              },
              child: const Text('저장'),
            ),
          ],
        ),
      ),
    ),
  );
  return ok == true;
}

String _checkedId(TextEditingController c, String what) {
  final id = c.text.trim();
  if (!_idPattern.hasMatch(id)) throw FormatException('$what은(는) 영문 소문자·숫자·-만 쓸 수 있어요 (예: steelfit-gangnam).');
  return id;
}

num? _num(TextEditingController c, String what, {bool optional = false}) {
  final t = c.text.trim();
  if (t.isEmpty && optional) return null;
  final v = num.tryParse(t);
  if (v == null) throw FormatException('$what을(를) 숫자로 적어 주세요.');
  return v;
}

Future<bool> _editGym(BuildContext context, Session session, Json? g, List<Json> gear, List<String> owned) {
  String s(String k) => g == null ? '' : '${g[k] ?? ''}';
  final id = TextEditingController(text: s('id')), name = TextEditingController(text: s('name')), lat = TextEditingController(text: s('lat')), lng = TextEditingController(text: s('lng'));
  final area = TextEditingController(text: s('area')), rating = TextEditingController(text: s('rating')), hours = TextEditingController(text: s('hours'));
  final perk = TextEditingController(text: s('perk')), chain = TextEditingController(text: s('chain'));
  final picked = {...owned};
  return _dialog(
    context,
    g == null ? '헬스장 추가' : '헬스장 고치기',
    (set) => [
      Field(id, '헬스장ID (고정 — 한 번 정하면 바꾸지 않기)', hint: 'steelfit-gangnam', enabled: g == null),
      Field(name, '이름'),
      Row(
        children: [
          Expanded(child: Field(lat, '위도 (33~39)', number: true)),
          const SizedBox(width: 8),
          Expanded(child: Field(lng, '경도 (124~132)', number: true)),
        ],
      ),
      Row(
        children: [
          Expanded(child: Field(area, '면적(평)', number: true)),
          const SizedBox(width: 8),
          Expanded(child: Field(rating, '평점 (0~5)', number: true)),
        ],
      ),
      Field(hours, '운영시간', hint: '24시간 또는 06:00–24:00'),
      Field(perk, '대표편의'),
      Field(chain, '체인 (단독이면 비움)'),
      Text('보유 기구 ${picked.length}개', style: Theme.of(context).textTheme.labelLarge),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final x in gear)
            FilterChip(label: Text('${x['nameKo']} (${x['brand']})'), selected: picked.contains(x['id']), onSelected: (on) => set(() => on ? picked.add(x['id'] as String) : picked.remove(x['id']))),
        ],
      ),
      const SizedBox(height: 12),
    ],
    () async {
      final gymId = _checkedId(id, '헬스장ID');
      final body = {
        'name': name.text.trim(),
        'lat': _num(lat, '위도'),
        'lng': _num(lng, '경도'),
        'area': _num(area, '면적', optional: true),
        'rating': _num(rating, '평점', optional: true),
        'hours': hours.text.trim(),
        'perk': perk.text.trim(),
        'chain': chain.text.trim(),
        'gear': picked.toList()..sort(),
      };
      await session.call((api) => api.put('/admin/gyms/$gymId', body));
    },
    [id, name, lat, lng, area, rating, hours, perk, chain],
  );
}

Future<bool> _editGear(BuildContext context, Session session, Json? g) {
  String s(String k) => g == null ? '' : '${g[k] ?? ''}';
  final id = TextEditingController(text: s('id')), brand = TextEditingController(text: s('brand')), line = TextEditingController(text: s('line'));
  final nameKo = TextEditingController(text: s('nameKo')), nameEn = TextEditingController(text: s('nameEn')), target = TextEditingController(text: s('target'));
  // 종류·구동방식은 앱이 아는 값만 (lib/data/equipment.dart)
  var category = GearCategory.values.map((c) => c.label).contains(s('category')) ? s('category') : GearCategory.values.first.label;
  var drive = DriveType.values.map((d) => d.label).contains(s('drive')) ? s('drive') : DriveType.values.first.label;
  return _dialog(
    context,
    g == null ? '기구 추가' : '기구 고치기',
    (set) => [
      Field(id, '기구ID (고정)', hint: 'hs-pl-pulldown', enabled: g == null),
      Row(
        children: [
          Expanded(child: Field(brand, '브랜드')),
          const SizedBox(width: 8),
          Expanded(child: Field(line, '제품라인')),
        ],
      ),
      Row(
        children: [
          Expanded(child: Field(nameKo, '이름(한글)')),
          const SizedBox(width: 8),
          Expanded(child: Field(nameEn, '이름(영문)')),
        ],
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: DropdownButtonFormField<String>(
          initialValue: category,
          decoration: const InputDecoration(labelText: '종류', border: OutlineInputBorder(), isDense: true),
          items: [for (final c in GearCategory.values) DropdownMenuItem(value: c.label, child: Text(c.label))],
          onChanged: (v) => set(() => category = v!),
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: DropdownButtonFormField<String>(
          initialValue: drive,
          decoration: const InputDecoration(labelText: '구동방식', border: OutlineInputBorder(), isDense: true),
          items: [for (final d in DriveType.values) DropdownMenuItem(value: d.label, child: Text(d.label))],
          onChanged: (v) => set(() => drive = v!),
        ),
      ),
      Field(target, '타겟부위'),
    ],
    () async {
      final gearId = _checkedId(id, '기구ID');
      await session.call(
        (api) => api.put('/admin/gear/$gearId', {
          'brand': brand.text.trim(),
          'line': line.text.trim(),
          'nameKo': nameKo.text.trim(),
          'nameEn': nameEn.text.trim(),
          'category': category,
          'drive': drive,
          'target': target.text.trim(),
        }),
      );
    },
    [id, brand, line, nameKo, nameEn, target],
  );
}

Future<bool> _editExercise(BuildContext context, Session session, Json? e) {
  String s(String k) => e == null ? '' : '${e[k] ?? ''}';
  final id = TextEditingController(text: s('id')), name = TextEditingController(text: s('name')), part = TextEditingController(text: s('part'));
  final needs = <String>{...((e?['needs'] as List?)?.cast<String>() ?? const <String>[])};
  return _dialog(
    context,
    e == null ? '운동 추가' : '운동 고치기',
    (set) => [
      Field(id, '운동ID (고정)', hint: 'lat-pulldown', enabled: e == null),
      Field(name, '운동'),
      Field(part, '부위', hint: '등 · 가슴 · 하체 …'),
      Text('필요한 기구 종류 (하나만 있어도 돼요)', style: Theme.of(context).textTheme.labelLarge),
      Wrap(
        spacing: 6,
        children: [
          for (final c in GearCategory.values) FilterChip(label: Text(c.label), selected: needs.contains(c.label), onSelected: (on) => set(() => on ? needs.add(c.label) : needs.remove(c.label))),
        ],
      ),
      const SizedBox(height: 12),
    ],
    () async {
      final exId = _checkedId(id, '운동ID');
      if (needs.isEmpty) throw const FormatException('필요한 기구 종류를 하나 이상 골라 주세요.');
      await session.call((api) => api.put('/admin/exercises/$exId', {'name': name.text.trim(), 'part': part.text.trim(), 'needs': needs.toList()}));
    },
    [id, name, part],
  );
}
