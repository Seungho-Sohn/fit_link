import 'package:flutter/material.dart';
import '../data/challenge.dart' show ddayLabel;
import '../data/comm_challenge.dart';
import '../data/mock_data.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';

AppState get _s => AppState.I;

// 글·댓글·좋아요, 챌린지 참여·인증, 그룹 참여는 AppState(기기에 저장). 다른 회원과 공유는 커뮤니티 서버(N7) 뒤에.

class CommunityScreen extends StatefulWidget {
  const CommunityScreen({super.key});
  @override
  State<CommunityScreen> createState() => _CommunityScreenState();
}

class _CommunityScreenState extends State<CommunityScreen> {
  String view = 'feed';
  static const tabs = [(id: 'feed', label: '피드'), (id: 'chal', label: '챌린지'), (id: 'group', label: '그룹'), (id: 'rank', label: '랭킹')];

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('COMMUNITY', style: F.serif(size: 13, w: FontWeight.w600, color: C.goldBright, ls: .2)),
          const SizedBox(height: 6),
          const Text('커뮤니티', style: TextStyle(fontFamily: 'Pretendard', fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: -.4, color: Color(0xFFF2EDE4))),
          const SizedBox(height: 6),
          const Text('같이 운동하는 사람들과 인증하고, 챌린지로 경쟁해요.', style: TextStyle(fontFamily: 'Pretendard', fontSize: 14, color: C.textDim, height: 1.5)),
        ]),
      ),
      // 2026-12-11: 탭을 둥근 버튼으로 (선택된 탭은 금색 채움)
      Padding(
        padding: const EdgeInsets.fromLTRB(22, 6, 22, 4),
        child: Row(children: [
          for (final t in tabs)
            Semantics(
              button: true,
              selected: view == t.id,
              label: t.label,
              excludeSemantics: true,
              child: GestureDetector(
                onTap: () => setState(() => view = t.id),
                child: Container(
                  margin: const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: view == t.id ? C.goldBright : null,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: view == t.id ? C.goldBright : const Color(0xFF3A3222)),
                  ),
                  child: Text(t.label, style: TextStyle(fontFamily: 'Pretendard', fontSize: 14, fontWeight: FontWeight.w600, color: view == t.id ? const Color(0xFF121110) : C.textDim)),
                ),
              ),
            ),
        ]),
      ),
      Expanded(
        child: ListView(
          key: ValueKey(view),
          padding: const EdgeInsets.fromLTRB(22, 0, 22, 20),
          children: switch (view) {
            'chal' => _chal(),
            'group' => _group(),
            'rank' => _rank(),
            _ => _feed(),
          },
        ),
      ),
    ]);
  }

  /* ---------------- 피드 ---------------- */
  List<Widget> _feed() => [
        Box(
          onTap: _compose,
          margin: const EdgeInsets.only(top: 14, bottom: 2),
          border: const Color(0xFF3A3222),
          color: const Color(0xFF17150F),
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            const Avatar('F', size: 42, border: C.goldDim, serif: true),
            const SizedBox(width: 12),
            const Expanded(child: Text('오늘 운동 인증하기', style: TextStyle(fontFamily: 'Pretendard', fontSize: 14, color: C.textDim))),
            Container(
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), gradient: goldGradient),
              child: const Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.photo_camera_outlined, size: 18, color: Color(0xFF121110)),
                SizedBox(width: 5),
                Text('인증', style: TextStyle(fontFamily: 'Pretendard', fontSize: 14, fontWeight: FontWeight.w700, color: Color(0xFF121110))),
              ]),
            ),
          ]),
        ),
        for (final p in _s.feed) _post(p),
      ];

  // 2026-12-11: 글마다 둥근 카드로 구분
  Widget _post(Post p) => Box(
        margin: const EdgeInsets.only(top: 12),
        border: const Color(0xFF3A3222),
        color: const Color(0xFF17150F),
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Avatar(p.av, size: 42),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(child: Text(p.name, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: 'Pretendard', fontSize: 15, fontWeight: FontWeight.w700, color: C.ivory))),
                  if (p.tier.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Container(decoration: BoxDecoration(color: C.gold, borderRadius: BorderRadius.circular(4)), padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2), child: Text(p.tier, style: const TextStyle(fontFamily: 'Pretendard', fontSize: 10, fontWeight: FontWeight.w700, color: C.ink))),
                  ],
                ]),
                const SizedBox(height: 2),
                Text(p.timeLabel(_s.now()), style: const TextStyle(fontFamily: 'Pretendard', fontSize: 12, color: Color(0xFF8A7F66))),
              ]),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), border: Border.all(color: C.goldDim)),
              child: Text(p.tag, style: const TextStyle(fontFamily: 'Pretendard', fontSize: 12, fontWeight: FontWeight.w600, color: C.goldBright)),
            ),
          ]),
          const SizedBox(height: 12),
          Text(p.txt, style: const TextStyle(fontFamily: 'Pretendard', fontSize: 15, height: 1.6, color: Color(0xFFECE4D3))),
          const SizedBox(height: 12),
          // 사진 자리: 이모티콘 대신 금색 선 아이콘 (실제 사진 업로드는 서버 연결 후)
          if (p.img.isNotEmpty)
            Container(
              height: 168,
              margin: const EdgeInsets.only(bottom: 12),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF2A2519)),
                gradient: const RadialGradient(center: Alignment(-.4, -.6), radius: .9, colors: [Color(0xFF443A20), Color(0xFF1D1A12)]),
              ),
              child: Icon(p.tag.contains('식단') ? Icons.restaurant : Icons.fitness_center, size: 44, color: C.goldDim),
            ),
          Row(children: [
            _act(_s.isLiked(p) ? Icons.favorite : Icons.favorite_border, '${_s.likeCount(p)}', _s.isLiked(p) ? C.live : C.textDim,
                label: '좋아요 ${_s.likeCount(p)}개', selected: _s.isLiked(p), () => _s.toggleLike(p)),
            _act(Icons.chat_bubble_outline, '${_s.commentCount(p)}', C.textDim, label: '댓글 ${_s.commentCount(p)}개', () => _openComments(p)),
            _act(Icons.ios_share, '공유', C.textDim, label: '공유', () => _s.toast('공유 링크를 복사했어요')),
          ]),
        ]),
      );

  Widget _act(IconData ic, String t, Color c, VoidCallback f, {required String label, bool? selected}) => TapArea(
        onTap: f,
        label: label,
        selected: selected,
        minSize: 36,
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.only(right: 18),
          child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(ic, size: 20, color: c), const SizedBox(width: 6), Text(t, style: TextStyle(fontFamily: 'Pretendard', fontSize: 13.5, fontWeight: FontWeight.w500, color: c))]),
        ),
      );

  void _openComments(Post p) {
    final input = TextEditingController();
    showGoldSheet(
      context,
      title: '댓글',
      disposables: [input],
      body: (ctx, setS) {
        final list = _s.commentsOf(p);
        if (list.isEmpty) {
          return SizedBox(height: 140, child: Center(child: Text('첫 댓글을 남겨보세요.', style: F.inter(size: 12, color: C.textFaint))));
        }
        return Column(children: [
          for (final c in list)
            Divided(
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Avatar(c.av, size: 30, border: C.goldDim, serif: true),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text.rich(TextSpan(children: [
                      TextSpan(text: c.name, style: F.inter(size: 11, w: FontWeight.w500)),
                      TextSpan(text: '  ${c.timeLabel(_s.now())}', style: F.inter(size: 9, color: C.textFaint, w: FontWeight.w300)),
                    ])),
                    const SizedBox(height: 4),
                    Text(c.text, style: F.inter(size: 11.5, color: C.textDim, w: FontWeight.w300, h: 1.5)),
                  ]),
                ),
              ]),
            ),
        ]);
      },
      foot: (ctx, setS) {
        void post() {
          final v = input.text.trim();
          if (v.isEmpty) return;
          _s.addComment(p, v);
          input.clear();
          setS(() {});
          setState(() {});
          _s.toast('댓글을 남겼어요');
        }

        return Row(children: [
          Expanded(
            child: TextField(
              controller: input,
              onSubmitted: (_) => post(),
              style: F.inter(size: 12),
              decoration: InputDecoration(
                hintText: '댓글 남기기...',
                hintStyle: F.inter(size: 12, color: C.textFaint),
                isDense: true,
                contentPadding: const EdgeInsets.all(12),
                enabledBorder: const OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: C.hairlineSoft)),
                focusedBorder: const OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: C.gold)),
              ),
            ),
          ),
          const SizedBox(width: 10),
          GestureDetector(
            onTap: post,
            child: Container(padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13), decoration: const BoxDecoration(gradient: goldGradient), child: Text('등록', style: F.inter(size: 12, color: C.ink, w: FontWeight.w500))),
          ),
        ]);
      },
    );
  }

  void _compose() {
    final ta = TextEditingController();
    String tag = '운동 인증';
    showGoldSheet(
      context,
      title: '인증 · 글쓰기',
      disposables: [ta],
      body:(ctx, setS) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 7, runSpacing: 7, children: [
          for (final t in ['운동 인증', '식단 인증', '꿀팁', '질문']) SelChip(t, on: tag == t, onTap: () => setS(() => tag = t)),
        ]),
        const SizedBox(height: 12),
        TextField(
          controller: ta,
          maxLines: 4,
          style: F.inter(size: 12.5, h: 1.6),
          decoration: InputDecoration(
            hintText: '오늘의 운동·식단을 인증해 보세요 (예: 오운완, 등 운동 완료)',
            hintStyle: F.inter(size: 12.5, color: C.textFaint),
            contentPadding: const EdgeInsets.all(13),
            enabledBorder: const OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: C.hairlineSoft)),
            focusedBorder: const OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: C.gold)),
          ),
        ),
        const SizedBox(height: 12),
        Row(children: [
          for (final e in ['📷', '＋'])
            GestureDetector(
              onTap: () => _s.toast('사진 첨부는 개발 버전에서 연결돼요'),
              child: Container(
                width: 52,
                height: 52,
                margin: const EdgeInsets.only(right: 8),
                alignment: Alignment.center,
                decoration: BoxDecoration(border: Border.all(color: C.hairline)),
                child: Text(e, style: F.inter(size: 18, color: C.textFaint)),
              ),
            ),
        ]),
      ]),
      foot: (ctx, setS) => GoldButton('게시하기', upper: false, onTap: () {
        final v = ta.text.trim().isEmpty ? '오운완! 오늘도 완료' : ta.text.trim();
        _s.addPost(tag, v);
        Navigator.pop(ctx);
        setState(() {});
        _s.toast('인증글을 게시했어요');
      }),
    );
  }

  /* ---------------- 챌린지 (혼자 하는 챌린지 · 내 기록으로 인증) ---------------- */
  List<Widget> _chal() => [
        Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 12),
          child: Text('혼자 하는 챌린지예요. 운동·식단·물 기록으로 자동 인증되고(아침 운동은 직접), 참여 기록은 이 기기에 저장돼요. 다른 회원과 함께하는 순위·보상은 준비 중이에요.',
              style: F.inter(size: 10, color: C.textFaint, w: FontWeight.w300, h: 1.55)),
        ),
        for (final c in commChallenges) _chalCard(c),
      ];

  Widget _chalCard(CommChallenge c) {
    final st = _s.commStatus(c);
    final active = st != null && !st.over && !st.finished;
    // 오늘 전까지 지나간 날 중 인증하지 못한 날 (매일 인증이 목표라 하루라도 놓치면 완주는 못 한다)
    final missed = st == null ? 0 : (c.days - st.daysLeft) - (st.done - (st.todayDone ? 1 : 0));
    final String badge, meta, action;
    VoidCallback onTap;
    if (st == null) {
      badge = '${c.days}일';
      meta = '오늘 시작하면 ${c.days}일 모두 인증이 목표예요';
      action = '챌린지 참여하기';
      onTap = () {
        _s.joinComm(c);
        _s.toast('챌린지에 참여했어요 · 오늘부터 ${c.days}일');
      };
    } else if (st.finished || st.over) {
      badge = st.finished ? '완주' : '종료';
      meta = st.finished ? '${c.days}일 모두 인증했어요' : '${st.done} / ${c.days}일 인증하고 끝났어요';
      action = '다시 도전하기';
      onTap = () {
        _s.joinComm(c);
        _s.toast('오늘부터 다시 ${c.days}일 도전해요');
      };
    } else {
      badge = ddayLabel(st.daysLeft);
      meta = '${st.done} / ${c.days}일 인증${missed > 0 ? ' · 놓친 날 $missed일' : ''}';
      if (c.manual) {
        final late = _s.now().hour >= morningBefore;
        action = st.todayDone ? '✓ 오늘 아침 인증 완료' : (late ? '내일 오전 $morningBefore시 전에 인증해요' : '오늘 아침 운동 인증하기');
        onTap = () {
          if (st.todayDone) return _s.toast('오늘은 이미 인증했어요');
          if (_s.checkMorning()) return _s.toast('오늘 아침 운동 인증 완료');
          _s.toast('아침 인증은 오전 $morningBefore시 전에만 할 수 있어요');
        };
      } else {
        action = st.todayDone ? '✓ 오늘 자동 인증됨' : '오늘은 아직 · ${_hint(c)}';
        onTap = () => _s.toast(st.todayDone ? '오늘 기록으로 인증됐어요' : _hint(c));
      }
    }
    return Box(
      margin: const EdgeInsets.only(bottom: 14),
      padding: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 15, 16, 0),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(c.emoji, style: const TextStyle(fontSize: 26)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(c.title, style: F.inter(size: 14, w: FontWeight.w500)),
                const SizedBox(height: 4),
                Text(c.desc, style: F.inter(size: 10, color: C.textDim, w: FontWeight.w300)),
              ]),
            ),
            active
                ? Container(color: C.gold, padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3), child: Text(badge, style: F.inter(size: 8.5, w: FontWeight.w700, color: C.ink)))
                : Tag(badge, color: st?.finished == true ? C.goldBright : C.textFaint, border: C.hairlineSoft, size: 8.5),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(children: [
            if (st != null) ...[Bar(st.done / c.days, color: null), const SizedBox(height: 9)],
            Row(children: [
              Expanded(child: Text(st == null ? '' : '진행률', style: F.inter(size: 9.5, color: C.textFaint, w: FontWeight.w300))),
              Flexible(flex: 3, child: Text(meta, textAlign: TextAlign.right, style: F.inter(size: 9.5, color: st == null ? C.textFaint : C.goldBright, w: FontWeight.w500))),
            ]),
            const SizedBox(height: 10),
            Semantics(
              button: true,
              label: '${c.title}, $action',
              excludeSemantics: true,
              child: GestureDetector(
                onTap: () => setState(onTap),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(11),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(border: Border.all(color: active ? C.goldDim : C.hairline)),
                  child: Text(action, textAlign: TextAlign.center, style: F.inter(size: 11, color: active ? C.textDim : C.goldBright, ls: .05)),
                ),
              ),
            ),
            if (active)
              Align(
                alignment: Alignment.centerRight,
                child: TapArea(
                  label: '${c.title} 그만두기',
                  minSize: 36,
                  alignment: Alignment.centerRight,
                  onTap: () => setState(() {
                    _s.quitComm(c);
                    _s.toast('챌린지를 그만뒀어요');
                  }),
                  child: Text('그만두기', style: F.inter(size: 9.5, color: C.textDim)),
                ),
              ),
          ]),
        ),
      ]),
    );
  }

  String _hint(CommChallenge c) => switch (c.check) {
        CommCheck.squat => '스쿼트 세트를 기록하면 인증돼요',
        CommCheck.protein => '식단 기록에서 단백질 ${_s.nutrition.protein}g을 채우면 인증돼요',
        CommCheck.water => '물 ${AppState.waterGoal}잔을 채우면 인증돼요',
        CommCheck.morning => '오전 $morningBefore시 전에 인증해요',
      };

  /* ---------------- 그룹 ---------------- */
  List<Widget> _group() => [
        const SectHead('내 주변 운동 그룹', more: '강남구', top: 14),
        for (final g in seedGroups)
          Builder(builder: (_) {
            final joined = _s.groupsJoined.contains(g.name);
            return Box(
              margin: const EdgeInsets.only(bottom: 11),
              child: Row(children: [
                EmojiTile(g.em, size: 46, font: 23),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(g.name, style: F.inter(size: 13, w: FontWeight.w500)),
                    const SizedBox(height: 4),
                    Text(g.desc, style: F.inter(size: 10, color: C.textDim, w: FontWeight.w300)),
                    const SizedBox(height: 6),
                    Text('멤버 ${comma(g.members + (joined ? 1 : 0))}명', style: F.inter(size: 9, color: C.goldBright)),
                  ]),
                ),
                LineButton(joined ? '참여중' : '참여', done: joined, size: 10.5, padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8), onTap: () {
                  setState(() => _s.toggleGroup(g.name));
                  _s.toast(joined ? '그룹을 나갔어요' : '그룹에 참여했어요');
                }),
              ]),
            );
          }),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text('그룹 멤버 수는 예시예요 · 그룹 게시판은 커뮤니티 서버가 생기면 열려요', style: F.inter(size: 9.5, color: C.textFaint, w: FontWeight.w300)),
        ),
      ];

  /* ---------------- 랭킹 ---------------- */
  List<Widget> _rank() => [
        Box(
          margin: const EdgeInsets.only(top: 14, bottom: 16),
          border: C.goldDim,
          color: C.goldA(.07),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
          child: _rankRow('7', 'F', '회원님 (나)', '이번 주 운동 5일 · 640pt', '640', gold: true),
        ),
        const SectHead('이번 주 랭킹 · 강남구', more: '전체'),
        for (final r in rankList)
          Divided(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
            child: _rankRow(r.rank, r.name.substring(0, 1), r.name, r.meta, r.score, gold: r.top),
          ),
      ];

  Widget _rankRow(String rk, String av, String name, String meta, String sc, {bool gold = false}) => Row(children: [
        SizedBox(width: 26, child: Text(rk, textAlign: TextAlign.center, style: F.serif(size: 16, color: gold ? C.goldBright : C.textDim))),
        const SizedBox(width: 14),
        Avatar(av, size: 34),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(name, style: F.inter(size: 12.5, w: FontWeight.w500)),
            const SizedBox(height: 2),
            Text(meta, style: F.inter(size: 9.5, color: C.textFaint, w: FontWeight.w300)),
          ]),
        ),
        Text(sc, style: F.gnum(size: 15)),
      ]);
}
