import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

/// Luminous ambient background that sits beneath screens.
/// Supplies subtle, diffuse warm coral and electric sapphire ambient mesh highlights
/// so that overlaying BackdropFilter glass surfaces have tangible optical light and depth
/// to refract and blur, instead of blurring a flat solid canvas.
class LiquidGlassBackground extends StatelessWidget {
  final Widget child;
  final bool showAmbientOrbs;

  const LiquidGlassBackground({
    super.key,
    required this.child,
    this.showAmbientOrbs = true,
  });

  @override
  Widget build(BuildContext context) {
    if (!showAmbientOrbs) {
      return ColoredBox(
        color: AppColors.canvas,
        child: child,
      );
    }

    final size = MediaQuery.of(context).size;

    return Stack(
      children: [
        // Base warm organic canvas
        const Positioned.fill(
          child: ColoredBox(color: AppColors.canvas),
        ),

        // Upper-right diffuse neutral pearl/slate ambient glow (no red tint)
        Positioned(
          top: -size.width * 0.25,
          right: -size.width * 0.2,
          width: size.width * 0.85,
          height: size.width * 0.85,
          child: IgnorePointer(
            child: Container(
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    Color(0x0C000000), // ~5% soft neutral depth
                    Color(0x04000000),
                    Colors.transparent,
                  ],
                  stops: [0.0, 0.45, 1.0],
                ),
              ),
            ),
          ),
        ),

        // Lower-left subtle sapphire telemetry wash (Radio & Vector link depth)
        Positioned(
          bottom: size.height * 0.12,
          left: -size.width * 0.3,
          width: size.width * 0.9,
          height: size.width * 0.9,
          child: IgnorePointer(
            child: Container(
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    Color(0x122563EB), // ~7% Sapphire Blue
                    Color(0x052563EB),
                    Colors.transparent,
                  ],
                  stops: [0.0, 0.5, 1.0],
                ),
              ),
            ),
          ),
        ),

        // Screen Content
        Positioned.fill(
          child: child,
        ),
      ],
    );
  }
}
