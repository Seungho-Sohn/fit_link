import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../services/naver_map.dart';
import '../theme.dart';
import 'gym_map_naver_stub.dart' if (dart.library.io) 'gym_map_naver.dart';

/// 지도 위 헬스장 핀
typedef GymPin = ({String id, LatLng pos, String label});

/// 내 위치와 헬스장 핀을 그리는 지도. Android 앱은 네이버 지도, 웹과 네이버 지도를 쓸 수 없을 때는 OpenStreetMap.
///
/// OSM 공개 타일 서버는 개발·소량 사용용이다(타일 사용 정책). 웹을 실서비스로 쓰려면
/// 타일 제공 업체(또는 네이버 웹 지도)로 바꿔야 한다 — [tileUrl]만 바꾸면 된다.
class GymMap extends StatelessWidget {
  final LatLng me;
  final bool meIsReal;
  final List<GymPin> pins;
  final String? selectedId;
  final ValueChanged<String> onSelect;

  /// 테스트에서는 false (네트워크로 타일을 받지 않음)
  final bool showTiles;
  final double height;

  static const tileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  const GymMap({
    super.key,
    required this.me,
    required this.meIsReal,
    required this.pins,
    required this.onSelect,
    this.selectedId,
    this.showTiles = true,
    this.height = 390,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: naverMapReady,
      builder: (context, ready, _) => ready && showTiles
          ? Container(
              height: height,
              decoration: BoxDecoration(border: Border.all(color: C.hairlineSoft)),
              child: NaverGymMap(me: me, meIsReal: meIsReal, pins: pins, selectedId: selectedId, onSelect: onSelect),
            )
          : _osm(context),
    );
  }

  Widget _osm(BuildContext context) {
    // 핀 = 이름표 + 다이아몬드. 이름표는 글자 배율만큼 커지므로 마커 크기도 맞춰 키운다.
    final ts = MediaQuery.textScalerOf(context);
    final pinH = 28 + ts.scale(16), pinW = ts.scale(150);
    return Container(
      height: height,
      decoration: BoxDecoration(border: Border.all(color: C.hairlineSoft)),
      child: ClipRect(
        child: FlutterMap(
          options: MapOptions(
            backgroundColor: const Color(0xFF131109),
            initialCameraFit: CameraFit.coordinates(
              coordinates: [me, for (final p in pins) p.pos],
              padding: const EdgeInsets.fromLTRB(70, 60, 70, 40),
              maxZoom: 16,
            ),
            interactionOptions: const InteractionOptions(flags: InteractiveFlag.all & ~InteractiveFlag.rotate),
          ),
          children: [
            if (showTiles)
              TileLayer(
                urlTemplate: tileUrl,
                userAgentPackageName: 'kr.gymvia.app',
                tileBuilder: darkModeTileBuilder, // 앱의 어두운 테마에 맞춰 반전
              ),
            MarkerLayer(
              alignment: Alignment.topCenter, // 핀 끝이 좌표를 가리키도록 마커 전체를 좌표 위에
              markers: [
                Marker(point: me, width: ts.scale(90), height: pinH, child: GymMapPin(meIsReal ? '내 위치' : '강남역 (기본)', me: true)),
                for (final p in pins)
                  Marker(
                    point: p.pos,
                    width: pinW,
                    height: pinH,
                    child: GestureDetector(onTap: () => onSelect(p.id), child: GymMapPin(p.label, selected: p.id == selectedId)),
                  ),
              ],
            ),
            const RichAttributionWidget(
              showFlutterMapAttribution: false,
              attributions: [TextSourceAttribution('OpenStreetMap contributors')],
            ),
          ],
        ),
      ),
    );
  }
}

/// 지도 핀: 이름표 + 다이아몬드 (두 지도가 함께 쓴다)
class GymMapPin extends StatelessWidget {
  final String label;
  final bool me, selected;
  const GymMapPin(this.label, {super.key, this.me = false, this.selected = false});

  @override
  Widget build(BuildContext context) {
    final size = selected ? 16.0 : 12.0;
    return Column(mainAxisAlignment: MainAxisAlignment.end, children: [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(color: const Color(0xE60A0A0B), border: Border.all(color: selected ? C.gold : C.hairlineSoft)),
        child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: F.inter(size: 9, ls: .03, color: selected ? C.goldBright : C.ivory)),
      ),
      const SizedBox(height: 4),
      Transform.rotate(
        angle: .785,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: me ? C.ivory : (selected ? C.goldBright : C.goldDim),
            border: Border.all(color: C.onyx),
          ),
        ),
      ),
    ]);
  }
}
