import 'dart:math';

import 'package:flutter/material.dart';

import '../../core/models/vpn_config.dart';
import '../../core/theme/app_theme.dart';

/// Large circular connection indicator. Tapping it toggles the connection.
class StatusRing extends StatefulWidget {
  const StatusRing({
    super.key,
    required this.status,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.size = 224,
  });

  final ConnectionStatus status;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final double size;

  @override
  State<StatusRing> createState() => _StatusRingState();
}

class _StatusRingState extends State<StatusRing> with SingleTickerProviderStateMixin {
  late final AnimationController _spin =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));

  bool get _busy =>
      widget.status == ConnectionStatus.connecting || widget.status == ConnectionStatus.disconnecting;

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(StatusRing old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (_busy) {
      if (!_spin.isAnimating) _spin.repeat();
    } else if (_spin.isAnimating) {
      _spin.stop();
    }
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  Color get _color => switch (widget.status) {
        ConnectionStatus.connected => NkColors.success,
        ConnectionStatus.connecting || ConnectionStatus.disconnecting => NkColors.accent,
        ConnectionStatus.error => NkColors.danger,
        ConnectionStatus.disconnected => NkColors.text3,
      };

  @override
  Widget build(BuildContext context) {
    final connected = widget.status == ConnectionStatus.connected;
    return Semantics(
      button: true,
      label: widget.title,
      child: GestureDetector(
        onTap: widget.onTap,
        child: SizedBox.square(
          dimension: widget.size,
          child: AnimatedBuilder(
            animation: _spin,
            builder: (context, child) => CustomPaint(
              painter: _RingPainter(
                color: _color,
                progress: connected ? 1 : 0,
                spin: _busy ? _spin.value : null,
              ),
              child: child,
            ),
            child: Center(
              child: AnimatedContainer(
                duration: NkMotion.slow,
                curve: NkMotion.curve,
                width: widget.size - 44,
                height: widget.size - 44,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: connected ? NkColors.success.withValues(alpha: .07) : NkColors.surface,
                  border: Border.all(color: NkColors.border),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    AnimatedSwitcher(
                      duration: NkMotion.normal,
                      child: Icon(
                        connected ? Icons.shield_rounded : Icons.power_settings_new_rounded,
                        key: ValueKey(connected),
                        size: 44,
                        color: _color == NkColors.text3 ? NkColors.text2 : _color,
                      ),
                    ),
                    const SizedBox(height: NkSpace.md),
                    AnimatedSwitcher(
                      duration: NkMotion.fast,
                      child: Text(widget.title,
                          key: ValueKey(widget.title), style: NkText.heading.copyWith(fontSize: 18)),
                    ),
                    const SizedBox(height: NkSpace.xs),
                    Text(
                      widget.subtitle,
                      style: connected
                          ? NkText.mono.copyWith(fontSize: 15, color: NkColors.text, letterSpacing: 1)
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

class _RingPainter extends CustomPainter {
  _RingPainter({required this.color, required this.progress, this.spin});
  final Color color;
  final double progress;
  final double? spin;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 6.0;
    final rect = Offset.zero & size;
    final r = rect.deflate(stroke / 2 + 2);
    final track = Paint()
      ..color = NkColors.surface3
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawArc(r, 0, 2 * pi, false, track);

    final arc = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = stroke;
    if (spin != null) {
      canvas.drawArc(r, spin! * 2 * pi - pi / 2, pi * .55, false, arc);
    } else if (progress > 0) {
      canvas.drawArc(r, -pi / 2, 2 * pi * progress, false, arc);
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.color != color || old.progress != progress || old.spin != spin;
}
