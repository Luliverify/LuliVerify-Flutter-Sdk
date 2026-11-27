import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:luliverify_flutter/luliverify_flutter.dart';

class LocationPlatform extends GeolocatorPlatform {
  bool enabled = true, cancelled = false;
  LocationPermission permission = LocationPermission.whileInUse;
  int requests = 0, streams = 0;
  Completer<LocationPermission>? permissionWait;
  late final positions = StreamController<Position>.broadcast(
    onCancel: () {
      cancelled = true;
    },
  );
  @override
  Future<bool> isLocationServiceEnabled() async => enabled;
  @override
  Future<LocationPermission> checkPermission() =>
      permissionWait?.future ?? Future.value(permission);
  @override
  Future<LocationPermission> requestPermission() async {
    requests++;
    return permission;
  }

  @override
  Stream<Position> getPositionStream({LocationSettings? locationSettings}) {
    streams++;
    return positions.stream;
  }
}

void main() {
  late GeolocatorPlatform original;
  late LocationPlatform platform;
  setUp(() {
    original = GeolocatorPlatform.instance;
    platform = LocationPlatform();
    GeolocatorPlatform.instance = platform;
  });
  tearDown(() async {
    GeolocatorPlatform.instance = original;
    await platform.positions.close();
  });
  for (final mode in ['disabled', 'denied', 'permanent']) {
    test('location $mode reports safe recovery without starting GPS', () async {
      if (mode == 'disabled') platform.enabled = false;
      if (mode == 'denied') platform.permission = LocationPermission.denied;
      if (mode == 'permanent') {
        platform.permission = LocationPermission.deniedForever;
      }
      final adapter = LuliVerifyDeviceLocation();
      await expectLater(
        adapter.currentPosition(),
        throwsA(
          isA<LuliVerifyException>().having(
            (e) => e.code,
            'state',
            switch (mode) {
              'disabled' => 'location_disabled',
              'denied' => 'location_denied',
              _ => 'location_denied_forever',
            },
          ),
        ),
      );
      expect(platform.streams, 0);
      expect(platform.requests, mode == 'denied' ? 1 : 0);
    });
  }
  test('one foreground fix cancels its subscription', () async {
    final adapter = LuliVerifyDeviceLocation();
    final future = adapter.currentPosition();
    await Future<void>.delayed(Duration.zero);
    platform.positions.add(
      Position(
        longitude: 3,
        latitude: 6,
        timestamp: DateTime.utc(2026),
        accuracy: 10,
        altitude: 0,
        altitudeAccuracy: 0,
        heading: 0,
        headingAccuracy: 0,
        speed: 0,
        speedAccuracy: 0,
      ),
    );
    final point = await future;
    expect(point.latitude, 6);
    expect(point.longitude, 3);
    expect(platform.cancelled, true);
  });
  test('cancelled permission request never starts a late GPS stream', () async {
    platform.permissionWait = Completer<LocationPermission>();
    final adapter = LuliVerifyDeviceLocation();
    final future = adapter.currentPosition();
    final check = expectLater(
      future,
      throwsA(
        isA<LuliVerifyException>().having(
          (e) => e.code,
          'cancelled',
          'location_cancelled',
        ),
      ),
    );
    await Future<void>.delayed(Duration.zero);
    adapter.cancel();
    await check;
    platform.permissionWait!.complete(LocationPermission.whileInUse);
    await Future<void>.delayed(Duration.zero);
    expect(platform.streams, 0);
  });
  test('timeout cancels a silent location stream', () async {
    final adapter = LuliVerifyDeviceLocation();
    final result = expectLater(
      adapter.currentPosition(),
      throwsA(
        isA<LuliVerifyException>().having(
          (e) => e.code,
          'timeout',
          'location_unavailable',
        ),
      ),
    );
    await result;
    expect(platform.cancelled, true);
  });
}
