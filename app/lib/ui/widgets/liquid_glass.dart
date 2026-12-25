import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Reusable liquid glass container: multi-layer backdrop blur, frosted gradient,
/// top specular rim highlight and soft ambient shadow.
class LiquidGlass extends StatelessWidget {
  final Widget child;
  final BorderRadius borderRadius;
  final EdgeInsetsGeometry padding;
  final double blurSigma;
  final double tintOpacity;
  final Color tintColor;
  final bool strongShadow;

  const LiquidGlass({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(28)),
    this.padding = EdgeInsets.zero,
    this.blurSigma = 26,
    this.tintOpacity = 0.68,
    this.tintColor = Colors.white,
    this.strongShadow = true,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: [
          if (strongShadow) ...[
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.09),
              blurRadius: 28,
              spreadRadius: -6,
              offset: const Offset(0, 10),
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ],
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              borderRadius: borderRadius,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  tintColor.withValues(alpha: tintOpacity + 0.14),
                  tintColor.withValues(alpha: tintOpacity - 0.1),
                  tintColor.withValues(alpha: tintOpacity - 0.02),
                ],
              ),
              border: Border.all(
                color: Colors.white.withValues(alpha: isDark ? 0.18 : 0.75),
                width: 1.1,
              ),
            ),
            child: Stack(
              children: [
                // Inner specular highlight along top rim
                Positioned(
                  left: 18,
                  right: 18,
                  top: 0,
                  height: 1.2,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          Colors.white.withValues(alpha: 0.0),
                          Colors.white.withValues(alpha: 0.9),
                          Colors.white.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  ),
                ),
                child,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
