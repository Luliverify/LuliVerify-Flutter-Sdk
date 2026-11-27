import 'package:flutter/material.dart';

/// Sanitized visual configuration. No workflow or verification rules live here.
@immutable
final class LuliSessionBranding extends ThemeExtension<LuliSessionBranding> {
  const LuliSessionBranding({
    required this.primary,
    required this.accent,
    required this.background,
    required this.ink,
    required this.muted,
    required this.surface,
    required this.buttonText,
    required this.fontFamily,
    required this.buttonStyle,
    required this.buttonHeight,
    required this.radius,
  });
  final Color primary, accent, background, ink, muted, surface, buttonText;
  final String fontFamily, buttonStyle;
  final double buttonHeight, radius;
  static Color color(Object? value, Color fallback) {
    if (value is! String || !RegExp(r'^#[a-fA-F0-9]{6}$').hasMatch(value)) {
      return fallback;
    }
    return Color(int.parse('ff${value.substring(1)}', radix: 16));
  }

  static double contrast(Color a, Color b) {
    final x = a.computeLuminance(), y = b.computeLuminance();
    return (x > y ? x + .05 : y + .05) / (x > y ? y + .05 : x + .05);
  }

  static Color legible(Color foreground, Color background) {
    if (contrast(foreground, background) >= 4.5) return foreground;
    return contrast(Colors.white, background) >
            contrast(Colors.black, background)
        ? Colors.white
        : Colors.black;
  }

  factory LuliSessionBranding.resolve(Map<String, Object?>? b) {
    const fallback = Color(0xff1f3fe2);
    final background = color(b?['backgroundColor'], Colors.white);
    var primary = color(b?['primaryColor'], fallback);
    if (b?['buttonTextColor'] == null &&
        contrast(Colors.white, primary) < 4.5) {
      primary = fallback;
    }
    final ink = legible(
      color(b?['textColor'], const Color(0xff202431)),
      background,
    );
    final muted = legible(
      color(b?['secondaryColor'], const Color(0xff5d6375)),
      background,
    );
    var surface = color(b?['neutralColor'], const Color(0xfff2f4fd));
    if (contrast(ink, surface) < 4.5) {
      surface = background;
    }
    final font = b?['font'];
    final family = font == 'Arial'
        ? 'Arial'
        : const [
            'Geist',
            'Inter',
            'Roboto',
            'DM Sans',
            'Manrope',
          ].contains(font)
        ? 'packages/luliverify_flutter/$font'
        : 'packages/luliverify_flutter/Geist';
    final preset = b?['buttonRadiusPreset'];
    final legacy = b?['buttonRadius'];
    final radius = switch (preset) {
      'none' => 0.0,
      'sm' => 6.0,
      'md' => 12.0,
      'full' => 9999.0,
      _ =>
        legacy is num && legacy.isFinite && legacy >= 0 && legacy <= 32
            ? legacy.toDouble()
            : 12.0,
    };
    final style =
        const [
          'filled',
          'outlined',
          'tonal',
          'elevated',
          'text',
          'gradient',
        ].contains(b?['buttonStyle'])
        ? b!['buttonStyle'] as String
        : 'filled';
    return LuliSessionBranding(
      primary: primary,
      accent: color(b?['accentColor'], primary),
      background: background,
      ink: ink,
      muted: muted,
      surface: surface,
      buttonText: legible(color(b?['buttonTextColor'], Colors.white), primary),
      fontFamily: family,
      buttonStyle: style,
      buttonHeight: switch (b?['buttonSize']) {
        'sm' => 32,
        'md' => 40,
        'lg' => 48,
        _ => 54,
      },
      radius: radius,
    );
  }
  @override
  LuliSessionBranding copyWith({
    Color? primary,
    Color? accent,
    Color? background,
    Color? ink,
    Color? muted,
    Color? surface,
    Color? buttonText,
    String? fontFamily,
    String? buttonStyle,
    double? buttonHeight,
    double? radius,
  }) => LuliSessionBranding(
    primary: primary ?? this.primary,
    accent: accent ?? this.accent,
    background: background ?? this.background,
    ink: ink ?? this.ink,
    muted: muted ?? this.muted,
    surface: surface ?? this.surface,
    buttonText: buttonText ?? this.buttonText,
    fontFamily: fontFamily ?? this.fontFamily,
    buttonStyle: buttonStyle ?? this.buttonStyle,
    buttonHeight: buttonHeight ?? this.buttonHeight,
    radius: radius ?? this.radius,
  );
  @override
  LuliSessionBranding lerp(covariant LuliSessionBranding? other, double t) {
    if (other == null) return this;
    return copyWith(
      primary: Color.lerp(primary, other.primary, t),
      accent: Color.lerp(accent, other.accent, t),
      background: Color.lerp(background, other.background, t),
      ink: Color.lerp(ink, other.ink, t),
      muted: Color.lerp(muted, other.muted, t),
      surface: Color.lerp(surface, other.surface, t),
      buttonText: Color.lerp(buttonText, other.buttonText, t),
      fontFamily: t < .5 ? fontFamily : other.fontFamily,
      buttonStyle: t < .5 ? buttonStyle : other.buttonStyle,
      buttonHeight: buttonHeight + (other.buttonHeight - buttonHeight) * t,
      radius: radius + (other.radius - radius) * t,
    );
  }
}
