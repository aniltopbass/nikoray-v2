import 'dart:math';

import 'package:flutter/material.dart';

import '../../core/models/vpn_config.dart';
import '../../core/theme/app_theme.dart';

/// Nova connect button: a solid disc (yellow when idle, green when protected)
/// inside soft guide rings. Sends out radar pulses while connected and spins a
/// comet arc while connecting. Title and subtitle are drawn by the caller.
class StatusRing extends StatefulWidget {
  const StatusRing({
    super.key,
    required this.status,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.size = 216,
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
  late final AnimationController _breath =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));
  late final AnimationController _fill = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  bool _pressed = false;

  bool get _busy => widget.status == ConnectionStatus.connecting || widget.status == ConnectionStatus.disconnecting;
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
      _breath.repeat();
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
    final (icon, iconColor) = switch (widget.status) {
      ConnectionStatus.connected => (Icons.shield_rounded, const Color(0xFF04210F)),
      ConnectionStatus.error => (Icons.refresh_rounded, Colors.white),
      ConnectionStatus.disconnected => (Icons.power_settings_new_rounded, NkColors.onAccent),
      _ => (Icons.more_horiz_rounded, NkColors.accent),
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
          scale: _pressed ? .95 : 1,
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
                child: AnimatedSwitcher(
                  duration: NkMotion.normal,
                  transitionBuilder: (c, a) => ScaleTransition(scale: a, child: FadeTransition(opacity: a, child: c)),
                  child: Icon(icon, key: ValueKey(icon), size: 54, color: iconColor),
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
    final outer = size.width / 2 - 20;
    final disc = outer * .62;

    // 1. soft colour bloom behind everything
    final bloomA = on ? .26 : (busy ? .14 : .16);
    canvas.drawCircle(
      c,
      outer + 20,
      Paint()
        ..shader = RadialGradient(colors: [color.withValues(alpha: bloomA), color.withValues(alpha: 0)])
            .createShader(Rect.fromCircle(center: c, radius: outer + 20)),
    );

    // 2. guide rings
    final guide = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final (k, a) in [(1.0, .07), (.82, .10)]) {
      guide.color = (on ? color : Colors.white).withValues(alpha: on ? a * 2.2 : a);
      canvas.drawCircle(c, outer * k, guide);
    }

    // 3. radar pulses while connected
    if (on) {
      for (var i = 0; i < 3; i++) {
        final t = (breath + i / 3) % 1;
        final r = disc + (outer - disc) * t;
        canvas.drawCircle(
          c,
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.2 * (1 - t) + .6
            ..color = color.withValues(alpha: (1 - t) * .55 * fill),
        );
      }
    }

    // 4. comet arc while busy
    if (busy) {
      final ring = Rect.fromCircle(center: c, radius: disc + 16);
      final start = spin * 2 * pi;
      canvas.drawArc(
        ring,
        start,
        pi * 1.1,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round
          ..shader = SweepGradient(
            colors: [color.withValues(alpha: 0), color],
            stops: const [0, 1],
            transform: GradientRotation(start),
            endAngle: pi * 1.1,
          ).createShader(ring),
      );
    }

    // 5. the disc
    final rect = Rect.fromCircle(center: c, radius: disc);
    canvas.drawCircle(
      c + const Offset(0, 14),
      disc * .92,
      Paint()
        ..color = (busy ? Colors.black : color).withValues(alpha: busy ? .5 : .38)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 26),
    );
    final fillColors = busy
        ? const [Color(0xFF23252B), Color(0xFF15161A)]
        : [Color.lerp(color, Colors.white, .22)!, color, Color.lerp(color, Colors.black, .12)!];
    canvas.drawCircle(
      c,
      disc,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: fillColors,
        ).createShader(rect),
    );
    // glossy top highlight
    canvas.drawCircle(
      c,
      disc - .75,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white.withValues(alpha: busy ? .14 : .45), Colors.white.withValues(alpha: 0)],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_OrbPainter o) =>
      o.color != color || o.on != on || o.busy != busy || o.spin != spin || o.breath != breath || o.fill != fill;
}
