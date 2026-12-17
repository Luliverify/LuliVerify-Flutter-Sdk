import 'dart:io';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;

import '../features/camera_challenge/challenge.dart';

/// The detector sees exactly the upright, unmirrored JPEG sent for assessment.
class CameraHints {
  static const channel = MethodChannel('io.luliverify/camera_guidance');
  Future<Motion?> observe(Uint8List jpeg) async =>
      classifyHint(await channel.invokeListMethod<num?>('observe', jpeg));
  Future<void> close() async {
    try {
      await channel.invokeMethod<void>('close');
    } on PlatformException catch (_) {
    } on MissingPluginException catch (_) {}
  }
}

typedef Pixels = ({Uint8List bytes, int stride, int step});
typedef SensorFrame = ({
  int width,
  int height,
  List<Pixels> planes,
  int rotation,
  bool mirrored,
});

Future<Uint8List> encodeCameraFrame(CameraImage image, int sensorOrientation) {
  final ios = Platform.isIOS;
  return compute(encodeSensorFrame, (
    width: image.width,
    height: image.height,
    planes: image.planes
        .map(
          (p) => (
            bytes: p.bytes,
            stride: p.bytesPerRow,
            step: p.bytesPerPixel ?? (ios ? 4 : 1),
          ),
        )
        .toList(),
    rotation: ios ? 0 : sensorOrientation,
    mirrored: ios,
  ));
}

/// Read padded YUV420 or BGRA planes, downsample before allocating RGB, and
/// keep dimensions constant even if JPEG compression needs another pass.
Uint8List encodeSensorFrame(SensorFrame frame) {
  final w = frame.width, h = frame.height;
  final scale = math.min(1.0, 320 / math.max(w, h));
  final width = (w * scale).round(), height = (h * scale).round();
  if (math.min(width, height) < 160 ||
      !const {0, 90, 180, 270}.contains(frame.rotation)) {
    throw const FormatException();
  }
  final planes = frame.planes;
  if (planes.length != 3 && !(planes.length == 1 && planes.first.step == 4)) {
    throw const FormatException();
  }
  final rgb = img.Image(width: width, height: height);
  int sample(Pixels p, int x, int y) => p.bytes[y * p.stride + x * p.step];
  int clamp(double v) => v.round().clamp(0, 255);
  for (var y = 0; y < height; y++) {
    final sy = y * h ~/ height;
    for (var x = 0; x < width; x++) {
      final sx = (frame.mirrored ? width - 1 - x : x) * w ~/ width;
      if (planes.length == 1) {
        final plane = planes.first;
        final i = sy * plane.stride + sx * 4;
        rgb.setPixelRgb(
          x,
          y,
          plane.bytes[i + 2],
          plane.bytes[i + 1],
          plane.bytes[i],
        );
      } else {
        final luma = 1.164 * (sample(planes[0], sx, sy) - 16);
        final u = sample(planes[1], sx ~/ 2, sy ~/ 2) - 128;
        final v = sample(planes[2], sx ~/ 2, sy ~/ 2) - 128;
        rgb.setPixelRgb(
          x,
          y,
          clamp(luma + 1.596 * v),
          clamp(luma - .392 * u - .813 * v),
          clamp(luma + 2.017 * u),
        );
      }
    }
  }
  final image = frame.rotation == 0
      ? rgb
      : img.copyRotate(rgb, angle: frame.rotation);
  for (final quality in [80, 62, 42, 28]) {
    final jpeg = img.encodeJpg(image, quality: quality);
    if (jpeg.length <= 40960) return jpeg;
  }
  throw const FormatException();
}
