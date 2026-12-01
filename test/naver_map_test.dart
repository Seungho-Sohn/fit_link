// 네이버 지도를 쓸 수 없으면 OpenStreetMap으로 그린다 (실제 네이버 지도는 기기에서 확인).
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:latlong2/latlong.dart';

import 'package:fit_link/services/location.dart';
import 'package:fit_link/services/naver_map.dart';
import 'package:fit_link/widgets/gym_map.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);
  tearDown(() {
    naverMapReady.value = false;
    debugDefaultTargetPlatformOverride = null;
  });

  Future<void> open(WidgetTester t) async {
    await t.pumpWidget(MaterialApp(
        home: Scaffold(body: GymMap(me: gangnamStation, meIsReal: false, pins: const [(id: 'a', pos: LatLng(37.5009, 127.0368), label: 'A')], onSelect: (_) {}, showTiles: false)),
      ));
    await t.pump(); // 지도 크기가 정해진 뒤 핀이 그려진다
  }

  testWidgets('준비되지 않았으면 OpenStreetMap', (t) async {
    expect(naverMapReady.value, isFalse);
    await open(t);
    expect(find.byType(FlutterMap), findsOneWidget);
    expect(find.byType(GymMapPin), findsNWidgets(2)); // 내 위치 + 헬스장
  });

  testWidgets('showTiles가 false면(테스트) 준비됐어도 네이버 지도를 띄우지 않는다', (t) async {
    naverMapReady.value = true;
    await open(t);
    expect(find.byType(FlutterMap), findsOneWidget);
  });

  testWidgets('Android가 아니거나 초기화에 실패하면 준비 상태가 되지 않는다', (t) async {
    for (final p in [TargetPlatform.windows, TargetPlatform.iOS, TargetPlatform.android]) {
      debugDefaultTargetPlatformOverride = p;
      await t.runAsync(initNaverMap); // 테스트에는 플러그인이 없어 Android에서도 실패한다
      expect(naverMapReady.value, isFalse, reason: '$p');
    }
    debugDefaultTargetPlatformOverride = null;
  });
}
