import 'dart:ui';
import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import '../theme/liquid_glass_theme.dart';
import 'liquid_glass_pressable.dart';

enum LiquidGlassTier { standard, elevated, subtle, dark }

class LiquidGlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final double borderRadius;
  final VoidCallback? onTap;
  final Color? backgroundColor;
  final LiquidGlassTier tier;
  final bool enablePressFeedback;
  final double? width;
  final double? height;

  const LiquidGlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.margin = EdgeInsets.zero,
    this.borderRadius = LiquidGlassTheme.radiusStandard,
    this.onTap,
    this.backgroundColor,
    this.tier = LiquidGlassTier.standard,
    this.enablePressFeedback = true,
    this.width,
    this.height,
  });

  @override
  Widget build(BuildContext context) {
    List<BoxShadow> shadows;
    double blurSigma;
    Gradient surfaceGradient;
    Color borderColor;

    switch (tier) {
      case LiquidGlassTier.elevated:
        shadows = LiquidGlassTheme.elevationFloating;
        blurSigma = LiquidGlassTheme.blurFloating;
        surfaceGradient = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xF5FFFFFF), // 96% top-left
            Color(0xE0FFFFFF), // 88% bottom-right
          ],
        );
        borderColor = AppColors.glassBorderSpecular;
        break;
      case LiquidGlassTier.subtle:
        shadows = LiquidGlassTheme.elevationSubtle;
        blurSigma = LiquidGlassTheme.blurSubtle;
        surfaceGradient = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xD0FFFFFF),
            Color(0xB0FFFFFF),
          ],
        );
        borderColor = AppColors.glassBorder;
        break;
      case LiquidGlassTier.dark:
        shadows = LiquidGlassTheme.elevationCard;
        blurSigma = LiquidGlassTheme.blurStandard;
        surfaceGradient = LiquidGlassTheme.darkGlassSurfaceGradient;
        borderColor = const Color(0x33FFFFFF);
        break;
      case LiquidGlassTier.standard:
        shadows = LiquidGlassTheme.elevationCard;
        blurSigma = LiquidGlassTheme.blurStandard;
        surfaceGradient = LiquidGlassTheme.glassSurfaceGradient;
        borderColor = const Color(0x70FFFFFF);
        break;
    }

    Widget cardContent = Container(
      width: width,
      height: height,
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(borderRadius),
        boxShadow: shadows,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(borderRadius),
              color: backgroundColor,
              gradient: backgroundColor == null ? surfaceGradient : null,
              border: Border.all(
                color: borderColor,
                width: 1.2,
              ),
            ),
            child: child,
          ),
        ),
      ),
    );

    if (onTap != null && enablePressFeedback) {
      return LiquidGlassPressable(
        onTap: onTap,
        child: cardContent,
      );
    }

    return cardContent;
  }
}
