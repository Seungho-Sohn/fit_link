import 'package:flutter/material.dart';
import '../data/b2b_form.dart';
import '../data/catalog.dart';
import '../data/equipment.dart';
import '../data/mock_data.dart';
import '../services/operator_service.dart' show OperatorStatus;
import '../state/app_state.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'b2b_pt.dart';

AppState get _s => AppState.I;

/// B2B 화면들의 선택값. [B2BScreen]이 보관해서 B2B 화면 사이를 오가도 유지된다.
class B2BFilters {
  String b2bCat = '전체', usedCat = '전체';
  // 견적 폼
  String fOpen = '신규 오픈', fSize = '~30평';
  final Set<String> fItems = {};
  final name = TextEditingController(), bizNo = TextEditingController(), contact = TextEditingController(), addr = TextEditingController(), note = TextEditingController();
  bool showErrors = false; // 신청을 한 번 누른 뒤부터 오류 표시
  // 견적담기로 담은 상업용 기구 (이름) — 견적 요청서에 함께 들어간다
  final Set<String> cart = {};
  // 보유 기구 등록: 저장 전 선택 (null이면 지금 등록된 목록에서 시작)
  Set<String>? gearDraft;
  String? gearDraftGym;
  // 운영자 신청 (N7-2): 고른 헬스장(관리 중인 헬스장이 여럿이면 opGym), 신청서
  String? opGym, opApplyGym;
  bool opApply = false, opShowErrors = false;
  final opBiz = TextEditingController(), opContact = TextEditingController(), opNote = TextEditingController();

  void resetOperatorForm() {
    for (final c in [opBiz, opContact, opNote]) {
      c.clear();
    }
    opApplyGym = null;
    opShowErrors = false;
    opApply = false;
  }

  void reset() {
    for (final c in [name, bizNo, contact, addr, note]) {
      c.clear();
    }
    cart.clear();
    fItems.clear();
    showErrors = false;
  }

  void dispose() {
    for (final c in [name, bizNo, contact, addr, note, opBiz, opContact, opNote]) {
      c.dispose();
    }
  }
}

/// 헬스장 운영자 전용관 (마이 탭 → "헬스장 운영자 전용관"). 내부 화면은 [AppState.b2bPage].
class B2BScreen extends StatefulWidget {
  const B2BScreen({super.key});
  @override
  State<B2BScreen> createState() => _B2BScreenState();
}

class _B2BScreenState extends State<B2BScreen> {
  final filters = B2BFilters(); // 전용관 안에서 화면을 오가도 선택값 유지

  @override
  void dispose() {
    filters.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _s,
        builder: (_, __) => B2BView(_s.b2bPage, filters, key: ValueKey(_s.b2bPage)),
      );
}

/// 헬스장 운영자(B2B) 화면: 전용관 · 견적 폼 · 접수 완료 · 중고 거래 · 운영 대시보드 · 보유 기구 등록
class B2BView extends StatefulWidget {
  final B2BPage view;
  final B2BFilters filters;
  const B2BView(this.view, this.filters, {super.key});
  @override
  State<B2BView> createState() => _B2BViewState();
}

class _B2BViewState extends State<B2BView> {
  B2BFilters get _f => widget.filters;
  String get b2bCat => _f.b2bCat;
  set b2bCat(String v) => _f.b2bCat = v;
  String get usedCat => _f.usedCat;
  set usedCat(String v) => _f.usedCat = v;
  String get fOpen => _f.fOpen;
  set fOpen(String v) => _f.fOpen = v;
  String get fSize => _f.fSize;
  set fSize(String v) => _f.fSize = v;
  Set<String> get fItems => _f.fItems;

  @override
  Widget build(BuildContext context) => switch (widget.view) {
        B2BPage.quote => _b2bForm(),
        B2BPage.quoteDone => _b2bDone(),
        B2BPage.used => _used(),
        B2BPage.dash => _dash(),
        B2BPage.gear => _gymGear(),
        B2BPage.pt => OperatorPtView(_f),
        B2BPage.home => _b2b(),
      };

  /* ================= B2B 운영자 전용관 ================= */
  Widget _b2b() {
    final list = b2bCat == '전체' ? b2bItems : b2bItems.where((i) => i.cat == b2bCat).toList();
    Widget ben(String i, String l) => Expanded(
          child: Box(
            margin: const EdgeInsets.symmetric(horizontal: 4),
            padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 4),
            child: Column(children: [Text(i, style: const TextStyle(fontSize: 17)), const SizedBox(height: 6), Text(l, style: F.inter(size: 8.5, color: C.textDim, h: 1.3))]),
          ),
        );
    Widget svc(String i, String t, String d, String go, B2BPage to) => Box(
          onTap: () => _s.goB2B(to),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(i, style: const TextStyle(fontSize: 23)),
            const SizedBox(height: 9),
            Text(t, style: F.inter(size: 12.5, w: FontWeight.w500)),
            const SizedBox(height: 4),
            Text(d, style: F.inter(size: 9.5, color: C.textDim, w: FontWeight.w300, h: 1.45)),
            const SizedBox(height: 9),
            Text(go, style: F.inter(size: 9, color: C.goldBright)),
          ]),
        );
    return ScreenFrame(
      header: StepTitle(eyebrow: '← 마이', onBack: () => _s.go(AppPage.my), title: '헬스장 운영자 전용관', titleSize: 23, desc: '상업용(commercial-grade) 기구를 도매가로. 신규 오픈·리뉴얼 견적을 받아보세요.'),
      footer: [
        GoldButton(_f.cart.isEmpty ? '🧾 매장 전체 견적 요청하기' : '🧾 담은 기구 ${_f.cart.length}종 견적 요청하기', upper: false, onTap: () => _s.goB2B(B2BPage.quote)),
        GoldButton('사업자 인증하고 도매가 보기', ghost: true, upper: false, margin: const EdgeInsets.only(top: 10), onTap: () => _s.goB2B(B2BPage.quote)),
      ],
      children: [
        Box(
          border: C.goldDim,
          gradient: softGold(.10),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
          child: Text.rich(TextSpan(style: F.inter(size: 11.5, color: C.textDim, w: FontWeight.w300, h: 1.65), children: [
            const TextSpan(text: '🏢 '),
            TextSpan(text: '사업자 인증 회원', style: F.inter(size: 11.5, color: C.goldBright, w: FontWeight.w500)),
            const TextSpan(text: '이면 상업용 헤비듀티 기구를 '),
            TextSpan(text: '도매가·부가세 별도', style: F.inter(size: 11.5, color: C.goldBright, w: FontWeight.w500)),
            const TextSpan(text: '로 구매할 수 있어요. 대량 구매 할인, 무료 배송·설치, 3년 A/S까지 지원합니다.'),
          ])),
        ),
        const SizedBox(height: 14),
        Row(children: [ben('💰', '도매가'), ben('🚚', '무료 설치'), ben('🛠️', '3년 A/S'), ben('📋', '리스·할부')]),
        const SizedBox(height: 18),
        ChipRow(items: b2bCats, selected: b2bCat, onSelect: (v) => setState(() => b2bCat = v)),
        SectHead(b2bCat == '전체' ? '전체 기구' : b2bCat, more: '${list.length}종', top: 12),
        for (final i in list)
          Box(
            margin: const EdgeInsets.only(bottom: 11),
            padding: const EdgeInsets.all(13),
            child: Row(children: [
              EmojiTile(i.em, size: 64, font: 30, badge: i.moq),
              const SizedBox(width: 13),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(i.brand, style: F.inter(size: 9, color: C.gold, ls: .04)),
                  const SizedBox(height: 3),
                  Text(i.name, style: F.inter(size: 12.5, w: FontWeight.w500)),
                  const SizedBox(height: 5),
                  Text(i.spec, style: F.inter(size: 9.5, color: C.textDim, w: FontWeight.w300, h: 1.4)),
                  const SizedBox(height: 8),
                  Text.rich(TextSpan(children: [
                    TextSpan(text: '${won(i.price)}~', style: F.gnum(size: 15)),
                    TextSpan(text: '  도매가 · VAT 별도', style: F.inter(size: 9, color: C.textFaint)),
                  ])),
                ]),
              ),
              LineButton(_f.cart.contains(i.name) ? '담김 ✓' : '견적담기', done: _f.cart.contains(i.name), size: 10, padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8), onTap: () {
                final had = _f.cart.contains(i.name);
                setState(() => had ? _f.cart.remove(i.name) : _f.cart.add(i.name));
                _s.toast(had ? '${i.name}을(를) 견적에서 뺐어요' : '${i.name} 견적을 담았어요 · 견적 요청서에 함께 들어가요');
              }),
            ]),
          ),
        const SizedBox(height: 11),
        Box(
          onTap: () => _s.goB2B(B2BPage.gear),
          border: C.goldDim,
          gradient: softGold(.10),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
          child: Row(children: [
            const Text('🏋️', style: TextStyle(fontSize: 23)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('우리 헬스장 보유 기구 등록', style: F.inter(size: 12.5, w: FontWeight.w500)),
                const SizedBox(height: 4),
                Text('기구 사진으로 헬스장을 찾는 회원에게 우리 매장이 노출돼요.', style: F.inter(size: 9.5, color: C.textDim, w: FontWeight.w300, h: 1.45)),
              ]),
            ),
            const SizedBox(width: 8),
            Text('등록 ›', style: F.inter(size: 9.5, color: C.goldBright)),
          ]),
        ),
        const SizedBox(height: 10),
        Box(
          onTap: () => _s.goB2B(B2BPage.pt),
          border: C.goldDim,
          gradient: softGold(.10),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 14),
          child: Row(children: [
            const Icon(Icons.event_available_outlined, size: 23, color: C.goldBright),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('PT 예약 관리', style: F.inter(size: 12.5, w: FontWeight.w500)),
                const SizedBox(height: 4),
                Text('트레이너를 올리고 회원의 PT 요청을 수락·거절해요. 결제는 현장에서.', style: F.inter(size: 9.5, color: C.textDim, w: FontWeight.w300, h: 1.45)),
              ]),
            ),
            const SizedBox(width: 8),
            Text(_s.ptPendingForMe > 0 ? '요청 ${_s.ptPendingForMe}건 ›' : '관리 ›', style: F.inter(size: 9.5, color: C.goldBright)),
          ]),
        ),
        const SectHead('운영자 전용 서비스', more: '헬스장 창업·운영', top: 22),
        FlexGrid(
          columns: 2, ratio: 1.15, hSpacing: 10, vSpacing: 10,
          children: [
            svc('🔄', '중고 기구 거래', '안 쓰는 기구 판매 & 검수된 중고 매물 보기', '매물 보기 ›', B2BPage.used),
            svc('📊', '운영 대시보드', '회원·매출·기구 A/S를 한눈에 관리', '대시보드 ›', B2BPage.dash),
            svc('🏗️', '인테리어·시공', '바닥·거울·조명·동선 설계 · 턴키 시공', '견적 문의 ›', B2BPage.quote),
            svc('🧑‍🏫', 'PT·트레이너 채용', '검증된 트레이너 매칭 · 채용 공고 등록', '채용 의뢰 ›', B2BPage.quote),
          ],
        ),
      ],
    );
  }

  Widget _b2bForm() {
    Widget fg(String label, Widget child, {bool req = false}) => Padding(
          padding: const EdgeInsets.only(bottom: 17),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text.rich(TextSpan(children: [
              TextSpan(text: label, style: F.inter(size: 10.5, color: C.textDim, ls: .02)),
              if (req) TextSpan(text: ' *', style: F.inter(size: 10.5, color: C.cHigh)),
            ])),
            const SizedBox(height: 7),
            child,
          ]),
        );
    final errors = _f.showErrors ? quoteErrors((name: _f.name.text, bizNo: _f.bizNo.text, contact: _f.contact.text)) : const <String, String>{};
    Widget err(String k) => errors[k] == null ? const SizedBox.shrink() : Padding(padding: const EdgeInsets.only(top: 6), child: Text(errors[k]!, style: F.inter(size: 10, color: C.cHigh)));
    Widget input(String hint, TextEditingController c, {int lines = 1, String? field, TextInputType? type}) => TextField(
          controller: c,
          maxLines: lines,
          keyboardType: type,
          onChanged: field == null || !_f.showErrors ? null : (_) => setState(() {}),
          style: F.inter(size: 12.5),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: F.inter(size: 12.5, color: C.textFaint),
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: errors.containsKey(field) ? C.cHigh : C.hairlineSoft)),
            focusedBorder: const OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: C.gold)),
          ),
        );
    Widget chips(List<String> items, bool Function(String) isOn, void Function(String) tap) => Wrap(spacing: 8, runSpacing: 8, children: [
          for (final c in items)
            GestureDetector(
              onTap: () => setState(() => tap(c)),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
                decoration: BoxDecoration(border: Border.all(color: isOn(c) ? C.gold : C.hairlineSoft), gradient: isOn(c) ? softGold(.13) : null),
                child: Text(c, style: F.inter(size: 11, color: isOn(c) ? C.ivory : C.textDim)),
              ),
            ),
        ]);
    return ScreenFrame(
      header: StepTitle(eyebrow: '← 전용관', onBack: () => _s.goB2B(B2BPage.home), title: '사업자 인증 · 견적 요청', titleSize: 22, desc: '정보를 남겨주시면 전담 매니저가 도매 견적과 함께 연락드려요.'),
      footer: [
        GoldButton('견적·상담 신청하기', upper: false, onTap: () {
          final e = quoteErrors((name: _f.name.text, bizNo: _f.bizNo.text, contact: _f.contact.text));
          if (e.isNotEmpty) {
            setState(() => _f.showErrors = true);
            _s.toast('빨간 칸을 확인해 주세요 · ${e.values.first}');
            return;
          }
          _f.reset(); // 접수했으면 다음 요청은 빈 양식부터
          _s.goB2B(B2BPage.quoteDone);
        }),
      ],
      children: [
        if (_f.cart.isNotEmpty)
          fg('견적 담은 기구 (${_f.cart.length}종)', chips(_f.cart.toList(), (_) => true, (c) => _f.cart.remove(c))),
        fg('상호명', Column(crossAxisAlignment: CrossAxisAlignment.start, children: [input('예: 스틸핏 강남점', _f.name, field: 'name'), err('name')]), req: true),
        fg('사업자등록번호', Column(crossAxisAlignment: CrossAxisAlignment.start, children: [input('000-00-00000', _f.bizNo, field: 'bizNo', type: TextInputType.number), err('bizNo')]), req: true),
        fg('대표자명 · 연락처', Column(crossAxisAlignment: CrossAxisAlignment.start, children: [input('홍길동 · 010-0000-0000', _f.contact, field: 'contact', type: TextInputType.text), err('contact')]), req: true),
        fg('매장 주소', input('서울 강남구 …', _f.addr)),
        fg('오픈 유형', chips(['신규 오픈', '리뉴얼', '증설'], (c) => c == fOpen, (c) => fOpen = c), req: true),
        fg('매장 규모', chips(['~30평', '30~60평', '60~100평', '100평+'], (c) => c == fSize, (c) => fSize = c)),
        fg('관심 품목 (중복 선택)', chips(['파워랙', '셀렉토라이즈드', '유산소', '프리웨이트', '인테리어', '중고거래'], fItems.contains, (c) => fItems.contains(c) ? fItems.remove(c) : fItems.add(c))),
        fg('요청 사항', input('예산·희망 납기·필요 대수 등을 적어주세요', _f.note, lines: 3)),
      ],
    );
  }

  Widget _b2bDone() => ScreenFrame(
        header: const StepTitle(eyebrow: 'Submitted'),
        footer: [GoldButton('전용관으로 돌아가기', upper: false, onTap: () => _s.goB2B(B2BPage.home))],
        children: const [
          ConfirmHero('견적 요청이 접수됐어요', '사업자 인증 확인 후, 전담 매니저가\n영업일 1일 내 도매 견적과 함께 연락드립니다.'),
          DetailList([
            ('접수번호', 'WW-B2B-20260811-014'),
            ('담당', 'B2B 담당 매니저'),
            ('예상 회신', '영업일 1일 이내'),
          ]),
          HintCard('사업자 인증이 완료되면', '전용관 도매가·리스/할부 견적을 앱에서 바로 확인할 수 있어요.', top: 16),
        ],
      );

  /* ================= 중고 기구 거래 ================= */
  Widget _used() {
    final list = usedCat == '전체' ? usedItems : usedItems.where((i) => i.cat == usedCat).toList();
    return ScreenFrame(
      header: StepTitle(eyebrow: '← 전용관', onBack: () => _s.goB2B(B2BPage.home), title: '중고 기구 거래', titleSize: 22, desc: '검수·등급 인증된 상업용 중고 기구를 사고팔아요.'),
      footer: [GoldButton('＋ 내 기구 팔기 (무료 검수 신청)', upper: false, onTap: () => _s.goB2B(B2BPage.quote))],
      children: [
        ChipRow(items: usedCats, selected: usedCat, onSelect: (v) => setState(() => usedCat = v)),
        SectHead(usedCat == '전체' ? '전체 매물' : usedCat, more: '${list.length}건', top: 12),
        for (final i in list)
          Box(
            onTap: () => _s.toast('${i.name} 판매자와 채팅을 시작해요'),
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              EmojiTile(i.em, size: 62, font: 28, badge: i.st == 'hold' ? '예약중' : '판매중', badgeColor: i.st == 'hold' ? C.cHigh : C.cLow),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(i.name, style: F.inter(size: 12.5, w: FontWeight.w500)),
                  const SizedBox(height: 4),
                  Text(i.cond, style: F.inter(size: 9.5, color: C.textDim, w: FontWeight.w300)),
                  const SizedBox(height: 5),
                  Text('📍 ${i.loc}', style: F.inter(size: 9, color: C.textFaint)),
                  const SizedBox(height: 7),
                  Text.rich(TextSpan(children: [
                    TextSpan(text: won(i.price), style: F.gnum(size: 15)),
                    TextSpan(text: '  ${won(i.was)}', style: F.inter(size: 9, color: C.textFaint).copyWith(decoration: TextDecoration.lineThrough)),
                  ])),
                ]),
              ),
              Tag(i.grade, color: C.goldBright, border: C.goldDim, size: 8.5),
            ]),
          ),
      ],
    );
  }

  /* ================= 운영 대시보드 ================= */
  Widget _dash() {
    Widget kpi(String l, String v, String u, String d, bool up) => Box(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(l, style: F.inter(size: 9.5, color: C.textDim)),
            const SizedBox(height: 5),
            Text.rich(TextSpan(children: [TextSpan(text: v, style: F.gnum(size: 22)), TextSpan(text: u, style: F.inter(size: 9, color: C.textFaint))])),
            const SizedBox(height: 5),
            Text(d, style: F.inter(size: 9, color: up ? C.cLow : C.cHigh)),
          ]),
        );
    Widget asRow(String e, String t, String d, String st, Color c) => Divided(
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Row(children: [
            Text(e, style: const TextStyle(fontSize: 20)),
            const SizedBox(width: 11),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(t, style: F.inter(size: 11.5)),
                const SizedBox(height: 2),
                Text(d, style: F.inter(size: 9, color: C.textFaint)),
              ]),
            ),
            Tag(st, color: c, border: c.op(.42), size: 9),
          ]),
        );
    const bars = [
      (month: '3월', ratio: .52), (month: '4월', ratio: .61), (month: '5월', ratio: .58),
      (month: '6월', ratio: .72), (month: '7월', ratio: .80), (month: '8월', ratio: .92),
    ];
    return ScreenFrame(
      header: StepTitle(eyebrow: '← 전용관', onBack: () => _s.goB2B(B2BPage.home), title: '운영 대시보드', titleSize: 22, desc: '스틸핏 강남점 · 2026년 8월'),
      footer: [
        GoldButton('🛠️ A/S 접수하기', upper: false, onTap: () => _s.toast('A/S 접수가 B2B 담당 매니저에게 전달됐어요')),
        GoldButton('회원 관리 열기', ghost: true, upper: false, margin: const EdgeInsets.only(top: 10), onTap: () => _s.toast('회원 관리 화면은 개발 버전에서 연결돼요')),
      ],
      children: [
        FlexGrid(
          columns: 2, ratio: 1.75, hSpacing: 10, vSpacing: 10,
          children: [
            kpi('이번 달 매출', '3,240', ' 만원', '▲ 12% vs 전월', true),
            kpi('활성 회원', '412', ' 명', '▲ 23명 순증', true),
            kpi('이번 달 신규', '38', ' 명', '▲ 9 vs 전월', true),
            kpi('만료 예정(7일)', '17', ' 명', '재등록 유도 필요', false),
          ],
        ),
        const SectHead('최근 6개월 매출', more: '만원', top: 20),
        SizedBox(
          height: 112,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (int i = 0; i < bars.length; i++)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3.5),
                  child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                    Container(
                      height: 96 * bars[i].ratio,
                      decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: i == bars.length - 1 ? const [C.goldBright, C.gold] : const [C.goldBright, C.goldDim])),
                    ),
                    const SizedBox(height: 4),
                    Text(bars[i].month, style: F.inter(size: 8, color: C.textFaint)),
                  ]),
                ),
              ),
          ]),
        ),
        const SectHead('기구 A/S 현황', more: '전체 42대', top: 14),
        asRow('🏃', '트레드밀 #3', '구동벨트 마모 · 점검 권장', '점검필요', C.cMid),
        asRow('🔩', '케이블 크로스오버 #1', '케이블 교체 수리 진행 중 (D-2)', '수리중', C.cHigh),
        asRow('🦵', '레그프레스 #2', '최근 점검 완료 · 정상', '정상', C.cLow),
        asRow('🏋️', '스미스머신 #1', '정기 점검 D-9', '정상', C.cLow),
        const HintCard('점검필요 1건 · 수리중 1건.', 'A/S는 구매처에서 무상 접수돼요.', top: 16),
        ..._gearExposure(),
      ],
    );
  }

  /// 대시보드: 기구 매칭 노출 상태와 회원 제보
  List<Widget> _gearExposure() {
    final server = _s.operators.ready;
    final gym = server ? _s.operatedGyms.firstOrNull : AppState.myGym;
    if (gym == null) {
      return [
        const SectHead('기구 매칭 노출', more: '운영자 신청', top: 20),
        Box(
          onTap: () => _s.goB2B(B2BPage.gear),
          border: C.goldDim,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          child: Row(children: [
            Expanded(child: Text('운영자로 확인되면 우리 헬스장 보유 기구를 직접 등록할 수 있어요', style: F.inter(size: 11.5, h: 1.4))),
            const SizedBox(width: 8),
            Text('신청 ›', style: F.inter(size: 9.5, color: C.goldBright)),
          ]),
        ),
      ];
    }
    final registered = _s.operatorGear.containsKey(gym) || (server && Catalog.current.operatorGyms.contains(gym));
    final r = _s.gearReportCount(gym);
    final reports = r.present + r.missing == 0 ? '회원 제보 없음' : '회원 확인 ${r.present}건 · 없음 제보 ${r.missing}건';
    return [
      SectHead('기구 매칭 노출', more: registered ? '운영자 등록' : '확인 필요', top: 20),
      Box(
        onTap: () => _s.goB2B(B2BPage.gear),
        border: registered ? C.hairlineSoft : C.goldDim,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(children: [
          const Text('🏋️', style: TextStyle(fontSize: 20)),
          const SizedBox(width: 11),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('보유 기구 ${_s.listedGear(gym).length}대 · 기구 사진 검색에 노출 중', style: F.inter(size: 11.5)),
              const SizedBox(height: 2),
              Text(registered ? reports : '제휴 데이터 기준 · 확인하고 "운영자 등록" 받기 · $reports', style: F.inter(size: 9, color: C.textFaint, h: 1.4)),
            ]),
          ),
          const SizedBox(width: 8),
          Text('관리 ›', style: F.inter(size: 9.5, color: C.goldBright)),
        ]),
      ),
    ];
  }

  /* ================= 보유 기구 등록 ================= */
  // 서버에 연결되면 (N7-2) 카카오 회원 → 운영자 신청 → 운영팀 승인 → 승인된 헬스장의 기구를 서버에 등록 (모든 회원에게 바로).
  // 서버 연결 전(웹 데모·테스트)은 예전처럼 데모 헬스장을 이 기기에만 등록한다.
  bool _saving = false;

  StepTitle _gearHeader(String desc) => StepTitle(eyebrow: '← 전용관', onBack: () => _s.goB2B(B2BPage.home), title: '보유 기구 등록', titleSize: 22, desc: desc);

  Widget _gymGear() {
    if (!_s.operators.ready) return _gearEditor(AppState.myGym, server: false);
    const desc = '승인된 운영자가 등록한 기구는 모든 회원의 헬스장 찾기(기구 사진 검색)에 바로 반영돼요.';
    if (!_s.member) {
      return ScreenFrame(
        header: _gearHeader(desc),
        footer: [GoldButton(_s.kakao.available ? '카카오로 로그인' : '카카오 로그인 준비 중', upper: false, onTap: _s.kakao.available ? _s.loginKakao : null)],
        children: const [
          HintCard('카카오 회원만 운영자 신청을 할 수 있어요.', '로그인하고 운영자 신청을 보내면 짐파인드 운영팀이 사업자등록증이나 전화로 헬스장 운영자인지 확인한 뒤 승인해 드려요.', top: 0),
        ],
      );
    }
    if (!_s.operatorLoaded) {
      if (!_s.operatorLoading && _s.operatorError == null) WidgetsBinding.instance.addPostFrameCallback((_) => _s.loadOperator());
      return ScreenFrame(header: _gearHeader(desc), children: [
        if (_s.operatorError == null)
          Padding(padding: const EdgeInsets.only(top: 30), child: Center(child: Text('운영자 정보를 불러오는 중…', style: F.inter(size: 12, color: C.textDim))))
        else ...[
          HintCard('불러오지 못했어요.', _s.operatorError!, top: 0),
          const SizedBox(height: 14),
          LineButton('다시 시도', onTap: _s.loadOperator),
        ],
      ]);
    }
    final operated = _s.operatedGyms;
    if (operated.isEmpty || _f.opApply) return _operatorApply(desc, hasGym: operated.isNotEmpty);
    final gym = operated.contains(_f.opGym) ? _f.opGym! : operated.first;
    return _gearEditor(gym, server: true, operated: operated);
  }

  /// 운영자 신청서 + 내 신청 상태
  Widget _operatorApply(String desc, {required bool hasGym}) {
    final apps = [for (final a in _s.operatorApps) if (a.status != OperatorStatus.approved) a];
    final errors = <String, String>{
      if (_f.opShowErrors && _f.opApplyGym == null) 'gym': '헬스장을 골라 주세요',
      if (_f.opShowErrors && !bizNoValid(_f.opBiz.text)) 'biz': '사업자등록번호 10자리를 확인해 주세요',
      if (_f.opShowErrors && !hasPhone(_f.opContact.text)) 'contact': '연락 가능한 전화번호를 적어 주세요 (예: 김대표 010-1234-5678)',
    };
    Widget err(String k) => errors[k] == null ? const SizedBox.shrink() : Padding(padding: const EdgeInsets.only(top: 6), child: Text(errors[k]!, style: F.inter(size: 10, color: C.cHigh)));
    Widget input(String hint, TextEditingController c, {String? field, TextInputType? type, int lines = 1}) => TextField(
          controller: c,
          maxLines: lines,
          keyboardType: type,
          onChanged: _f.opShowErrors ? (_) => setState(() {}) : null,
          style: F.inter(size: 12.5),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: F.inter(size: 12.5, color: C.textFaint),
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
            enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: errors.containsKey(field) ? C.cHigh : C.hairlineSoft)),
            focusedBorder: const OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: C.gold)),
          ),
        );
    Widget label(String t, {bool req = true}) => Padding(
          padding: const EdgeInsets.only(top: 16, bottom: 7),
          child: Text.rich(TextSpan(children: [
            TextSpan(text: t, style: F.inter(size: 10.5, color: C.textDim, ls: .02)),
            if (req) TextSpan(text: ' *', style: F.inter(size: 10.5, color: C.cHigh)),
          ])),
        );

    Future<void> submit() async {
      setState(() => _f.opShowErrors = true);
      final ok = _f.opApplyGym != null && bizNoValid(_f.opBiz.text) && hasPhone(_f.opContact.text);
      if (!ok || _saving) return;
      setState(() => _saving = true);
      final error = await _s.applyOperator(gym: _f.opApplyGym!, businessNo: _f.opBiz.text, contact: _f.opContact.text.trim(), note: _f.opNote.text.trim());
      if (!mounted) return;
      setState(() {
        _saving = false;
        if (error == null) _f.resetOperatorForm();
      });
      if (error != null) _s.toast(error);
    }

    return ScreenFrame(
      header: _gearHeader(desc),
      footer: [GoldButton(_saving ? '보내는 중…' : '운영자 신청 보내기', upper: false, onTap: _saving ? null : submit)],
      children: [
        if (hasGym)
          Align(
            alignment: Alignment.centerLeft,
            child: TapArea(
              onTap: () => setState(() => _f.opApply = false),
              label: '내 헬스장 보유 기구로 돌아가기',
              minSize: 36,
              alignment: Alignment.centerLeft,
              child: Text('← 내 헬스장 보유 기구', style: F.inter(size: 11.5, color: C.gold)),
            ),
          ),
        for (final a in apps)
          Box(
            margin: const EdgeInsets.only(bottom: 8),
            border: a.status == OperatorStatus.pending ? C.goldDim : C.hairlineSoft,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(_s.gymById(a.gymId)?.name ?? a.gymId, style: F.inter(size: 12.5, w: FontWeight.w500))),
                Text(a.status.label, style: F.inter(size: 10.5, color: a.status == OperatorStatus.pending ? C.goldBright : C.cHigh)),
              ]),
              const SizedBox(height: 4),
              Text(
                switch (a.status) {
                  OperatorStatus.pending => '짐파인드 운영팀이 사업자등록증·전화로 확인하고 있어요. 승인되면 이 화면에서 기구를 등록할 수 있어요.',
                  _ => '사유: ${a.reason ?? '-'} · 내용을 고쳐 다시 신청할 수 있어요.',
                },
                style: F.inter(size: 10, color: C.textDim, h: 1.45),
              ),
            ]),
          ),
        HintCard(
          '헬스장 운영자 신청.',
          '운영자로 확인되면 우리 헬스장의 보유 기구를 직접 등록할 수 있고, 모든 회원에게 "운영자 등록" 표시로 보여요. 사업자등록증 사본을 gymvia.cs@gmail.com 으로 보내 주시면 더 빨리 확인돼요.',
          top: apps.isEmpty ? 0 : 10,
        ),
        label('헬스장'),
        Wrap(runSpacing: 8, children: [
          for (final g in gyms)
            SelChip(g.name, on: _f.opApplyGym == g.name, onTap: () => setState(() => _f.opApplyGym = g.name)),
        ]),
        err('gym'),
        label('사업자등록번호'),
        input('숫자 10자리 (예: 123-45-67890)', _f.opBiz, field: 'biz', type: TextInputType.number),
        err('biz'),
        label('담당자 · 연락처'),
        input('이름과 전화번호 (확인 전화용)', _f.opContact, field: 'contact', type: TextInputType.text),
        err('contact'),
        label('메모', req: false),
        input('직책, 연락 가능한 시간 등 (선택)', _f.opNote, lines: 2),
        const SizedBox(height: 10),
        Text('사업자등록번호와 연락처는 운영자 확인에만 쓰고 다른 회원에게 보이지 않아요.', style: F.inter(size: 9.5, color: C.textFaint, h: 1.45)),
      ],
    );
  }

  Widget _gearEditor(String gym, {required bool server, List<String> operated = const []}) {
    if (_f.gearDraftGym != gym) {
      _f.gearDraft = null;
      _f.gearDraftGym = gym;
    }
    final current = _s.listedGear(gym).toSet();
    final draft = _f.gearDraft ??= {...current};
    final onDevice = _s.operatorGear.containsKey(gym);
    final registered = server ? Catalog.current.operatorGyms.contains(gym) && !onDevice : onDevice;
    final changed = draft.length != current.length || !draft.containsAll(current);
    final canSave = draft.isNotEmpty && (changed || !registered) && !_saving;
    final missing = _s.gearReportCount(gym).missing;

    void toggle(String id) => setState(() => draft.contains(id) ? draft.remove(id) : draft.add(id));
    Future<void> save() async {
      if (!server) {
        _s.registerGymGear(gym, draft);
        setState(() => _f.gearDraft = null);
        return;
      }
      setState(() => _saving = true);
      final ok = await _s.saveOperatorGear(gym, draft);
      if (!mounted) return;
      setState(() {
        _saving = false;
        if (ok) _f.gearDraft = null;
      });
    }

    Widget tile(GearModel m) {
      final on = draft.contains(m.id);
      final missing = _s.reportCount(gym, m.id).missing;
      return Box(
        onTap: () => toggle(m.id),
        margin: const EdgeInsets.only(bottom: 8),
        border: on ? C.gold : C.hairlineSoft,
        gradient: on ? softGold(.10) : null,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Semantics(
          checked: on,
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(m.brandLine.toUpperCase(), style: F.inter(size: 9, color: C.gold, ls: .12, w: FontWeight.w500)),
                const SizedBox(height: 3),
                Text(m.nameKo, style: F.inter(size: 12.5, w: FontWeight.w500)),
                if (missing > 0) ...[
                  const SizedBox(height: 3),
                  Text('회원 $missing명이 "없어요"라고 알려 왔어요', style: F.inter(size: 9.5, color: C.cHigh)),
                ],
              ]),
            ),
            Icon(on ? Icons.check_box : Icons.check_box_outline_blank, size: 19, color: on ? C.goldBright : C.textFaint),
          ]),
        ),
      );
    }

    final (hintBold, hintRest) = switch ((server, registered)) {
      (true, true) => ('운영자 등록 완료.', '모든 회원에게 "운영자 등록" 표시로 보여요. 기구가 바뀌면 언제든 고쳐 주세요 — 저장하면 바로 반영돼요.'),
      (true, false) => ('승인된 운영자예요.', '저장하면 모든 회원의 헬스장 찾기에 바로 반영되고 "운영자 등록" 표시가 붙어요.'),
      (false, true) => ('운영자 등록 완료.', '회원에게 "운영자 등록" 표시로 보여요. 기구가 바뀌면 언제든 고쳐 주세요.'),
      (false, false) => ('아직 운영자 확인 전이에요.', '지금은 제휴 데이터 기준으로 노출돼요. 확인하고 저장하면 "운영자 등록" 표시가 붙어요.'),
    };
    return ScreenFrame(
      header: _gearHeader('$gym · 등록한 기구는 회원의 헬스장 찾기(기구 사진 검색)에 바로 반영돼요.'),
      footer: [
        GoldButton(
          _saving ? '저장하는 중…' : canSave ? '저장하고 매칭에 반영 (${draft.length}대)' : (draft.isEmpty ? '기구를 1대 이상 골라 주세요' : '등록된 내용과 같아요'),
          upper: false,
          onTap: canSave ? save : null,
        ),
      ],
      children: [
        if (operated.length > 1) ...[
          Wrap(runSpacing: 8, children: [
            for (final g in operated) SelChip(g, on: g == gym, onTap: () => setState(() => _f.opGym = g)),
          ]),
          const SizedBox(height: 12),
        ],
        HintCard(hintBold, hintRest, top: 0),
        if (server && onDevice) const HintCard('이 휴대폰에만 저장해 둔 목록을 불러왔어요.', '저장하면 서버에 등록돼 모든 회원에게 반영돼요.', top: 10),
        if (missing > 0) HintCard('회원 제보 $missing건.', '"없어요" 제보가 있는 기구는 확인 후 다시 저장해 주세요. 저장하면 제보는 처리 완료돼요.', top: 10),
        for (final c in GearCategory.values) ...[
          SectHead(c.label, more: '${gearCatalog.where((m) => m.category == c && draft.contains(m.id)).length}대 선택', top: 18),
          for (final m in gearCatalog.where((m) => m.category == c)) tile(m),
        ],
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerLeft,
          child: TapArea(
            onTap: () => _s.toast('기구 추가 요청이 짐파인드 운영팀에 전달됐어요'),
            label: '목록에 없는 기구 추가 요청',
            minSize: 36,
            alignment: Alignment.centerLeft,
            child: Text('목록에 없는 기구 추가 요청 ›', style: F.inter(size: 11.5, color: C.gold)),
          ),
        ),
        if (server)
          Align(
            alignment: Alignment.centerLeft,
            child: TapArea(
              onTap: () => setState(() => _f.opApply = true),
              label: '다른 헬스장 운영자 신청',
              minSize: 36,
              alignment: Alignment.centerLeft,
              child: Text('다른 헬스장 운영자 신청 ›', style: F.inter(size: 11.5, color: C.gold)),
            ),
          ),
      ],
    );
  }
}
