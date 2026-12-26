import 'dart:typed_data';

import '../data/equipment.dart';
import 'ai_service.dart';

/// 인식 후보 하나: 기구 모델과 확신도(0~1)
typedef GearCandidate = ({GearModel model, double confidence});

/// 기구 사진 → 후보 목록(확신도 높은 순). 사용자가 후보 중에서 고르거나 직접 찾는다.
///
/// 서버 AI가 켜져 있으면 [AiGearRecognizer], 아니면 [DemoGearRecognizer] ([AppState.gearRecognizer]).
/// 어느 쪽이든 후보 확인 화면은 그대로 — 회원이 고른다.
abstract interface class GearRecognizer {
  /// true면 화면에 "데모 후보"라고 표시한다.
  bool get isDemo;
  Future<List<GearCandidate>> recognize(Uint8List image, String mediaType);
}

/// AI 연결 전 데모: 사진과 관계없이 정해진 후보를 돌려준다 (분석 화면 연출과 맞춰 잠시 기다림).
class DemoGearRecognizer implements GearRecognizer {
  final Duration delay;
  const DemoGearRecognizer({this.delay = const Duration(milliseconds: 2800)});

  @override
  bool get isDemo => true;

  @override
  Future<List<GearCandidate>> recognize(Uint8List image, String mediaType) async {
    await Future<void>.delayed(delay);
    return [
      (model: gearById('hs-pl-pulldown'), confidence: .82),
      (model: gearById('newtech-pulldown'), confidence: .41),
      (model: gearById('hs-sel-pulldown'), confidence: .23),
    ];
  }
}

/// 서버 AI (POST /ai/gear → 사설 서버의 SigLIP 2 판단, 2026-12-26 4차 시험 85%) — 카탈로그에 있는 기구만 후보로.
/// 실패는 [AiException] 그대로 (화면이 안내 + 직접 찾기).
class AiGearRecognizer implements GearRecognizer {
  final AiService ai;
  const AiGearRecognizer(this.ai);

  @override
  bool get isDemo => false;

  @override
  Future<List<GearCandidate>> recognize(Uint8List image, String mediaType) async {
    final r = await ai.gear(image, mediaType);
    final byId = {for (final g in gearCatalog) g.id: g};
    return [
      for (final c in r.candidates)
        if (byId[c.id] case final m?) (model: m, confidence: c.confidence),
    ];
  }
}
