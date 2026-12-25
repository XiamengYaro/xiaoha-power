import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart';

class DockItem {
  final IconData icon;
  final String label;
  final IconData? activeIcon;
  const DockItem({required this.icon, required this.label, this.activeIcon});
}

/// Coolapk LiquidGlassTabPanel — calibrated from Coolapk 16.7.5 smali and 1dp/px screen scan.
///
/// Single source of truth for position:
/// - Horizontal position is READ DIRECTLY from [position] via ValueListenableBuilder.
///   This widget NEVER maintains a competing position spring and NEVER writes position
///   back to the PageView. => Zero position jitter / fighting by construction.
///
/// Local springs (deformation only):
/// - pressProgress: damping=1.0, stiffness=1000
/// - scaleX: damping=0.6, stiffness=250
/// - scaleY: damping=0.7, stiffness=300
///
/// Exact measured sizes (1dp = 1px scan on 320dp screen):
/// - Outer bar height: 56dp, side margin 18dp, bottom above gesture bar.
/// - Resting droplet: 48dp wide x 51.84dp tall (48 * 1.08), capsule shape.
/// - Droplet blur on icons = 0: glass is painted UNDER the icon/text layer so icons are razor sharp.
class CoolapkDock extends StatefulWidget {
  final List<DockItem> items;
  final ValueListenable<double> position;

  /// Finger horizontal drag -> desired slot position (0..items.length-1).
  final void Function(double position) onDragUpdate;

  /// Finger released -> velocity in slots/sec.
  final void Function(double velocityPagesPerSecond) onDragEnd;

  final ValueChanged<int> onTapIndex;

  const CoolapkDock({
    super.key,
    required this.items,
    required this.position,
    required this.onDragUpdate,
    required this.onDragEnd,
    required this.onTapIndex,
  });

  @override
  State<CoolapkDock> createState() => _CoolapkDockState();
}

class _CoolapkDockState extends State<CoolapkDock>
    with SingleTickerProviderStateMixin {
  // KyantFidelityLiquidTabMotionSpec stores damping RATIOS (1.0 / 0.6 / 0.7).
  // Flutter SpringDescription.damping expects the damping COEFFICIENT:
  //   2 * ratio * sqrt(mass * stiffness)
  // Passing the ratio directly makes the spring almost undamped and oscillate.
  static const _pressSpring = SpringDescription(
    mass: 1.0,
    stiffness: 1000.0,
    damping: 63.24555320336759,
  );
  static const _sxSpring = SpringDescription(
    mass: 1.0,
    stiffness: 250.0,
    damping: 18.973665961010276,
  );
  static const _sySpring = SpringDescription(
    mass: 1.0,
    stiffness: 300.0,
    damping: 24.24871130596428,
  );

  double _press = 0;
  double _pressTarget = 0;
  double _pressVel = 0;

  double _scaleX = 1.0;
  double _scaleXTarget = 1.0;
  double _scaleXVel = 0;

  double _scaleY = 1.0;
  double _scaleYTarget = 1.0;
  double _scaleYVel = 0;

  double _deformVel = 0;

  bool _dragging = false;
  double _dragBasePos = 0;
  double _dragAccumDx = 0;

  Duration? _lastTick;
  late final Ticker _ticker = createTicker(_onTick);

  @override
  void initState() {
    super.initState();
  }

  void _startTicker() {
    if (!_ticker.isActive) {
      _lastTick = null;
      _ticker.start();
    }
  }

  void _onTick(Duration elapsed) {
    final prev = _lastTick ?? elapsed;
    var dt = (elapsed - prev).inMicroseconds / 1e6;
    _lastTick = elapsed;
    if (dt <= 0) return;
    dt = dt.clamp(0.0, 0.032);

    final pSim = SpringSimulation(
      _pressSpring,
      _press,
      _pressTarget,
      _pressVel,
    );
    _press = pSim.x(dt).clamp(0.0, 1.1);
    _pressVel = pSim.dx(dt);
    if ((_press - _pressTarget).abs() < 0.001 && _pressVel.abs() < 0.01) {
      _press = _pressTarget;
      _pressVel = 0;
    }

    final sxSim = SpringSimulation(
      _sxSpring,
      _scaleX,
      _scaleXTarget,
      _scaleXVel,
    );
    _scaleX = sxSim.x(dt);
    _scaleXVel = sxSim.dx(dt);
    final sySim = SpringSimulation(
      _sySpring,
      _scaleY,
      _scaleYTarget,
      _scaleYVel,
    );
    _scaleY = sySim.x(dt);
    _scaleYVel = sySim.dx(dt);

    if (!_dragging) {
      _deformVel *= math.exp(-dt * 16.0);
      if (_deformVel.abs() < 0.003) _deformVel = 0;
    }

    final idle =
        !_dragging &&
        (_press - _pressTarget).abs() < 0.0008 &&
        _pressVel.abs() < 0.005 &&
        (_scaleX - _scaleXTarget).abs() < 0.001 &&
        _scaleXVel.abs() < 0.005 &&
        (_scaleY - _scaleYTarget).abs() < 0.001 &&
        _scaleYVel.abs() < 0.005 &&
        _deformVel == 0;

    if (mounted) setState(() {});
    if (idle) {
      _press = _pressTarget;
      _scaleX = _scaleXTarget;
      _scaleY = _scaleYTarget;
      _ticker.stop();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _onTapDown(TapDownDetails _) {
    _pressTarget = 1;
    _startTicker();
  }

  void _onTapUp(TapUpDetails d, double slotW) {
    if (_dragging) return;
    final idx = (d.localPosition.dx / slotW).floor().clamp(
      0,
      widget.items.length - 1,
    );
    _pressTarget = 0;
    // Subtle accentPressedScale pulse on release (Kyant accentPressedScale=1.2 -> damped here)
    _scaleX = 1.12;
    _scaleY = 1.12;
    _scaleXTarget = 1.0;
    _scaleYTarget = 1.0;
    _startTicker();
    widget.onTapIndex(idx);
  }

  void _onTapCancel() {
    if (!_dragging) {
      _pressTarget = 0;
      _startTicker();
    }
  }

  void _onDragStart(DragStartDetails _, double slotW) {
    _dragging = true;
    _dragBasePos = widget.position.value.clamp(
      0.0,
      (widget.items.length - 1).toDouble(),
    );
    _dragAccumDx = 0;
    _deformVel = 0;
    _pressTarget = 1;
    _startTicker();
  }

  void _onDragUpdate(DragUpdateDetails d, double slotW) {
    if (!_dragging) return;
    _dragAccumDx += d.delta.dx;
    final next = (_dragBasePos + _dragAccumDx / slotW).clamp(
      0.0,
      (widget.items.length - 1).toDouble(),
    );
    final prev = widget.position.value;
    // Track velocity from actual finger delta per update
    final vx = (next - prev) * 0.55; // in slots per event
    _deformVel = (_deformVel * 0.55 + vx * 1.6).clamp(-2.0, 2.0);
    widget.onDragUpdate(next);
  }

  void _onDragEnd(DragEndDetails d, double slotW) {
    _dragging = false;
    final vPages = ((d.primaryVelocity ?? 0) / slotW).clamp(-12.0, 12.0);
    _pressTarget = 0;

    // Release jelly impulse proportional to deformation (then springs to 1.0)
    final kick = _deformVel.abs().clamp(0.0, 1.5);
    _scaleX = 1.0 + kick * 0.05;
    _scaleY = 1.0 - kick * 0.04;
    _scaleXTarget = 1.0;
    _scaleYTarget = 1.0;
    _scaleXVel = 0;
    _scaleYVel = 0;
    _deformVel = 0;

    _startTicker();
    widget.onDragEnd(vPages);
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          18,
          0,
          18,
          bottomInset > 0 ? bottomInset + 2 : 10,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final barW = constraints.maxWidth;
              final slotW = barW / widget.items.length;

              const barH = 56.0;
              const contentPadding = 4.0;
              final contentH = barH - contentPadding * 2; // 48dp

              // Coolapk's 48dp width is for its narrower 5-item layout. With
              // 4 items our slot is wider, so fill the slot minus breathing room.
              final restDropletW = (slotW - 10.0).clamp(54.0, 94.0);
              final dropletRestH = math.min(contentH + 6.0, barH - 2.0);

              // Velocity stretch (Kyant ࢺ / ࢻ formulas)
              final vxTerm = (_deformVel * 0.75).clamp(-0.2, 0.2);
              final vyTerm = (_deformVel * 0.25).clamp(-0.2, 0.2);
              final velScaleX = 1.0 / (1.0 - vxTerm);
              final velScaleY = 1.0 - vyTerm;

              // Reference frame: Coolapk's sliding lens is roughly 90-96dp
              // wide and 67-72dp tall, extending past the 56dp bar on both sides.
              final press = _press.clamp(0.0, 1.0);
              final pressScaleY = 1.0 + press * 0.33;
              final pressScaleX = 1.0 + press * 0.30;

              final totalScaleX = (pressScaleX * _scaleX * velScaleX).clamp(
                0.7,
                1.5,
              );
              final totalScaleY = (pressScaleY * _scaleY * velScaleY).clamp(
                0.75,
                1.5,
              );

              final dropletW = restDropletW * totalScaleX;
              final dropletH = dropletRestH * totalScaleY;
              final radius = math.min(dropletW, dropletH) / 2;

              return SizedBox(
                width: barW,
                height: barH + 14,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // 1. Outer glass bar (56dp)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 7,
                      height: barH,
                      child: const _CapsuleBarSurface(),
                    ),

                    // 2. Glass droplet BELOW icons (repositioned via ValueListenableBuilder
                    //    directly from single position source -> zero jitter)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 7,
                      height: barH,
                      child: ValueListenableBuilder<double>(
                        valueListenable: widget.position,
                        builder: (context, rawPos, child) {
                          final pos = rawPos.clamp(
                            0.0,
                            (widget.items.length - 1).toDouble(),
                          );
                          final centerX = pos * slotW + slotW / 2;
                          return Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Positioned(
                                left: centerX - dropletW / 2,
                                top: (barH - dropletH) / 2,
                                width: dropletW,
                                height: dropletH,
                                child: _GlassDroplet(
                                  radius: radius,
                                  press: press,
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),

                    // 3. Slot icons & labels ABOVE droplet (always 100% sharp)
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 7,
                      height: barH,
                      child: Padding(
                        // Only vertical padding: the four slots span the full bar
                        // width so icon centers and droplet centers share the exact
                        // same slot axis. Horizontal padding shifted icons 4dp right.
                        padding: const EdgeInsets.symmetric(
                          vertical: contentPadding,
                        ),
                        child: ValueListenableBuilder<double>(
                          valueListenable: widget.position,
                          builder: (context, rawPos, child) {
                            final pos = rawPos.clamp(
                              0.0,
                              (widget.items.length - 1).toDouble(),
                            );
                            return Row(
                              children: List.generate(widget.items.length, (i) {
                                final item = widget.items[i];
                                final active = (1.0 - (i - pos).abs()).clamp(
                                  0.0,
                                  1.0,
                                );
                                return SizedBox(
                                  width: slotW,
                                  height: contentH,
                                  child: _TabSlotView(
                                    item: item,
                                    active: active,
                                  ),
                                );
                              }),
                            );
                          },
                        ),
                      ),
                    ),

                    // 4. Touch layer on top for tap & horizontal drag
                    Positioned(
                      left: 0,
                      right: 0,
                      top: 4,
                      height: barH + 6,
                      child: RawGestureDetector(
                        behavior: HitTestBehavior.opaque,
                        gestures: <Type, GestureRecognizerFactory>{
                          TapGestureRecognizer:
                              GestureRecognizerFactoryWithHandlers<
                                TapGestureRecognizer
                              >(() => TapGestureRecognizer(), (instance) {
                                instance.onTapDown = _onTapDown;
                                instance.onTapCancel = _onTapCancel;
                                instance.onTapUp = (d) => _onTapUp(d, slotW);
                              }),
                          _WideSlopHorizontalDragRecognizer:
                              GestureRecognizerFactoryWithHandlers<
                                _WideSlopHorizontalDragRecognizer
                              >(() => _WideSlopHorizontalDragRecognizer(), (
                                instance,
                              ) {
                                instance.onStart = (d) =>
                                    _onDragStart(d, slotW);
                                instance.onUpdate = (d) =>
                                    _onDragUpdate(d, slotW);
                                instance.onEnd = (d) => _onDragEnd(d, slotW);
                                instance.onCancel = _onTapCancel;
                              }),
                        },
                        child: const SizedBox.expand(),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _TabSlotView extends StatelessWidget {
  final DockItem item;
  final double active;
  const _TabSlotView({required this.item, required this.active});

  @override
  Widget build(BuildContext context) {
    final color = Color.lerp(
      const Color(0xFF4E545C),
      const Color(0xFF12967D), // Coolapk measured teal accent ~rgb(18,150,125)
      active,
    )!;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(item.icon, size: 21, color: color),
        const SizedBox(height: 3),
        Text(
          item.label,
          maxLines: 1,
          style: TextStyle(
            fontSize: 11,
            height: 1.0,
            fontWeight: active > 0.5 ? FontWeight.w600 : FontWeight.w500,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _CapsuleBarSurface extends StatelessWidget {
  const _CapsuleBarSurface();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.07),
            blurRadius: 22,
            spreadRadius: -5,
            offset: const Offset(0, 6),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.045),
            blurRadius: 5,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: 4.0, sigmaY: 4.0),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(28),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.white.withValues(alpha: 0.42),
                  Colors.white.withValues(alpha: 0.27),
                  Colors.white.withValues(alpha: 0.22),
                ],
                stops: const [0.0, 0.55, 1.0],
              ),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.92),
                width: 0.8,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Clear liquid-glass lens (no frosted fill): transparent center, refracted
/// colored edge, inner shadow, directional rim light and specular highlights.
class _GlassDroplet extends StatelessWidget {
  final double radius;
  final double press;
  const _GlassDroplet({required this.radius, required this.press});

  @override
  Widget build(BuildContext context) {
    final br = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: br,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.075 + press * 0.035),
            blurRadius: 10 + press * 6,
            spreadRadius: -2,
            offset: Offset(0, 3 + press * 2),
          ),
          BoxShadow(
            color: const Color(0xFF0F766E)
                .withValues(alpha: 0.055 + press * 0.05),
            blurRadius: 12 + press * 7,
            spreadRadius: -2,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: br,
        child: CustomPaint(
          painter: _LiquidDropletPainter(radius: radius, press: press),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

class _LiquidDropletPainter extends CustomPainter {
  final double radius;
  final double press;
  const _LiquidDropletPainter({required this.radius, required this.press});

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final r = radius.clamp(0.0, math.min(size.width, size.height) / 2);
    final outer = RRect.fromRectAndRadius(rect, Radius.circular(r));
    final inner = outer.deflate(0.9);

    // Convex lens volume: nearly clear at the center, denser light bending at
    // the rim. This avoids the flat white "frosted glass" look.
    final bodyPaint = Paint()
      ..shader = RadialGradient(
        center: const Alignment(-0.28, -0.38),
        radius: 1.05,
        colors: [
          Colors.white.withValues(alpha: 0.11 + press * 0.03),
          Colors.white.withValues(alpha: 0.015),
          const Color(0xFF0D9488).withValues(alpha: 0.04),
          const Color(0xFF083B36).withValues(alpha: 0.07 + press * 0.025),
        ],
        stops: const [0.0, 0.42, 0.78, 1.0],
      ).createShader(rect);
    canvas.drawRRect(outer, bodyPaint);

    // Inner shadow ring: the optical thickness at the glass edge.
    final innerShadow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..color = const Color(0xFF064E48).withValues(alpha: 0.09 + press * 0.04)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.2);
    canvas.save();
    canvas.clipRRect(outer);
    canvas.drawRRect(outer.deflate(2.1), innerShadow);
    canvas.restore();

    // Top-left specular reflection.
    final topSpec = Paint()
      ..color = Colors.white.withValues(alpha: 0.62 + press * 0.1)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.6);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width * 0.36, size.height * 0.16),
        width: size.width * (0.42 + press * 0.06),
        height: size.height * 0.13,
      ),
      topSpec,
    );

    // Bottom-right caustic bounce.
    final caustic = Paint()
      ..color = const Color(0xFFB9FFF4).withValues(alpha: 0.36 + press * 0.14)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.8);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width * 0.62, size.height * 0.86),
        width: size.width * (0.42 + press * 0.08),
        height: size.height * 0.08,
      ),
      caustic,
    );

    // Chromatic dispersion: cool light on one edge, teal refraction on the other.
    final cyanRim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = const Color(0xFF7DD3FC).withValues(alpha: 0.46);
    canvas.drawRRect(
      outer.deflate(0.35).shift(const Offset(0.45, 0.4)),
      cyanRim,
    );

    final tealRim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.75
      ..color = const Color(0xFF0D9488).withValues(alpha: 0.32);
    canvas.drawRRect(
      outer.deflate(0.55).shift(const Offset(-0.35, -0.25)),
      tealRim,
    );

    // Prismatic refraction bands along the top and bottom lens rims.
    // Clipped to thin horizontal strips so the liquid reads as curved glass
    // instead of a uniform glowing border.
    canvas.save();
    canvas.clipRRect(outer);
    final prism = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.8 + press * 0.8
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.0)
      ..shader = const LinearGradient(
        colors: [
          Color(0x667DD3FC),
          Color(0x553B82F6),
          Color(0x00FFFFFF),
          Color(0x66FDBA74),
          Color(0x667DD3FC),
        ],
        stops: [0.0, 0.24, 0.5, 0.74, 1.0],
      ).createShader(rect);
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 1.5, size.width, 7.5 + press * 1.5));
    canvas.drawRRect(outer.deflate(3.2), prism);
    canvas.restore();
    canvas.save();
    canvas.clipRect(
      Rect.fromLTWH(
        0,
        size.height - 8.5 - press * 1.5,
        size.width,
        7.0 + press * 1.5,
      ),
    );
    canvas.drawRRect(outer.deflate(3.2), prism);
    canvas.restore();
    canvas.restore();

    // Crisp directional rim highlight.
    final rimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.15
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Colors.white.withValues(alpha: 0.98),
          Colors.white.withValues(alpha: 0.42),
          Colors.white.withValues(alpha: 0.72),
          const Color(0xFFCFFAFE).withValues(alpha: 0.88),
        ],
        stops: const [0.0, 0.34, 0.68, 1.0],
      ).createShader(rect);
    canvas.drawRRect(inner, rimPaint);

    // Inner glint near the top rim gives thickness without a white frost fill.
    final glint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.7
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.white.withValues(alpha: 0.78),
          Colors.white.withValues(alpha: 0.0),
        ],
      ).createShader(rect);
    canvas.drawRRect(inner.deflate(1.35), glint);
  }

  @override
  bool shouldRepaint(covariant _LiquidDropletPainter oldDelegate) =>
      oldDelegate.radius != radius || oldDelegate.press != press;
}

class _WideSlopHorizontalDragRecognizer
    extends HorizontalDragGestureRecognizer {
  _WideSlopHorizontalDragRecognizer() : super() {
    // Require a clear horizontal drag (36 logical px ~ 10mm? no: 36px at 3.25x = 11dp)
    // Default touchSlop is 18 logical px (~5.5mm at 520dpi = 18/3.25=5.5dp, fine for taps).
    // Keep default touchSlop so fast drags start immediately; tap recognizer wins if drag never crosses slop.
  }
}
