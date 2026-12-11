// 회원의 기구 제보("이 헬스장에 이 기구가 있어요/없어요")를 모든 사용자와 공유하는 저장소.
//
// 앱은 우리 서버(네이버클라우드) 구현 [NcpGearCloud](gear_cloud_ncp.dart), 테스트는 메모리 구현을 쓴다.
// (1.0.3~2.14.0은 Firebase Firestore를 썼고, 2.15.0(N4)에서 바꿨다 — 제보는 옮기지 않고 각 기기가 다시 올림, A안)
// 운영자 보유 기구 등록은 운영자 인증(사업자 확인 등)이 생기기 전까지 공유하지 않는다
// — 누구나 B2B 화면을 열 수 있어서, 공유하면 아무나 헬스장 기구 목록을 바꿀 수 있기 때문.

/// 회원 제보 한 건. 다른 회원의 [uid]는 서버가 알려 주지 않으므로 내 것인지만 구분된다.
typedef CloudReport = ({String uid, String gym, String gear, bool present, DateTime? at});

/// 공유 저장소
abstract class GearCloud {
  /// 이 기기(익명 사용자)의 id
  String get uid;

  /// 모든 회원의 제보. 바뀔 때마다 전체를 다시 보낸다.
  Stream<List<CloudReport>> watch();

  /// 내 제보 (같은 헬스장·기구면 덮어씀)
  Future<void> report(String gym, String gear, {required bool present});

  /// 서버에 올린 내 제보를 모두 지운다 (개인정보 삭제 요청). 지운 개수를 돌려준다.
  Future<int> deleteMine();
}
