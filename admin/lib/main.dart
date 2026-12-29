// GYMFIND 관리자 웹 v1 (구축 계획서 4-8 다 · 4-14 마) — Object Storage + Global Edge로 제공, 서버는 admin 액션
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import 'api.dart';
import 'screens/account.dart';
import 'screens/admins.dart';
import 'screens/audit.dart';
import 'screens/catalog.dart';
import 'screens/config.dart';
import 'screens/dashboard.dart';
import 'screens/import.dart';
import 'screens/login.dart';
import 'screens/login_settings.dart';
import 'screens/ai_usage.dart';
import 'screens/community.dart';
import 'screens/members.dart';
import 'screens/notices.dart';
import 'screens/operators.dart';
import 'screens/pt.dart';
import 'screens/reports.dart';
import 'session.dart';

void main() => runApp(AdminApp(session: Session(AdminApi(defaultApiBase))));

class AdminApp extends StatelessWidget {
  const AdminApp({super.key, required this.session});
  final Session session;

  /// 테스트용: 가짜 http 클라이언트로
  factory AdminApp.withClient(http.Client client, {String base = 'https://api.test/dev'}) => AdminApp(session: Session(AdminApi(base, client: client)));

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'GYMFIND 관리자',
    debugShowCheckedModeBanner: false,
    // 한글은 앱과 같은 Pretendard (fit_link 패키지에 들어 있는 글꼴 — 웹이 글꼴을 따로 내려받지 않음)
    theme: ThemeData(colorSchemeSeed: const Color(0xFFB8933F), useMaterial3: true, fontFamily: 'packages/fit_link/Pretendard'),
    home: ListenableBuilder(
      listenable: session,
      builder: (context, _) => session.signedIn ? Shell(session: session) : LoginScreen(session: session),
    ),
  );
}

/// 메뉴 하나
class _Section {
  final String label;
  final IconData icon;
  final Widget Function(Session s) build;
  final bool Function(Admin me) visible;
  const _Section(this.label, this.icon, this.build, {this.visible = _all});
  static bool _all(Admin _) => true;
}

final _sections = <_Section>[
  _Section('대시보드', Icons.insights_outlined, (s) => DashboardScreen(session: s)),
  _Section('헬스장 · 기구', Icons.fitness_center, (s) => CatalogScreen(session: s)),
  _Section('CSV 가져오기', Icons.upload_file, (s) => ImportScreen(session: s), visible: (me) => me.canEdit),
  _Section('제보 검토', Icons.fact_check_outlined, (s) => ReportsScreen(session: s)),
  _Section('회원', Icons.people_outline, (s) => MembersScreen(session: s)),
  _Section('커뮤니티', Icons.forum_outlined, (s) => CommunityScreen(session: s)),
  _Section('운영자', Icons.storefront_outlined, (s) => OperatorsScreen(session: s)),
  _Section('PT 예약', Icons.event_available_outlined, (s) => PtScreen(session: s)),
  _Section('AI 사용량', Icons.auto_awesome_outlined, (s) => AiUsageScreen(session: s)),
  _Section('공지', Icons.campaign_outlined, (s) => NoticesScreen(session: s)),
  _Section('앱 설정', Icons.tune, (s) => ConfigScreen(session: s)),
  _Section('로그인 설정', Icons.key_outlined, (s) => LoginSettingsScreen(session: s), visible: (me) => me.isFull),
  _Section('관리자 계정', Icons.admin_panel_settings_outlined, (s) => AdminsScreen(session: s), visible: (me) => me.isFull),
  _Section('감사 기록', Icons.history, (s) => AuditScreen(session: s), visible: (me) => me.canEdit),
  _Section('내 계정', Icons.person_outline, (s) => AccountScreen(session: s)),
];

class Shell extends StatefulWidget {
  const Shell({super.key, required this.session});
  final Session session;

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final me = widget.session.me!;
    final sections = _sections.where((s) => s.visible(me)).toList();
    final i = _index.clamp(0, sections.length - 1);
    return Scaffold(
      body: Row(
        children: [
          // 메뉴가 많아 창이 낮으면 넘침 → 메뉴만 위아래로 스크롤 (N7-3에서 메뉴 15개)
          LayoutBuilder(
            builder: (context, c) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: c.maxHeight),
                child: IntrinsicHeight(
                  child: NavigationRail(
            selectedIndex: i,
            onDestinationSelected: (n) => setState(() => _index = n),
            labelType: NavigationRailLabelType.all,
            leading: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Column(
                children: [
                  Text('GYMFIND', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, letterSpacing: 2)),
                  Text('관리자', style: Theme.of(context).textTheme.labelSmall),
                ],
              ),
            ),
            trailing: Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Column(
                children: [
                  Text(me.email, style: Theme.of(context).textTheme.labelSmall),
                  Text('권한: ${me.roleLabel}', style: Theme.of(context).textTheme.labelSmall),
                  TextButton(onPressed: widget.session.signOut, child: const Text('로그아웃')),
                ],
              ),
            ),
            destinations: [for (final s in sections) NavigationRailDestination(icon: Icon(s.icon), label: Text(s.label))],
                  ),
                ),
              ),
            ),
          ),
          const VerticalDivider(width: 1),
          Expanded(
            child: KeyedSubtree(key: ValueKey(sections[i].label), child: sections[i].build(widget.session)),
          ),
        ],
      ),
    );
  }
}
