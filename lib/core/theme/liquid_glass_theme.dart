import 'package:flutter/material.dart';

/// Centralized Liquid Glass design tokens, elevation specs, and motion curves.
class LiquidGlassTheme {
  // Blur Intensities
  static const double blurSubtle = 12.0;
  static const double blurStandard = 18.0;
  static const double blurFloating = 24.0;
  static const double blurHeavy = 32.0;

  // Corner Radii
  static const double radiusSmall = 14.0;
  static const double radiusStandard = 24.0;
  static const double radiusLarge = 30.0;
  static const double radiusPill = 9999.0;

  // Motion Curves & Durations
  static const Duration durationFast = Duration(milliseconds: 180);
  static const Duration durationMedium = Duration(milliseconds: 300);
  static const Duration durationGlide = Duration(milliseconds: 360);
  static const Duration durationSlow = Duration(milliseconds: 480);

  static const Curve curveFluid = Curves.easeOutCubic;
  static const Curve curveSpring = Cubic(0.2, 0.9, 0.3, 1.05);
  static const Curve curveStandard = Curves.easeInOutCubic;

  // Specular Light-Catching Gradients
  static const LinearGradient specularHighlightGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xCCFFFFFF), // 80% light on top-left edge
      Color(0x40FFFFFF), // 25% mid transition
      Color(0x1AFFFFFF), // 10% bottom-right falloff
    ],
    stops: [0.0, 0.45, 1.0],
  );

  static const LinearGradient glassSurfaceGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Color(0xD9FFFFFF), // 85% white top
      Color(0xB3FFFFFF), // 70% white bottom for light transmission
    ],
  );

  static const LinearGradient darkGlassSurfaceGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xF01A1A1A),
      Color(0xFA111111),
    ],
  );

  // Elevation Drop Shadows
  static const List<BoxShadow> elevationFloating = [
    BoxShadow(
      color: Color(0x18000000),
      offset: Offset(0, 14),
      blurRadius: 36,
      spreadRadius: -4,
    ),
    BoxShadow(
      color: Color(0x0C000000),
      offset: Offset(0, 4),
      blurRadius: 12,
      spreadRadius: -2,
    ),
  ];

  static const List<BoxShadow> elevationCard = [
    BoxShadow(
      color: Color(0x0F000000),
      offset: Offset(0, 8),
      blurRadius: 24,
      spreadRadius: -3,
    ),
    BoxShadow(
      color: Color(0x08000000),
      offset: Offset(0, 2),
      blurRadius: 8,
      spreadRadius: -1,
    ),
  ];

  static const List<BoxShadow> elevationSubtle = [
    BoxShadow(
      color: Color(0x0A000000),
      offset: Offset(0, 4),
      blurRadius: 12,
      spreadRadius: -2,
    ),
  ];

  // Inset pill shadow for selected segmented control
  static const List<BoxShadow> insetPillShadow = [
    BoxShadow(
      color: Color(0x14000000),
      offset: Offset(0, 3),
      blurRadius: 8,
      spreadRadius: 0,
    ),
    BoxShadow(
      color: Color(0x08000000),
      offset: Offset(0, 1),
      blurRadius: 3,
      spreadRadius: 0,
    ),
  ];
}
