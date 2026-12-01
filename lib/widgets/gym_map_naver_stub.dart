import 'package:flutter/widgets.dart';
import 'package:latlong2/latlong.dart';

import 'gym_map.dart';

/// 웹: 네이버 지도를 쓰지 않으므로 그려지지 않는다
class NaverGymMap extends StatelessWidget {
  const NaverGymMap({super.key, required LatLng me, required bool meIsReal, required List<GymPin> pins, required ValueChanged<String> onSelect, String? selectedId});

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
