// 홈 맨 위: 서버 공지(관리자 웹 → GET /app-config)와 업데이트 안내 (N4).
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/app_config.dart';
import '../../state/app_state.dart';
import '../../theme.dart';
import '../../widgets/common.dart';

AppState get _s => AppState.I;

class NoticeCard extends StatelessWidget {
  const NoticeCard({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _s,
        builder: (context, _) => Column(children: [
          if (_s.updateNeeded)
            _card(
              icon: '⬆️',
              tag: 'UPDATE',
              title: '새 버전으로 업데이트해 주세요',
              body: '지금 앱(${_s.currentVersion})은 곧 일부 기능이 동작하지 않아요. ${_s.serverConfig.minAppVersion} 이상으로 업데이트해 주세요.',
              action: ('업데이트 받기 ›', () => launchUrl(Uri.parse(appDownloadUrl), mode: LaunchMode.externalApplication)),
            ),
          for (final n in _s.visibleNotices)
            _card(icon: '📢', tag: 'NOTICE', title: n.title, body: n.body, close: () => _s.dismissNotice(n.id)),
        ]),
      );

  Widget _card({required String icon, required String tag, required String title, required String body, (String, VoidCallback)? action, VoidCallback? close}) =>
      Container(
        margin: const EdgeInsets.only(top: 16),
        padding: EdgeInsets.fromLTRB(15, 13, close == null ? 15 : 4, action == null ? 13 : 6),
        decoration: BoxDecoration(color: C.live.op(.06), border: const Border(left: BorderSide(color: C.gold, width: 2))),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(icon, style: const TextStyle(fontSize: 16)),
          const SizedBox(width: 11),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tag, style: F.inter(size: 9, color: C.live, ls: .12, w: FontWeight.w500)),
              const SizedBox(height: 5),
              Text(title, style: F.inter(size: 13, w: FontWeight.w500, h: 1.4)),
              const SizedBox(height: 3),
              Text(body, style: F.inter(size: 11.5, w: FontWeight.w300, h: 1.5)),
              if (action != null)
                TapArea(
                  label: action.$1.replaceAll(' ›', ''),
                  minSize: 36,
                  alignment: Alignment.centerLeft,
                  onTap: action.$2,
                  child: Text(action.$1, style: F.inter(size: 10.5, color: C.goldBright)),
                ),
            ]),
          ),
          if (close != null)
            TapArea(
              label: '공지 닫기',
              minSize: 36,
              onTap: close,
              child: Icon(Icons.close, size: 16, color: C.textDim),
            ),
        ]),
      );
}
