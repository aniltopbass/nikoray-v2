import 'package:flutter/material.dart';

/// NikoRay design tokens. Every screen reads colours, spacing, radii and type
/// from here — nothing is hard-coded in features.
abstract final class NkColors {
  // Surfaces (darkest → lightest)
  static const bg = Color(0xFF0B0B0C);
  static const surface = Color(0xFF141416);
  static const surface2 = Color(0xFF1B1B1E);
  static const surface3 = Color(0xFF242428);
  static const border = Color(0xFF2A2A2F);
  static const divider = Color(0xFF1F1F23);

  // Text
  static const text = Color(0xFFF4F4F5);
  static const text2 = Color(0xFFA1A1AA);
  static const text3 = Color(0xFF6B6B74);

  // Brand
  static const accent = Color(0xFFFFD600);
  static const onAccent = Color(0xFF111111);

  // Semantic
  static const success = Color(0xFF22C55E);
  static const danger = Color(0xFFEF4444);
  static const warning = Color(0xFFF59E0B);
  static const info = Color(0xFF60A5FA);

  static Color accentSoft([double a = .14]) => accent.withValues(alpha: a);

  /// Latency colour: green < 300 ms, amber < 800 ms, red otherwise / failed.
  static Color latency(int? ms) {
    if (ms == null) return text3;
    if (ms < 0) return danger;
    if (ms < 300) return success;
    if (ms < 800) return warning;
    return danger;
  }
}

abstract final class NkSpace {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 20.0;
  static const xxl = 24.0;
  static const xxxl = 32.0;

  /// Horizontal page padding used by every screen.
  static const page = EdgeInsets.symmetric(horizontal: lg);
}

abstract final class NkRadius {
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const pill = 999.0;
}

abstract final class NkText {
  static const _base = TextStyle(color: NkColors.text, height: 1.3);

  static final display = _base.copyWith(
      fontSize: 30, fontWeight: FontWeight.w700, letterSpacing: -.5);
  static final title = _base.copyWith(fontSize: 20, fontWeight: FontWeight.w600);
  static final heading = _base.copyWith(fontSize: 16, fontWeight: FontWeight.w600);
  static final body = _base.copyWith(fontSize: 15, fontWeight: FontWeight.w400);
  static final bodyStrong = _base.copyWith(fontSize: 15, fontWeight: FontWeight.w600);
  static final label = _base.copyWith(
      fontSize: 13, fontWeight: FontWeight.w500, color: NkColors.text2);
  static final caption = _base.copyWith(
      fontSize: 12, fontWeight: FontWeight.w400, color: NkColors.text2);
  static final overline = _base.copyWith(
      fontSize: 12,
      fontWeight: FontWeight.w600,
      color: NkColors.text3,
      letterSpacing: .8);
  static final button = _base.copyWith(
      fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: .6);
  static final mono = _base.copyWith(
      fontSize: 12.5, fontFamily: 'monospace', color: NkColors.text2, height: 1.5);
}

abstract final class NkMotion {
  static const fast = Duration(milliseconds: 150);
  static const normal = Duration(milliseconds: 250);
  static const slow = Duration(milliseconds: 400);
  static const curve = Curves.easeOutCubic;
}
