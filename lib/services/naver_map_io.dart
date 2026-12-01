import 'package:flutter/foundation.dart';
import 'package:flutter_naver_map/flutter_naver_map.dart';

import 'naver_map.dart';

/// 네이버 지도 초기화. 콘솔에 Android 앱만 등록했으므로 Android에서만 쓴다.
/// 실패하면 조용히 OpenStreetMap을 쓴다.
Future<void> initNaverMap() async {
  if (defaultTargetPlatform != TargetPlatform.android) return;
  try {
    await FlutterNaverMap().init(
      clientId: naverMapClientId,
      onAuthFailed: (e) {
        debugPrint('네이버 지도 인증 실패 → OpenStreetMap 사용: $e');
        naverMapReady.value = false;
      },
    );
    naverMapReady.value = true;
  } catch (e) {
    debugPrint('네이버 지도를 준비하지 못해 OpenStreetMap을 씁니다: $e');
  }
}
