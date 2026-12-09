import 'dart:math';

import 'package:flutter/material.dart';

import '../../core/models/vpn_config.dart';
import '../../core/theme/app_theme.dart';

/// Aura connect orb: glowing halo, conic progress ring, tick dial and a lit 3D
/// sphere. Breathes while connected, spins while connecting. Tap toggles.
class StatusRing extends StatefulWidget {
  const StatusRing({
    super.key,
    required this.status,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.size = 262,
  });

  final ConnectionStatus status;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final double size;

  @override
  State<StatusRing> createState() => _StatusRingState();
}

class _StatusRingState extends State<StatusRing> with TickerProviderStateMixin {
  late final AnimationController _spin = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200));
  late final AnimationController _breath = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));
  late final AnimationController _fill = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  bool _pressed = false;

  bool get _busy =>
      widget.status == ConnectionStatus.connecting || widget.status == ConnectionStatus.disconnecting;
  bool get _on => widget.status == ConnectionStatus.connected;

  @override
  void initState() {
    super.initState();
    _sync(initial: true);
  }

  @override
  void didUpdateWidget(StatusRing old) {
    super.didUpdateWidget(old);
    if (old.status != widget.status) _sync();
  }

  void _sync({bool initial = false}) {
    if (_busy) {
      _spin.repeat();
    } else {
      _spin.stop();
    }
    if (_on) {
      _breath.repeat(reverse: true);
      if (initial) {
        _fill.value = 1;
      } else {
        _fill.forward(from: 0);
      }
    } else {
      _breath.stop();
      _fill.value = 0;
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    _breath.dispose();
    _fill.dispose();
    super.dispose();
  }

  Color get _color => switch (widget.status) {
        ConnectionStatus.connected => NkColors.success,
        ConnectionStatus.connecting || ConnectionStatus.disconnecting => NkColors.accent,
        ConnectionStatus.error => NkColors.danger,
        ConnectionStatus.disconnected => NkColors.accent,
      };

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    final iconColor = switch (widget.status) {
      ConnectionStatus.connected => NkColors.successHi,
      ConnectionStatus.error => NkColors.dangerHi,
      ConnectionStatus.disconnected => NkColors.text2,
      _ => NkColors.accent,
    };
    return Semantics(
      button: true,
      label: widget.title,
      child: GestureDetector(
        onTapDown: widget.onTap == null ? null : (_) => setState(() => _pressed = true),
        onTapCancel: () => setState(() => _pressed = false),
        onTapUp: (_) => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _pressed ? .96 : 1,
          duration: NkMotion.fast,
          child: SizedBox.square(
            dimension: s + 40,
            child: AnimatedBuilder(
              animation: Listenable.merge([_spin, _breath, _fill]),
              builder: (context, child) => CustomPaint(
                painter: _OrbPainter(
                  color: _color,
                  on: _on,
                  busy: _busy,
                  idle: widget.status == ConnectionStatus.disconnected,
                  spin: _spin.value,
                  breath: _breath.value,
                  fill: Curves.easeOutCubic.transform(_fill.value),
                ),
                child: child,
              ),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedSwitcher(
                      duration: NkMotion.normal,
                      transitionBuilder: (c, a) => ScaleTransition(scale: a, child: FadeTransition(opacity: a, child: c)),
                      child: Icon(
                        _on ? Icons.shield_rounded : Icons.power_settings_new_rounded,
                        key: ValueKey(_on),
                        size: 46,
                        color: iconColor,
                        shadows: [Shadow(color: iconColor.withValues(alpha: .6), blurRadius: 18)],
                      ),
                    ),
                    const SizedBox(height: 10),
                    AnimatedSwitcher(
                      duration: NkMotion.fast,
                      child: Text(widget.title,
                          key: ValueKey(widget.title),
                          style: NkText.title.copyWith(fontSize: 20)),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      widget.subtitle,
                      style: _on
                          ? NkText.body.copyWith(
                              fontSize: 15.5,
                              color: const Color(0xFFD4D4D8),
                              letterSpacing: 1.6,
                              fontFeatures: NkText.tabular,
                            )
                          : NkText.caption,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OrbPainter extends CustomPainter {
  _OrbPainter({
    required this.color,
    required this.on,
    required this.busy,
    required this.idle,
    required this.spin,
    required this.breath,
    required this.fill,
  });

  final Color color;
  final bool on;
  final bool busy;
  final bool idle;
  final double spin;
  final double breath;
  final double fill;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final outer = size.width / 2 - 20; // ring radius (20 px left for the halo)

    // 1. halo
    final haloA = on ? .22 + .14 * breath : (idle ? .07 : .16);
    canvas.drawCircle(
      c,
      outer + 26,
      Paint()
        ..shader = RadialGradient(colors: [color.withValues(alpha: haloA), color.withValues(alpha: 0)])
            .createShader(Rect.fromCircle(center: c, radius: outer + 26)),
    );

    // 2. ring track
    const stroke = 6.0;
    final ringRect = Rect.fromCircle(center: c, radius: outer - stroke / 2);
    canvas.drawArc(
      ringRect,
      0,
      2 * pi,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = (idle ? Colors.white : color).withValues(alpha: idle ? .06 : .14),
    );

    // 3. progress / spinner arc (conic gradient)
    final arcPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    if (busy) {
      final start = spin * 2 * pi - pi / 2;
      arcPaint.shader = SweepGradient(
        startAngle: 0,
        endAngle: 2 * pi,
        transform: GradientRotation(start),
        colors: [color.withValues(alpha: 0), color, color],
        stops: const [0, .3, 1],
      ).createShader(ringRect);
      canvas.drawArc(ringRect, start, pi * .9, false, arcPaint);
    } else if (on && fill > 0) {
      arcPaint.shader = SweepGradient(
        transform: const GradientRotation(-pi / 2),
        colors: [color, Color.lerp(color, Colors.white, .45)!, color],
      ).createShader(ringRect);
      // soft glow under the arc
      canvas.drawArc(
        ringRect,
        -pi / 2,
        2 * pi * fill,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke + 8
          ..color = color.withValues(alpha: .25)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      );
      canvas.drawArc(ringRect, -pi / 2, 2 * pi * fill, false, arcPaint);
    }

    // 4. tick dial
    final tickPaint = Paint()
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    final rOut = outer - 16;
    for (var i = 0; i < 60; i++) {
      final a = i * 6 * pi / 180 - pi / 2;
      final major = i % 5 == 0;
      final rIn = rOut - (major ? 7 : 4);
      final lit = on && (i / 60) <= fill;
      tickPaint.color = lit ? color.withValues(alpha: .55) : Colors.white.withValues(alpha: major ? .20 : .11);
      canvas.drawLine(c + Offset(cos(a), sin(a)) * rIn, c + Offset(cos(a), sin(a)) * rOut, tickPaint);
    }

    // 5. sphere
    final r = outer - 36;
    final sphere = Rect.fromCircle(center: c, radius: r);
    canvas.drawCircle(
      c + const Offset(0, 16),
      r,
      Paint()
        ..color = Colors.black.withValues(alpha: .55)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22),
    );
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-.32, -.44),
          radius: 1.05,
          colors: [Color(0xFF3A3F47), Color(0xFF16181C), Color(0xFF0B0C0E)],
          stops: [0, .48, 1],
        ).createShader(sphere),
    );
    // inner bottom shade
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, 1.1),
          radius: .9,
          colors: [Colors.black.withValues(alpha: .45), Colors.transparent],
        ).createShader(sphere),
    );
    // tinted inner glow when connected / busy
    if (!idle) {
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(0, .2),
            radius: .9,
            colors: [color.withValues(alpha: on ? .10 + .05 * breath : .08), Colors.transparent],
          ).createShader(sphere),
      );
    }
    // rim highlight
    canvas.drawCircle(
      c,
      r - .5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white.withValues(alpha: .16), Colors.white.withValues(alpha: .02)],
        ).createShader(sphere),
    );
  }

  @override
  bool shouldRepaint(_OrbPainter o) =>
      o.color != color || o.on != on || o.busy != busy || o.spin != spin || o.breath != breath || o.fill != fill;
}
