import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:health/health.dart';

import '../data/watch.dart';
import 'health_data.dart';
import 'health_data_stub.dart';

HealthSource platformHealth() => Platform.isAndroid ? _HealthConnect() : NoHealth();

/// 읽기만 한다 — AndroidManifest의 READ_STEPS · READ_HEART_RATE · READ_ACTIVE_CALORIES_BURNED · READ_EXERCISE와 짝
const _types = [HealthDataType.STEPS, HealthDataType.HEART_RATE, HealthDataType.ACTIVE_ENERGY_BURNED, HealthDataType.WORKOUT];

class _HealthConnect implements HealthSource {
  final _h = Health();
  Future<void>? _ready;
  Future<void> _init() => _ready ??= _h.configure();

  @override
  Future<HealthState> state() async {
    try {
      await _init();
      return switch (await _h.getHealthConnectSdkStatus()) {
        HealthConnectSdkStatus.sdkAvailable => HealthState.available,
        HealthConnectSdkStatus.sdkUnavailableProviderUpdateRequired => HealthState.needsInstall,
        _ => HealthState.unsupported,
      };
    } catch (e) {
      debugPrint('Health Connect 상태를 알 수 없어요: $e');
      return HealthState.unsupported;
    }
  }

  @override
  Future<void> install() => _h.installHealthConnect();

  @override
  Future<bool> connect() async {
    await _init();
    return _h.requestAuthorization(_types, permissions: [for (final _ in _types) HealthDataAccess.READ]);
  }

  /// 항목마다 따로 읽는다 — 일부만 허용해도 나머지는 보인다
  Future<T?> _try<T>(Future<T> Function() f) async {
    try {
      return await f();
    } catch (e) {
      debugPrint('Health Connect 읽기 실패: $e');
      return null;
    }
  }

  @override
  Future<WatchToday> read(DateTime now) async {
    await _init();
    final today = DateTime(now.year, now.month, now.day);
    final steps = await _try(() => _h.getTotalStepsInInterval(today, now));
    final hr = await _try(() => _h.getHealthDataFromTypes(types: const [HealthDataType.HEART_RATE], startTime: today, endTime: now, limit: 1));
    final kcal = await _try(() => _h.getHealthDataFromTypes(types: const [HealthDataType.ACTIVE_ENERGY_BURNED], startTime: today, endTime: now));
    final work = await _try(() => _h.getHealthDataFromTypes(types: const [HealthDataType.WORKOUT], startTime: today.subtract(const Duration(days: 6)), endTime: now));
    num value(HealthDataPoint p) => p.value is NumericHealthValue ? (p.value as NumericHealthValue).numericValue : 0;
    final last = hr == null || hr.isEmpty ? null : (hr.toList()..sort((a, b) => b.dateFrom.compareTo(a.dateFrom))).first;
    return WatchToday(
      steps: steps,
      heartRate: last == null ? null : value(last).round(),
      heartAt: last?.dateFrom,
      activeKcal: kcal == null || kcal.isEmpty ? null : kcal.fold<num>(0, (a, p) => a + value(p)).round(),
      workouts: [
        for (final p in (work ?? const <HealthDataPoint>[]).toList()..sort((a, b) => b.dateFrom.compareTo(a.dateFrom)))
          if (p.value is WorkoutHealthValue)
            WatchWorkout((p.value as WorkoutHealthValue).workoutActivityType.name, p.dateFrom, p.dateTo.difference(p.dateFrom).inMinutes),
      ],
      syncedAt: now,
    );
  }
}
