import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_naver_map/flutter_naver_map.dart';
import 'package:latlong2/latlong.dart';

import 'gym_map.dart';

/// 네이버 지도 위에 내 위치와 헬스장 핀을 그린다 ([GymMap]이 골라서 쓴다).
/// 네이버 로고는 약관에 따라 가리지 않는다.
class NaverGymMap extends StatefulWidget {
  final LatLng me;
  final bool meIsReal;
  final List<GymPin> pins;
  final String? selectedId;
  final ValueChanged<String> onSelect;

  const NaverGymMap({super.key, required this.me, required this.meIsReal, required this.pins, required this.onSelect, this.selectedId});

  @override
  State<NaverGymMap> createState() => _NaverGymMapState();
}

NLatLng _n(LatLng p) => NLatLng(p.latitude, p.longitude);

class _NaverGymMapState extends State<NaverGymMap> {
  NaverMapController? _map;
  final _markers = <String, NMarker>{}; // 헬스장 id → 마커
  int _draws = 0; // 그리는 도중 다시 그리게 되면 앞의 작업을 버린다

  Future<NOverlayImage> _icon(String label, {bool me = false, bool selected = false}) {
    // 아이콘은 화면 밖에서 따로 그려지므로 앱의 글자 크기 상한을 직접 넘긴다
    final scaler = MediaQuery.textScalerOf(context);
    return NOverlayImage.fromWidget(
      context: context,
      widget: Builder(
        builder: (c) => MediaQuery(
          data: MediaQuery.of(c).copyWith(textScaler: scaler),
          child: ConstrainedBox(constraints: BoxConstraints(maxWidth: scaler.scale(150)), child: GymMapPin(label, me: me, selected: selected)),
        ),
      ),
    );
  }

  Future<void> _ready(NaverMapController map) async {
    _map = map;
    final points = [widget.me, for (final p in widget.pins) p.pos];
    if (points.length > 1) {
      await map.updateCamera(
        NCameraUpdate.fitBounds(NLatLngBounds.from(points.map(_n)), padding: const EdgeInsets.fromLTRB(70, 70, 70, 50))..setAnimation(animation: NCameraAnimation.none),
      );
    }
    await _drawAll();
  }

  Future<void> _drawAll() async {
    final map = _map;
    if (map == null || !mounted) return;
    final draw = ++_draws;
    final markers = <String, NMarker>{};
    final me = NMarker(id: '_me', position: _n(widget.me), icon: await _icon(widget.meIsReal ? '내 위치' : '강남역 (기본)', me: true));
    for (final p in widget.pins) {
      if (!mounted || draw != _draws) return;
      final on = p.id == widget.selectedId;
      final m = NMarker(id: p.id, position: _n(p.pos), icon: await _icon(p.label, selected: on))..setZIndex(on ? 10 : 1);
      m.setOnTapListener((_) => widget.onSelect(p.id));
      markers[p.id] = m;
    }
    if (!mounted || draw != _draws) return;
    await map.clearOverlays(type: NOverlayType.marker);
    if (!mounted || draw != _draws) return;
    _markers
      ..clear()
      ..addAll(markers);
    await map.addOverlayAll({me, ...markers.values});
  }

  /// 고른 헬스장이 바뀐 핀만 다시 그린다
  Future<void> _redrawPin(String? id) async {
    final p = widget.pins.where((p) => p.id == id).firstOrNull;
    final m = _markers[id];
    if (p == null || m == null) return;
    final on = p.id == widget.selectedId;
    final icon = await _icon(p.label, selected: on);
    // 아이콘을 만드는 사이에 선택이 또 바뀌었으면 나중 작업에 맡긴다
    if (!mounted || _markers[id] != m || on != (p.id == widget.selectedId)) return;
    m
      ..setIcon(icon)
      ..setZIndex(on ? 10 : 1);
  }

  @override
  void didUpdateWidget(NaverGymMap old) {
    super.didUpdateWidget(old);
    if (!listEquals(old.pins, widget.pins) || old.me != widget.me || old.meIsReal != widget.meIsReal) {
      _drawAll();
    } else if (old.selectedId != widget.selectedId) {
      if (_markers.isEmpty) {
        _drawAll(); // 첫 그리기가 끝나기 전에 선택이 바뀜
      } else {
        _redrawPin(old.selectedId);
        _redrawPin(widget.selectedId);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: '네이버 지도, 헬스장 ${widget.pins.length}곳',
      child: NaverMap(
        forceGesture: true, // 스크롤 화면 안에서도 지도를 끌 수 있게
        options: NaverMapViewOptions(
          initialCameraPosition: NCameraPosition(target: _n(widget.me), zoom: 14),
          mapType: NMapType.navi,
          nightModeEnable: true, // 어두운 앱 테마 (navi 지도에서만 지원)
          rotationGesturesEnable: false,
          tiltGesturesEnable: false,
          scaleBarEnable: false, // 검은 글자라 어두운 지도에서 보이지 않음
        ),
        onMapReady: _ready,
      ),
    );
  }
}
