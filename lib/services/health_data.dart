// 워치 연동 — Android Health Connect에서 걸음·심박·활동 칼로리·운동 기록을 읽기만 한다.
// 갤럭시워치는 삼성 헬스 → Health Connect 동기화를 켜면 들어온다. 읽은 값은 저장하거나 서버로 보내지 않는다.
import '../data/watch.dart';
import 'health_data_stub.dart' if (dart.library.io) 'health_data_io.dart' as impl;

abstract class HealthSource {
  Future<HealthState> state();

  /// Play 스토어의 Health Connect 설치 화면 열기 (Android 9~13)
  Future<void> install();

  /// Health Connect 권한 창. 하나라도 허용됐으면 true.
  Future<bool> connect();

  /// 오늘 기록 읽기. 허용되지 않은 항목은 null.
  Future<WatchToday> read(DateTime now);
}

/// 지금 쓰는 출처 (테스트에서 바꿔 끼움)
HealthSource healthSource = impl.platformHealth();
