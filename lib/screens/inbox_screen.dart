// 알림함 (D-037) — PT 예약 결과, 운영자 신청 결과, 내 글의 댓글. 푸시를 눌러도 여기로 온다.
import 'dart:async';

import 'package:flutter/material.dart';

import '../services/inbox_service.dart';
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'home/trainer_section.dart' show openMyPtRequests;

AppState get _s => AppState.I;

class InboxScreen extends StatefulWidget {
  const InboxScreen({super.key});
  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen> {
  @override
  void initState() {
    super.initState();
    // 화면을 그리는 중에 알리지 않도록 다음 프레임에
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _s.member) unawaited(_s.loadNotices());
    });
  }

  /// 알림이 가리키는 화면으로
  void _open(InboxItem n) {
    unawaited(_s.readNotices([n.id]));
    final t = n.target;
    if (t == 'pt.mine') {
      openMyPtRequests(context);
    } else if (t.startsWith('pt.gym')) {
      _s.goB2B(B2BPage.pt);
    } else if (t == 'operator') {
      _s.goB2B(B2BPage.gear);
    } else if (t.startsWith('comm')) {
      _s.go(AppPage.comm);
    }
  }

  static IconData _icon(String kind) => switch (kind.split('.').first) {
        'pt' => Icons.event_available_outlined,
        'operator' => Icons.storefront_outlined,
        'community' => Icons.chat_bubble_outline,
        _ => Icons.notifications_none,
      };

  static String _ago(DateTime at, DateTime now) {
    final d = now.difference(at);
    if (d.inMinutes < 1) return '방금';
    if (d.inHours < 1) return '${d.inMinutes}분 전';
    if (d.inDays < 1) return '${d.inHours}시간 전';
    if (d.inDays < 7) return '${d.inDays}일 전';
    return '${at.month}월 ${at.day}일';
  }

  @override
  Widget build(BuildContext context) {
    final items = _s.notices;
    final now = _s.now();
    return ScreenFrame(
      header: StepTitle(
        eyebrow: '← 마이',
        onBack: () => _s.go(AppPage.my),
        title: '알림함',
        titleSize: 24,
        desc: !_s.member ? '로그인하면 PT 예약 결과와 내 글의 댓글을 알려 드려요' : _s.unreadNotices > 0 ? '안 읽은 알림 ${_s.unreadNotices}개' : '최근 90일 알림이에요',
      ),
      children: [
        if (!_s.member)
          HintCard('회원 전용이에요.', _s.kakao.available ? '마이에서 카카오로 로그인해 주세요.' : '회원 로그인은 준비 중이에요.', top: 4)
        else if (!_s.inbox.ready)
          const HintCard('서버에 연결되지 않았어요.', '인터넷 연결을 확인하고 앱을 다시 열어 주세요.', top: 4)
        else ...[
          Row(children: [
            Expanded(
              child: Text(_s.push.supported ? (_s.pushOn ? '푸시 알림 켜짐' : '푸시 알림 꺼짐 · 알림함에만 쌓여요') : '이 기기에서는 알림함에만 쌓여요',
                  style: F.inter(size: 11, color: C.textDim)),
            ),
            if (_s.unreadNotices > 0) TapArea(label: '모두 읽음', onTap: () => _s.readNotices(), child: Text('모두 읽음', style: F.inter(size: 12, color: C.goldBright))),
            const SizedBox(width: 14),
            TapArea(label: '새로 받기', onTap: _s.loadNotices, child: Text('새로 받기', style: F.inter(size: 12, color: C.goldBright))),
          ]),
          const SizedBox(height: 12),
          if (_s.noticesError != null && items.isEmpty)
            HintCard('알림을 받지 못했어요.', _s.noticesError!, top: 0)
          else if (!_s.noticesLoaded && items.isEmpty)
            const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator(color: C.gold, strokeWidth: 2)))
          else if (items.isEmpty)
            const HintCard('아직 알림이 없어요.', 'PT 예약이 확정되거나 내 글에 댓글이 달리면 여기에 알려 드려요.', top: 0)
          else
            for (final n in items)
              Semantics(
                button: true,
                label: '${n.read ? '' : '안 읽음, '}${n.title}, ${n.body}',
                excludeSemantics: true,
                child: Box(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  border: n.read ? C.hairlineSoft : C.goldDim,
                  color: n.read ? null : C.goldA(.06),
                  onTap: () => _open(n),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(_icon(n.kind), size: 18, color: n.read ? C.textDim : C.gold),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(n.title, style: TextStyle(fontFamily: 'Pretendard', fontSize: 14, fontWeight: n.read ? FontWeight.w500 : FontWeight.w700, color: C.ivory)),
                        if (n.body.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(n.body, style: F.inter(size: 12, color: C.textDim, h: 1.45)),
                        ],
                      ]),
                    ),
                    const SizedBox(width: 8),
                    Text(_ago(n.at, now), style: F.inter(size: 10, color: C.textFaint)),
                  ]),
                ),
              ),
        ],
      ],
    );
  }
}
