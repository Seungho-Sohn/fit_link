import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'services/notifications.dart';
import 'services/kakao_auth.dart';
import 'services/gear_cloud_ncp.dart';
import 'services/server_sync.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'services/naver_map.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'state/app_state.dart';
import 'state/persistence.dart';
import 'state/router.dart';
import 'theme.dart';
import 'widgets/common.dart' show TapArea;
import 'screens/onboarding.dart';
import 'screens/home_screen.dart';
import 'screens/coach_screen.dart';
import 'screens/inbody_screen.dart';
import 'screens/gear_flow.dart';
import 'screens/community_screen.dart';
import 'screens/b2b_screen.dart';
import 'screens/calorie_screen.dart';
import 'screens/my_screen.dart';
import 'screens/inbox_screen.dart';
import 'services/push.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // 글꼴은 전부 assets/google_fonts/ 에 내장 — 실행 중 네트워크 다운로드 금지
  GoogleFonts.config.allowRuntimeFetching = false;
  _registerFontLicenses();
  SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle.light);
  // 저장된 온보딩·글·기구 제보 등을 복원하고 이후 변경을 자동 저장.
  // 저장소를 열 수 없어도 앱은 저장 없이 실행한다.
  try {
    AppState.I.attachStore(await PrefsStore.open());
  } catch (e) {
    debugPrint('저장소를 열지 못해 저장 없이 실행합니다: $e');
  }
  AppState.I.kakao = await SdkKakaoAuth.init(); // Android만 카카오 로그인 (N5), 그 밖은 "준비 중"
  runApp(const FitLinkApp());
  // 서버 연결은 화면을 띄운 뒤 뒤에서 — 오프라인이거나 설정이 없으면 기기 저장만 쓴다
  unawaited(_connectCloud());
  // 운동·물 알림을 저장된 설정대로 다시 건다 (앱 업데이트·시간대 변경 대비). 권한은 묻지 않는다.
  if (AppState.I.reminders.any) unawaited(reminderScheduler.apply(AppState.I.reminders).catchError((Object e) => debugPrint('알림 예약 실패: $e')));
  unawaited(initNaverMap());
}

/// 우리 서버(네이버클라우드, N4) 연결: 익명 토큰 → 기준 데이터·공지 받기 → 기구 제보 공유
Future<void> _connectCloud() async {
  try {
    // 푸시(FCM, D-037) — 설정이 없거나 Android가 아니면 앱 안 알림함만
    AppState.I.attachPush(await FcmPush.init());
    final cloud = await NcpGearCloud.connect(deviceId: await _deviceId(), tokens: PrefsTokenStore()).timeout(const Duration(seconds: 20));
    AppState.I.attachCloud(cloud);
    await syncFromServer(cloud.api, AppState.I);
    await AppState.I.attachApi(cloud.api); // 회원이면 동의 상태 확인 → 기록 동기화 (N5)
  } catch (e) {
    debugPrint('서버에 연결하지 못해 기기 저장만 씁니다: $e');
  }
}

/// 회원 토큰 (N5) — 이 기기에만. 로그아웃·탈퇴하면 지운다.
class PrefsTokenStore implements TokenStore {
  static const key = 'gymvia.member_token';
  @override
  Future<String?> load() async => (await SharedPreferences.getInstance()).getString(key);
  @override
  Future<void> save(String? token) async {
    final p = await SharedPreferences.getInstance();
    token == null ? await p.remove(key) : await p.setString(key, token);
  }
}

/// 이 기기의 ID — 처음 한 번 무작위로 만들어 저장 (서버에는 해시만 남는다). 앱을 지우면 새 ID가 된다.
Future<String> _deviceId() async {
  const key = 'gymvia.device_id';
  final prefs = await SharedPreferences.getInstance();
  final saved = prefs.getString(key);
  if (saved != null && deviceIdPattern.hasMatch(saved)) return saved;
  final id = newDeviceId();
  await prefs.setString(key, id);
  return id;
}

/// 내장 글꼴(SIL OFL)의 라이선스를 앱의 오픈소스 라이선스 화면에 등록
void _registerFontLicenses() {
  const files = {
    'Inter': 'assets/google_fonts/OFL-Inter.txt',
    'Cormorant Garamond': 'assets/google_fonts/OFL-CormorantGaramond.txt',
    'Bodoni Moda': 'assets/google_fonts/OFL-BodoniModa.txt',
    'Noto Serif KR': 'assets/google_fonts/OFL-NotoSerifKR.txt',
    'Pretendard': 'assets/fonts/pretendard/OFL.txt',
  };
  LicenseRegistry.addLicense(() async* {
    for (final e in files.entries) {
      yield LicenseEntryWithLineBreaks([e.key], await rootBundle.loadString(e.value));
    }
  });
}

/// 앱이 반영하는 최대 글자 배율
const maxTextScale = 1.5;

class FitLinkApp extends StatefulWidget {
  const FitLinkApp({super.key});

  @override
  State<FitLinkApp> createState() => _FitLinkAppState();
}

class _FitLinkAppState extends State<FitLinkApp> {
  // 주소(웹 #/b2b/quote 등)와 화면 상태를 맞추는 라우터 — lib/state/router.dart
  late final GoRouter _router = buildRouter(AppState.I, const Shell());

  @override
  void dispose() {
    AppState.I.onLocationChanged = null;
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: '짐파인드',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      scaffoldMessengerKey: AppState.I.messengerKey,
      // 기기 글자 크기 설정은 150%까지 반영 (더 크면 고정 크기 카드·그리드가 깨짐 — test/a11y_test.dart)
      builder: (context, child) => MediaQuery.withClampedTextScaling(maxScaleFactor: maxTextScale, child: child!),
      routerConfig: _router,
    );
  }
}

class Shell extends StatelessWidget {
  const Shell({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppState.I;
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        return PopScope(
          // 안드로이드 뒤로가기: 하위 화면이면 상위 화면·홈으로 복귀
          canPop: s.page == AppPage.home && s.onboarded,
          onPopInvokedWithResult: (didPop, _) {
            if (didPop) return;
            if (s.page == AppPage.b2b && s.b2bPage != B2BPage.home) {
              s.goB2B(B2BPage.home);
            } else {
              s.go(s.page.parent);
            }
          },
          child: Scaffold(
            backgroundColor: C.onyx,
            body: Center(
              // 태블릿·웹에서는 폰 폭(430)으로 가운데 정렬
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 430),
                child: Container(
                  color: C.charcoal,
                  child: SafeArea(
                    child: Stack(children: [
                      Column(children: [
                        // 폭을 화면 전체로 — 안 그러면 머리말이 GYMFIND 글자 폭만큼이라 종이 글자 위에 겹쳐 숨는다 (2.24.0)
                        Stack(alignment: Alignment.topCenter, children: [
                          const SizedBox(width: double.infinity, child: _Wordmark()),
                          if (s.member && s.inbox.ready) Positioned(right: 12, top: 0, bottom: 0, child: Center(child: _Bell(unread: s.unreadNotices))),
                        ]),
                        Expanded(child: _page(s)),
                        _TabBar(current: s.page.tab),
                      ]),
                      if (!s.onboarded) const Positioned.fill(child: OnboardingOverlay()),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _page(AppState s) {
    final k = ValueKey('${s.page.name}-${s.pageSeq}');
    return switch (s.page) {
      AppPage.home => HomeScreen(key: k),
      AppPage.gear => GearFlow(key: k, recognizer: AppState.I.gearRecognizer),
      AppPage.comm => CommunityScreen(key: k),
      AppPage.cal => CalorieScreen(key: k),
      AppPage.my => MyScreen(key: k),
      AppPage.coach => CoachScreen(key: k),
      AppPage.live => LiveCoachScreen(key: k),
      AppPage.inbody => InbodyScreen(key: k),
      AppPage.inbox => InboxScreen(key: k),
      AppPage.b2b => B2BScreen(key: k),
    };
  }
}

class _Wordmark extends StatelessWidget {
  const _Wordmark();
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 12),
      child: Column(children: [
        Text('GYMFIND', style: F.serif(size: 15, color: C.goldBright, ls: .42)),
        const SizedBox(height: 6),
        Container(width: 36, height: 1, decoration: const BoxDecoration(gradient: LinearGradient(colors: [Colors.transparent, C.gold, Colors.transparent]))),
      ]),
    );
  }
}

/// 오른쪽 위 알림함 (회원) — 안 읽은 알림이 있으면 금색 점
class _Bell extends StatelessWidget {
  final int unread;
  const _Bell({required this.unread});
  @override
  Widget build(BuildContext context) {
    return TapArea(
      label: unread > 0 ? '알림함, 안 읽은 알림 $unread개' : '알림함',
      onTap: () => AppState.I.go(AppPage.inbox),
      child: SizedBox(
        width: 36,
        height: 36,
        child: Stack(alignment: Alignment.center, children: [
          const Icon(Icons.notifications_none, size: 22, color: C.textDim),
          if (unread > 0)
            Positioned(top: 7, right: 8, child: Container(width: 7, height: 7, decoration: const BoxDecoration(color: C.goldBright, shape: BoxShape.circle))),
        ]),
      ),
    );
  }
}

class _TabBar extends StatelessWidget {
  final AppPage current;
  const _TabBar({required this.current});

  static const tabs = [
    (page: AppPage.home, label: '홈', icon: Icons.home_outlined),
    (page: AppPage.gear, label: '헬스장 찾기', icon: Icons.fitness_center_outlined),
    (page: AppPage.comm, label: '커뮤니티', icon: Icons.people_outline),
    (page: AppPage.cal, label: '칼로리', icon: Icons.restaurant_outlined),
    (page: AppPage.my, label: '마이', icon: Icons.person_outline),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(color: C.charcoal, border: Border(top: BorderSide(color: C.hairlineSoft))),
      child: Row(children: [
        for (final t in tabs)
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => AppState.I.go(t.page),
              child: Padding(
                padding: const EdgeInsets.only(top: 11, bottom: 13),
                child: Column(children: [
                  Icon(t.icon, size: 22, color: current == t.page ? C.goldBright : C.textDim),
                  const SizedBox(height: 5),
                  // 한글 탭 이름: 작고 흐려서 안 보였음 → Pretendard 11pt Medium, 밝은 색
                  Text(t.label, maxLines: 1, style: TextStyle(fontFamily: 'Pretendard', fontSize: 11, fontWeight: FontWeight.w500, color: current == t.page ? C.goldBright : C.textDim)),
                ]),
              ),
            ),
          ),
      ]),
    );
  }
}
