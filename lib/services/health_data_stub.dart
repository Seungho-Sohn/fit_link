import '../data/watch.dart';
import 'health_data.dart';

HealthSource platformHealth() => NoHealth();

/// 웹 등 Health Connect가 없는 곳
class NoHealth implements HealthSource {
  @override
  Future<HealthState> state() async => HealthState.unsupported;
  @override
  Future<void> install() async {}
  @override
  Future<bool> connect() async => false;
  @override
  Future<WatchToday> read(DateTime now) async => WatchToday(syncedAt: now);
}
