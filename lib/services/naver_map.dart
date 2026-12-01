// 네이버 지도(NCP Maps) 준비 상태. 준비되지 않았거나 인증에 실패하면 [GymMap]이 OpenStreetMap을 쓴다.
//
// flutter_naver_map은 Android·iOS 전용이고 dart:io를 쓰므로 웹에서는 빈 구현을 쓴다.
import 'package:flutter/foundation.dart';

export 'naver_map_stub.dart' if (dart.library.io) 'naver_map_io.dart';

/// NCP Maps Client ID. 앱에 들어가는 공개 값이며 콘솔에 등록한 앱(kr.gymvia.app)에서만 동작한다.
/// Client Secret은 앱·저장소에 넣지 않는다.
const naverMapClientId = 'xdoh7ca30s';

/// true일 때만 네이버 지도를 그린다
final ValueNotifier<bool> naverMapReady = ValueNotifier(false);
