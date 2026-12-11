// 실행할 때 서버에서 기준 데이터(GET /catalog)와 앱 설정·공지(GET /app-config)를 받아 AppState에 반영한다 (N4).
// 실패하면 지금 데이터(앱에 넣은 CSV 또는 지난번에 받은 판)를 그대로 쓴다.
import 'package:flutter/foundation.dart';

import '../data/app_config.dart';
import '../data/catalog.dart';
import '../state/app_state.dart';
import 'gear_cloud_ncp.dart';

Future<void> syncFromServer(GymviaApi api, AppState s) async {
  try {
    // 가진 판 번호를 보내면 서버는 더 새로울 때만 전체를 보낸다
    final c = await api.call('GET', '/catalog', query: {'version': '${Catalog.current.version}'});
    if (c['changed'] == true) s.applyCatalog(c);
  } catch (e) {
    debugPrint('기준 데이터를 받지 못했어요: $e');
  }
  try {
    s.applyServerConfig(ServerConfig.fromJson(await api.call('GET', '/app-config')));
  } catch (e) {
    debugPrint('앱 설정을 받지 못했어요: $e');
  }
}
