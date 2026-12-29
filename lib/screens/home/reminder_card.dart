import 'package:flutter/material.dart';
import '../../data/reminders.dart';
import '../../services/notifications.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/common.dart';

AppState get _s => AppState.I;

/* ================= 스마트 리마인더 — 운동·물 알림 (F-HOME-9) ================= */
class ReminderCard extends StatelessWidget {
  const ReminderCard({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: _s, builder: (context, _) => _build(context));

  Widget _build(BuildContext context) {
    final r = _s.reminders, now = _s.now();
    final next = nextReminder(r, now);
    final plan = _s.routine;
    final String line;
    if (!r.any) {
      line = '알림이 꺼져 있어요. 운동 요일과 시간을 정하면 그 시간에 알려 드려요.';
    } else {
      final parts = [
        if (r.workout) '${daysLabel(r.days)} ${timeLabel(r.hour, r.minute)} 운동',
        if (r.water) '물 하루 ${waterHours.length}번',
      ];
      final what = next!.slot.weekday == null ? '물 알림' : '운동 알림 · ${plan.days[plan.dayIndex(next.at)].title} 루틴 차례';
      line = '${parts.join(' · ')} 알림이 켜져 있어요.\n다음: ${whenLabel(next.at, now)} $what';
    }
    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.fromLTRB(15, 13, 15, 6),
      decoration: BoxDecoration(color: C.live.op(.06), border: const Border(left: BorderSide(color: C.gold, width: 2))),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(r.any ? '⏰' : '🔕', style: const TextStyle(fontSize: 16)),
        const SizedBox(width: 11),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('SMART REMINDER', style: F.serif(size: 11.5, color: C.live, ls: .12, w: FontWeight.w500)),
            const SizedBox(height: 5),
            Text(line, style: F.inter(size: 11.5, w: FontWeight.w300, h: 1.5)),
            TapArea(
              label: '알림 설정',
              minSize: 36,
              alignment: Alignment.centerLeft,
              onTap: () => editReminders(context),
              child: Text(r.any ? '알림 바꾸기 ›' : '알림 켜기 ›', style: F.inter(size: 10.5, color: C.goldBright)),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// 알림 설정 시트 (홈 리마인더 · 마이 "알림 설정")
void editReminders(BuildContext context) {
  final saved = _s.reminders;
  // 처음 켜는 사람은 온보딩 운동 빈도에 맞춘 요일로 시작
  var r = saved.any ? saved : saved.copyWith(days: defaultReminderDays(_s.freq));
  String? error;

  Widget toggle(String label, bool on, ValueChanged<bool> set) => Semantics(
        label: label,
        toggled: on,
        child: Row(children: [
          Expanded(child: Text(label, style: F.inter(size: 13))),
          Switch(value: on, onChanged: set, activeThumbColor: C.ink, activeTrackColor: C.gold),
        ]),
      );

  showGoldSheet<void>(
    context,
    title: '알림 설정',
    body: (ctx, setS) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (!reminderScheduler.supported)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text('웹 데모에서는 알림이 오지 않아요 — 휴대폰 앱에서 동작해요.', style: F.inter(size: 11, color: C.goldBright, h: 1.5)),
        ),
      toggle('운동 알림', r.workout, (v) => setS(() {
            r = r.copyWith(workout: v);
            error = null;
          })),
      if (r.workout) ...[
        const SizedBox(height: 6),
        Wrap(runSpacing: 4, children: [
          for (var d = 1; d <= 7; d++)
            TapArea(
              label: '${weekdayNames[d - 1]}요일',
              selected: r.days.contains(d),
              minSize: 36,
              onTap: () => setS(() {
                final days = {...r.days};
                days.contains(d) ? days.remove(d) : days.add(d);
                r = r.copyWith(days: days);
                error = null;
              }),
              child: IgnorePointer(child: SelChip(weekdayNames[d - 1], on: r.days.contains(d), onTap: () {})),
            ),
        ]),
        Row(children: [
          Text('시간', style: F.inter(size: 12, color: C.textDim)),
          const SizedBox(width: 12),
          TapArea(
            label: '운동 알림 시간 ${timeLabel(r.hour, r.minute)} 바꾸기',
            minSize: 36,
            onTap: () async {
              final t = await showTimePicker(context: ctx, initialTime: TimeOfDay(hour: r.hour, minute: r.minute), helpText: '운동 알림 시간');
              if (t != null) setS(() => r = r.copyWith(hour: t.hour, minute: t.minute));
            },
            child: Text('${timeLabel(r.hour, r.minute)} ›', style: F.serif(size: 16, w: FontWeight.w600, color: C.goldBright)),
          ),
        ]),
      ],
      const SizedBox(height: 10),
      toggle('물 알림', r.water, (v) => setS(() => r = r.copyWith(water: v))),
      Text('매일 ${waterHours.map((h) => '$h시').join('·')}', style: F.inter(size: 10.5, color: C.textFaint)),
      const SizedBox(height: 10),
      Text('알림은 휴대폰 안에서 예약돼요. 몇 분 늦게 올 수 있어요.', style: F.inter(size: 10, color: C.textFaint, h: 1.5)),
      if (error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(error!, style: F.inter(size: 11, color: C.cHigh))),
    ]),
    foot: (ctx, setS) => GoldButton('저장', onTap: () async {
      if (r.workout && r.days.isEmpty) {
        setS(() => error = '운동 알림을 받을 요일을 하나 이상 골라 주세요');
        return;
      }
      if (r.any && reminderScheduler.supported && !await reminderScheduler.requestPermission()) {
        setS(() => error = '알림 권한이 꺼져 있어요. 휴대폰 설정 → 애플리케이션 → 짐파인드 → 알림에서 켜 주세요');
        return;
      }
      try {
        await reminderScheduler.apply(r);
      } catch (_) {
        setS(() => error = '알림을 예약하지 못했어요. 잠시 후 다시 시도해 주세요');
        return;
      }
      _s.setReminders(r);
      if (ctx.mounted) Navigator.pop(ctx);
      final next = nextReminder(r, _s.now());
      _s.toast(next == null ? '알림을 껐어요' : '알림을 저장했어요 · 다음 ${whenLabel(next.at, _s.now())}');
    }),
  );
}
