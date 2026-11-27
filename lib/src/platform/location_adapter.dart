import 'dart:async';

import 'package:geolocator/geolocator.dart';

import '../core/errors/luliverify_exception.dart';

/// Foreground-only location boundary. The owning screen cancels pending fixes.
abstract interface class LuliVerifyLocationAdapter {
  Future<({double latitude, double longitude})> currentPosition();
  void cancel();
}

final class LuliVerifyDeviceLocation implements LuliVerifyLocationAdapter {
  Completer<({double latitude, double longitude})>? _pending;
  StreamSubscription<Position>? _positions;
  int _generation = 0;
  @override
  void cancel() {
    _generation++;
    _positions?.cancel();
    _positions = null;
    final pending = _pending;
    _pending = null;
    if (pending != null && !pending.isCompleted) {
      pending.completeError(
        const LuliVerifyException(
          'location_cancelled',
          'Location request cancelled.',
        ),
      );
    }
  }

  @override
  Future<({double latitude, double longitude})> currentPosition() async {
    if (_pending != null) {
      throw const LuliVerifyException(
        'location_busy',
        'A location request is already running.',
      );
    }
    final generation = ++_generation;
    final pending = Completer<({double latitude, double longitude})>();
    _pending = pending;
    // Attach a handler immediately: permission dialogs can outlive cancellation.
    final result = pending.future.timeout(const Duration(seconds: 20));
    Future<void> obtain() async {
      try {
        if (!await Geolocator.isLocationServiceEnabled()) {
          throw const LuliVerifyException(
            'location_disabled',
            'Turn on location services and try again.',
          );
        }
        var permission = await Geolocator.checkPermission();
        if (generation != _generation) return;
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission();
        }
        if (generation != _generation) return;
        if (permission == LocationPermission.deniedForever) {
          throw const LuliVerifyException(
            'location_denied_forever',
            'Allow location access in your device settings.',
          );
        }
        if (permission != LocationPermission.always &&
            permission != LocationPermission.whileInUse) {
          throw const LuliVerifyException(
            'location_denied',
            'Location permission was not granted.',
          );
        }
        _positions =
            Geolocator.getPositionStream(
              locationSettings: const LocationSettings(
                accuracy: LocationAccuracy.high,
              ),
            ).listen(
              (p) {
                if (generation == _generation && !pending.isCompleted) {
                  pending.complete((
                    latitude: p.latitude,
                    longitude: p.longitude,
                  ));
                }
              },
              onError: (Object e) {
                if (!pending.isCompleted) pending.completeError(e);
              },
            );
      } catch (e) {
        if (!pending.isCompleted) pending.completeError(e);
      }
    }

    unawaited(obtain());
    try {
      return await result;
    } on LuliVerifyException {
      rethrow;
    } catch (_) {
      throw const LuliVerifyException(
        'location_unavailable',
        'Unable to get your location. Please try again.',
      );
    } finally {
      if (generation == _generation) {
        await _positions?.cancel();
        _positions = null;
        _pending = null;
        _generation++;
      }
    }
  }
}
