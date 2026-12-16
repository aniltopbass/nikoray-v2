import 'package:flutter/material.dart';

/// NikoRay "Nova" design tokens: flat near-black surfaces, hairline borders,
/// solid tinted icon tiles and one vivid yellow brand accent.
abstract final class NkColors {
  // Surfaces
  static const bg = Color(0xFF07080A);
  static const surface = Color(0xFF111317);
  static const surface2 = Color(0xFF181A1F);
  static const surface3 = Color(0xFF24272E);
  static const border = Color(0x14FFFFFF); // white 8 %
  static const divider = Color(0x0FFFFFFF); // white 6 %

  // Glass fill (top → bottom)
  static const glassTop = Color(0x0FFFFFFF); // 6 %
  static const glassBottom = Color(0x0AFFFFFF); // 4 %

  // Text
  static const text = Color(0xFFF4F4F5);
  static const text2 = Color(0xFFA6A8B0);
  static const text3 = Color(0xFF6B6E78);

  // Brand
  static const accent = Color(0xFFFFD60A);
  static const accentHi = Color(0xFFFFE45C);
  static const accentLo = Color(0xFFFFC300);
  static const onAccent = Color(0xFF121212);

  // Semantic
  static const success = Color(0xFF2BD576);
  static const successHi = Color(0xFF5EEA9A);
  static const danger = Color(0xFFEF4444);
  static const dangerHi = Color(0xFFF87171);
  static const warning = Color(0xFFF59E0B);
  static const info = Color(0xFF60A5FA);

  static Color accentSoft([double a = .14]) => accent.withValues(alpha: a);

  static const accentGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [accentHi, accent, accentLo],
  );

  /// Stable, varied tile colour for an icon (settings / tools rows), so
  /// lists read like a colourful control panel instead of grey rows.
  static const _iconPalette = [
    Color(0xFF60A5FA), // blue
    Color(0xFF34D399), // green
    Color(0xFFA78BFA), // violet
    Color(0xFFFB923C), // orange
    Color(0xFFF472B6), // pink
    Color(0xFF22D3EE), // cyan
    Color(0xFFFACC15), // yellow
    Color(0xFF818CF8), // indigo
  ];
  static Color forIcon(IconData icon) => _iconPalette[icon.codePoint % _iconPalette.length];

  /// Latency colour: green < 300 ms, amber < 800 ms, red otherwise / failed.
  static Color latency(int? ms) {
    if (ms == null) return text3;
    if (ms < 0) return danger;
    if (ms < 300) return successHi;
    if (ms < 800) return const Color(0xFFFBBF24);
    return dangerHi;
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

  /// Bottom padding for tab pages so content clears the floating nav bar.
  static const navClearance = 28.0;

  static const page = EdgeInsets.symmetric(horizontal: lg);
}

abstract final class NkRadius {
  static const sm = 8.0;
  static const md = 14.0;
  static const lg = 22.0;
  static const xl = 28.0;
  static const pill = 999.0;
}

abstract final class NkText {
  static const family = 'Inter';
  static const _base = TextStyle(fontFamily: family, color: NkColors.text, height: 1.3);

  static final display = _base.copyWith(fontSize: 28, fontWeight: FontWeight.w700, letterSpacing: -.7, height: 1.15);
  static final title = _base.copyWith(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: -.4);
  static final heading = _base.copyWith(fontSize: 16, fontWeight: FontWeight.w600, letterSpacing: -.1);
  static final body = _base.copyWith(fontSize: 15, fontWeight: FontWeight.w500);
  static final bodyStrong = _base.copyWith(fontSize: 15, fontWeight: FontWeight.w600);
  static final label = _base.copyWith(fontSize: 13, fontWeight: FontWeight.w500, color: NkColors.text2);
  static final caption = _base.copyWith(fontSize: 12, fontWeight: FontWeight.w500, color: NkColors.text2);
  /// Section label above groups: sentence case, quiet, slightly tight.
  static final overline =
      _base.copyWith(fontSize: 13, fontWeight: FontWeight.w600, color: NkColors.text3, letterSpacing: -.1);
  static final button = _base.copyWith(fontSize: 15, fontWeight: FontWeight.w600, letterSpacing: 0);
  static final mono = _base.copyWith(
    fontSize: 12.5,
    fontFamily: 'monospace',
    fontFamilyFallback: const [family],
    color: NkColors.text2,
    height: 1.5,
  );
  static const tabular = [FontFeature.tabularFigures()];
}

abstract final class NkMotion {
  static const fast = Duration(milliseconds: 150);
  static const normal = Duration(milliseconds: 250);
  static const slow = Duration(milliseconds: 450);
  static const curve = Curves.easeOutCubic;
}

/// Soft shadows used by glass surfaces.
abstract final class NkShadow {
  static const card = <BoxShadow>[];

  static List<BoxShadow> glow(Color c, [double a = .35, double blur = 24]) =>
      [BoxShadow(color: c.withValues(alpha: a), blurRadius: blur, offset: const Offset(0, 8))];
}
