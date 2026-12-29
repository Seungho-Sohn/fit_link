import 'dart:convert';
import 'package:flutter/material.dart';
import '../data/app_config.dart' show appVersion;
import '../data/badges.dart';
import '../data/challenge.dart' show challengeGoal, ddayLabel;
import '../data/mock_data.dart' show comma;
import '../data/reminders.dart';
import '../services/backup.dart';
import 'home/reminder_card.dart';
import 'home/trainer_section.dart' show openMyPtRequests;
import 'community_screen.dart' show editNickname, openBlockedUsers, openCommunityPolicy;
import '../data/workout_stats.dart';
import 'package:url_launcher/url_launcher.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';

AppState get _s => AppState.I;

/* ================= 마이페이지 ================= */
class MyScreen extends StatelessWidget {
  const MyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    Widget menu(String k, String v, {VoidCallback? onTap, bool gold = false, Widget? kw}) => GestureDetector(
          onTap: onTap,
          child: Divided(
            padding: const EdgeInsets.symmetric(vertical: 15),
            child: Row(children: [
              Expanded(child: kw ?? Text(k, style: const TextStyle(fontFamily: 'Pretendard', fontSize: 15, color: C.ivory))),
              // 값: 영어·한글이 섞여도 한 글씨체로 보이게 Pretendard
              const SizedBox(width: 10),
              Flexible(child: Text(v, textAlign: TextAlign.right, style: TextStyle(fontFamily: 'Pretendard', fontSize: 13, fontWeight: FontWeight.w500, color: gold ? C.goldBright : C.textDim))),
            ]),
          ),
        );
    Widget badge(String ic, String l, bool earned) => Expanded(
          child: Semantics(
            label: '$l 배지, ${earned ? '획득' : '아직 못 얻음'}',
            excludeSemantics: true,
            child: Column(children: [
            Opacity(
              opacity: earned ? 1 : .32,
              child: Container(
                width: 52,
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(shape: BoxShape.circle, color: C.panel, border: Border.all(color: earned ? C.gold : C.hairline)),
                child: BadgeGlyph(ic, color: earned ? C.goldBright : C.gold),
              ),
            ),
            const SizedBox(height: 6),
            Text(l, textAlign: TextAlign.center, style: TextStyle(fontFamily: 'Pretendard', fontSize: 11, color: earned ? C.textDim : C.textFaint, height: 1.3)),
          ]),
          ),
        );
    final all = badges(_s.workoutLog, _s.now(), programDone: _s.programFinished, challenges: _s.challengesDone);
    final got = all.where((b) => b.earned).length;
    // 얻은 배지 먼저, 그다음 가장 가까운 배지
    final shown = [...all]..sort((a, b) {
        if (a.earned != b.earned) return a.earned ? -1 : 1;
        return (b.value / b.goal).compareTo(a.value / a.goal);
      });
    return ScreenFrame(
      // 2026-12-11: 작은 'MY' + '마이페이지' 대신 영어 세리프 대문자 제목 하나로 (자사몰 MY PAGE와 같은 방식, 한글 중복 제목 없음)
      header: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(22, 6, 22, 20),
        child: Semantics(
          header: true,
          label: '마이페이지',
          excludeSemantics: true,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('MY PAGE', style: F.serif(size: 30, w: FontWeight.w600, color: C.goldBright, ls: .12)),
            const SizedBox(height: 8),
            Container(width: 44, height: 1, color: C.goldDim),
          ]),
        ),
      ),
      children: [
        Divided(
          padding: const EdgeInsets.only(top: 4, bottom: 20),
          child: Row(children: [
            Container(
              width: 60,
              height: 60,
              alignment: Alignment.center,
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: C.gold)),
              child: Text('F', style: F.serif(size: 22, color: C.goldBright)),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('회원님', style: const TextStyle(fontFamily: 'Pretendard', fontSize: 17, fontWeight: FontWeight.w700, color: C.ivory)),
                const SizedBox(height: 3),
                Text(_streakLine(), style: const TextStyle(fontFamily: 'Pretendard', fontSize: 13, color: C.textDim)),
              ]),
            ),
          ]),
        ),
        // 2.18.0 시안 A: 회원이 아니면 프로필 바로 아래 카카오 로그인 (카카오 디자인 가이드 색 #FEE500, 검정 말풍선)
        if (!_s.member && _s.kakao.available) _kakaoCard(),
        SectHead('내 배지 · $got / ${all.length}', more: '전체 보기 ›', top: 18, onMore: () => _allBadges(context, all)),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [for (final b in shown.take(4)) badge(b.icon, b.name, b.earned)]),
        const SizedBox(height: 6),
        menu('참여 중 챌린지', switch (_s.challenge) { final c? when _s.challengeActive => '운동 ${c.done} / $challengeGoal회 · ${ddayLabel(c.daysLeft)} ›', _ => '없음 · 홈에서 참가 ›' }, onTap: () => _s.go(AppPage.home)),
        menu('찜한 헬스장', '스틸핏 강남 외 2'),
        menu('내가 찾은 기구', '4개 ›'),
        if (_s.pt.ready && _s.member)
          menu('내 PT 예약 요청', switch (_s.ptRequests.where((r) => r.status.open).length) { 0 => _s.ptRequests.isEmpty ? '없음 · 홈에서 요청 ›' : '진행 중 없음 ›', final n => '$n건 진행 중 ›' }, onTap: () => openMyPtRequests(context)),
        menu('식단 기록', _s.mealsToday.isEmpty ? '오늘 기록 없음 ›' : '오늘 ${comma(_s.mealTotalsToday.kcal)}kcal ›', onTap: () => _s.go(AppPage.cal)),
        menu('웨어러블 연동', '워치 연결됨 ›'),
        if (_s.member && _s.inbox.ready) menu('알림함', _s.unreadNotices > 0 ? '안 읽은 알림 ${_s.unreadNotices}개 ›' : '›', onTap: () => _s.go(AppPage.inbox)),
        if (_s.member && _s.push.supported)
          menu('푸시 알림', _s.pushOn ? 'PT·운영자·댓글 켜짐 ›' : '꺼짐 ›', onTap: () async {
            final on = !_s.pushOn;
            await _s.setPushOn(on);
            _s.toast(on ? '푸시 알림을 켰어요' : '푸시 알림을 껐어요 · 알림함에는 계속 쌓여요');
          }),
        menu('알림 설정', _s.reminders.any ? '${[if (_s.reminders.workout) '운동 ${daysLabel(_s.reminders.days)}', if (_s.reminders.water) '물'].join(' · ')} ›' : '꺼짐 ›', onTap: () => editReminders(context)),
        const SectHead('헬스장 운영자', top: 22),
        menu('헬스장 운영자 전용관', '보유 기구 · PT 예약 · 견적 ›', gold: true, onTap: () => _s.go(AppPage.b2b), kw: const Row(children: [Icon(Icons.storefront_outlined, size: 17, color: C.gold), SizedBox(width: 8), Flexible(child: Text('헬스장 운영자 전용관', style: TextStyle(fontFamily: 'Pretendard', fontSize: 15, color: C.ivory)))])),
        const SectHead('회원 · 기록 보관', top: 22),
        if (!_s.member) ...[
          if (!_s.kakao.available) menu('회원 로그인', '준비 중', onTap: _s.loginKakao),
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('로그인하지 않아도 모든 기능을 쓸 수 있어요. 로그인하고 "기록 서버 보관"에 동의하면 휴대폰을 바꿔도 운동·인바디·물·식단 기록이 이어져요.',
                style: F.inter(size: 10, color: C.textFaint, h: 1.55)),
          ),
        ] else ...[
          menu('카카오 계정', '로그인됨'),
          menu('커뮤니티 닉네임', _s.nickname == null ? '정하기 ›' : '${_s.nickname} ›', gold: _s.nickname == null, onTap: () => editNickname(context)),
          if (_s.community.ready) menu('차단한 회원', '›', onTap: () => openBlockedUsers(context)),
          menu('기록 서버 보관', _s.recordsConsent ? '켜짐 ›' : '꺼짐 · 켜기 ›', gold: !_s.recordsConsent, onTap: () => _consentSheet(context)),
          if (_s.recordsConsent)
            menu('지금 동기화', _s.syncing ? '동기화 중…' : _syncLabel(), onTap: _s.syncing ? null : () => _s.syncRecords(quiet: false)),
          menu('로그아웃', '›', onTap: () => _confirm(context, '로그아웃', '이 휴대폰의 기록은 그대로 남아요. 다시 로그인하면 서버의 기록이 이어져요.', '로그아웃', _s.logout)),
          menu('회원 탈퇴', '›', onTap: () => _confirm(context, '회원 탈퇴', '서버에 있는 내 회원 정보, 보관한 기록, 기구 제보, 커뮤니티 글·댓글을 모두 지워요. 되돌릴 수 없어요. 이 휴대폰의 기록은 그대로 남아요.', '탈퇴하기', _s.withdraw)),
        ],
        const SectHead('개인정보 · 데이터', top: 22),
        menu('개인정보 처리방침', '›', onTap: _openPrivacy),
        menu('커뮤니티 운영 정책', '›', onTap: openCommunityPolicy),
        menu('내 기구 제보 지우기', _s.myReportCount == 0 ? '없음' : '${_s.myReportCount}건 ›', onTap: () => _confirmDelete(context)),
        menu('내 기록 백업하기', '파일로 내보내기 ›', onTap: _exportBackup),
        menu('백업 불러오기', '파일 고르기 ›', onTap: () => _importBackup(context)),
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(
              _s.recordsConsent
                  ? '운동·인바디·물·식단 기록과 루틴 설정을 서버에 보관해요. 기구 제보는 다른 회원과 공유돼요. 눈바디 사진, 글·댓글은 이 기기에만 있어요.'
                  : '기구 제보("있어요/없어요")만 서버에 저장돼 다른 회원과 공유돼요. 운동·인바디 기록, 글·댓글 등 나머지는 이 기기에만 저장돼요. 휴대폰을 바꾸기 전에 "내 기록 백업하기"로 파일을 드라이브 등에 보관하세요 (눈바디 사진은 백업에 들어가지 않아요).',
              style: F.inter(size: 10, color: C.textFaint, h: 1.55)),
        ),
        const SizedBox(height: 14),
        menu('앱 버전', appVersion.isEmpty ? '개발판' : appVersion),
      ],
    );
  }

  Future<void> _openPrivacy() async {
    if (!await launchUrl(privacyPolicyUrl, mode: LaunchMode.externalApplication)) _s.toast('페이지를 열지 못했어요');
  }

  Future<void> _exportBackup() async {
    try {
      final ok = await saveBackup(_s.backupFileName(), jsonEncode(_s.backupJson()));
      if (!ok) _s.toast('공유할 수 있는 앱이 없어요');
    } catch (_) {
      _s.toast('백업 파일을 만들지 못했어요');
    }
  }

  Future<void> _importBackup(BuildContext context) async {
    final String? text;
    try {
      text = await openBackup();
    } catch (_) {
      _s.toast('파일을 읽지 못했어요');
      return;
    }
    if (text == null || !context.mounted) return;
    final b = _s.readBackup(text);
    if (b.data == null) {
      _s.toast(b.error!);
      return;
    }
    showGoldSheet<void>(
      context,
      title: '백업 불러오기',
      body: (ctx, setS) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(b.summary!, style: F.inter(size: 12.5, color: C.goldBright, h: 1.6)),
        const SizedBox(height: 10),
        Text('불러오면 지금 이 휴대폰의 운동·인바디·물 기록과 설정, 글이 백업 내용으로 바뀌어요. 눈바디 사진과 기구 제보는 그대로 둬요.',
            style: F.inter(size: 12, color: C.textDim, h: 1.65)),
      ]),
      foot: (ctx, setS) => Column(children: [
        GoldButton('불러오기', upper: false, onTap: () {
          Navigator.of(ctx).pop();
          _s.toast(_s.importBackup(b.data!) ? '백업을 불러왔어요' : '백업 파일이 손상돼 불러오지 못했어요');
        }),
        GoldButton('취소', ghost: true, upper: false, margin: const EdgeInsets.only(top: 10), onTap: () => Navigator.of(ctx).pop()),
      ]),
    );
  }

  String _syncLabel() {
    final at = DateTime.tryParse(_s.lastSyncedAt ?? '')?.toLocal();
    if (at == null) return '아직 안 함 ›';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${at.month}/${at.day} ${two(at.hour)}:${two(at.minute)} ›';
  }

  /// 기록 서버 보관 동의 (따로 받는 동의 — D-031)
  void _consentSheet(BuildContext context) {
    final on = _s.recordsConsent;
    showGoldSheet<void>(
      context,
      title: on ? '기록 서버 보관 끄기' : '기록을 서버에 보관할까요?',
      body: (ctx, setS) => Text(
        on
            ? '끄면 서버에 보관한 기록을 모두 지워요. 이 휴대폰의 기록은 그대로 남아요. 다시 켜면 이 휴대폰의 기록을 새로 올려요.'
            : '보관하는 것: 운동 기록(세트·무게·유산소), 인바디 측정값, 물 섭취, 식단, 루틴·프로그램 설정, 직접 만든 종목, 챌린지\n'
                '보관하지 않는 것: 눈바디 사진, 글·댓글, 워치 데이터\n'
                '어디에: 네이버클라우드 (대한민국)\n'
                '언제까지: 끄거나 탈퇴할 때까지 — 끄면 바로 지워요\n\n'
                '체성분 같은 건강 정보가 들어 있어 따로 동의를 받아요. 동의하지 않아도 앱은 그대로 쓸 수 있어요. 관리자는 기록 내용을 보지 않고 개수만 봐요.',
        style: F.inter(size: 12, color: C.textDim, h: 1.65),
      ),
      foot: (ctx, setS) => Column(children: [
        GoldButton(on ? '끄고 서버 기록 지우기' : '동의하고 보관하기', upper: false, onTap: () {
          Navigator.of(ctx).pop();
          _s.setRecordsConsent(!on);
        }),
        GoldButton('취소', ghost: true, upper: false, margin: const EdgeInsets.only(top: 10), onTap: () => Navigator.of(ctx).pop()),
      ]),
    );
  }

  void _confirm(BuildContext context, String title, String text, String action, Future<void> Function() run) {
    showGoldSheet<void>(
      context,
      title: title,
      body: (ctx, setS) => Text(text, style: F.inter(size: 12, color: C.textDim, h: 1.65)),
      foot: (ctx, setS) => Column(children: [
        GoldButton(action, upper: false, onTap: () {
          Navigator.of(ctx).pop();
          run();
        }),
        GoldButton('취소', ghost: true, upper: false, margin: const EdgeInsets.only(top: 10), onTap: () => Navigator.of(ctx).pop()),
      ]),
    );
  }

  void _confirmDelete(BuildContext context) {
    showGoldSheet<void>(
      context,
      title: '내 기구 제보 지우기',
      body: (ctx, setS) => Text(
        '서버와 이 기기에 저장된 내 기구 제보를 모두 지워요. 지운 제보는 되돌릴 수 없고, 다른 회원의 매칭에서도 빠져요.',
        style: F.inter(size: 12, color: C.textDim, h: 1.65),
      ),
      foot: (ctx, setS) => Column(children: [
        GoldButton('모두 지우기', upper: false, onTap: () async {
          Navigator.of(ctx).pop();
          await _s.deleteMyReports();
        }),
        GoldButton('취소', ghost: true, upper: false, margin: const EdgeInsets.only(top: 10), onTap: () => Navigator.of(ctx).pop()),
      ]),
    );
  }
}

/// 개인정보 처리방침 (web/privacy.html 을 GitHub Pages로 게시)
final privacyPolicyUrl = Uri.parse('https://seungho-sohn.github.io/fit_link/privacy.html');

/// "짐파인드 회원 · N주 연속" (이모티콘 없이) — 저장된 운동 기록으로 계산
Widget _kakaoCard() => Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Semantics(
        button: true,
        label: '카카오 로그인, 기록을 다른 기기에서도 이어 써요',
        excludeSemantics: true,
        child: GestureDetector(
          onTap: _s.loginKakao,
          child: Container(
            constraints: const BoxConstraints(minHeight: 60),
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            decoration: BoxDecoration(color: const Color(0xFFFEE500), borderRadius: BorderRadius.circular(12)),
            child: const Row(children: [
              Icon(Icons.chat_bubble, size: 20, color: Color(0xFF000000)),
              SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('카카오 로그인', style: TextStyle(fontFamily: 'Pretendard', fontSize: 15, fontWeight: FontWeight.w700, color: Color(0xD9000000))),
                  SizedBox(height: 2),
                  Text('기록을 다른 기기에서도 이어 써요', style: TextStyle(fontFamily: 'Pretendard', fontSize: 12, color: Color(0xA6000000))),
                ]),
              ),
              Icon(Icons.chevron_right, size: 22, color: Color(0xA6000000)),
            ]),
          ),
        ),
      ),
    );

String _streakLine() {
  final n = streakWeeks(AppState.I.workoutLog, AppState.I.now());
  return n == 0 ? '짐파인드 회원' : '짐파인드 회원 · $n주 연속';
}

/// 배지 8개와 얻는 조건 · 진행
void _allBadges(BuildContext context, List<MyBadge> all) => showGoldSheet<void>(
      context,
      title: '내 배지',
      body: (ctx, _) => Column(children: [
        for (final b in all)
          Semantics(
            label: '${b.name}, ${b.rule}, ${b.earned ? '획득' : '${b.value} / ${b.goal}'}',
            excludeSemantics: true,
            child: Divided(
              padding: const EdgeInsets.symmetric(vertical: 11),
              child: Row(children: [
                Opacity(opacity: b.earned ? 1 : .35, child: BadgeGlyph(b.icon, color: b.earned ? C.goldBright : C.gold)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(b.name, style: F.inter(size: 13, w: FontWeight.w500, color: b.earned ? C.ivory : C.textDim)),
                    const SizedBox(height: 2),
                    Text(b.rule, style: F.inter(size: 10, color: C.textFaint)),
                  ]),
                ),
                const SizedBox(width: 8),
                Text(b.earned ? '획득' : '${b.value > b.goal ? b.goal : b.value} / ${b.goal}', style: F.inter(size: 11, color: b.earned ? C.goldBright : C.textDim)),
              ]),
            ),
          ),
      ]),
    );

