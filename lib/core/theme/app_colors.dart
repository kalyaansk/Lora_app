import 'package:flutter/material.dart';

class AppColors {
  // Brand & Semantic Roles (from Stitch Design System)
  static const Color primarySos = Color(0xFFFF4B3A); // Vivid Warm Coral-Red for SOS & Distress
  static const Color secondaryTelemetry = Color(0xFF2563EB); // Electric Sapphire Blue for Telemetry & Waypoints
  static const Color tertiarySuccess = Color(0xFF10B981); // Emerald Green for Packet ACK & Online Status
  static const Color warning = Color(0xFFF59E0B); // Amber for Queued / Retrying / Low Battery

  // Surfaces & Canvas
  static const Color canvas = Color(0xFFF7F6F2); // Warm Organic Matte White
  static const Color cardSurface = Color(0xFFFFFFFF); // Crisp Pure White
  static const Color cardSurfaceMuted = Color(0xFFF0EDEC);
  static const Color surfaceContainerLowest = Color(0xFFFFFFFF);

  // Typography & Neutrals
  static const Color obsidianText = Color(0xFF111111); // Deep Obsidian for High-Contrast Text
  static const Color secondaryText = Color(0xFF666666); // Slate Charcoal for Telemetry Metadata
  static const Color mutedText = Color(0xFF8E8E93);
  static const Color borderHairline = Color(0xFFEAE7E1); // Subtle hairline stroke

  // Liquid Glass Elements
  static const Color glassBackground = Color(0xC7FFFFFF); // ~78% White Frosted
  static const Color glassBackgroundSubtle = Color(0x99FFFFFF); // ~60% White
  static const Color glassBackgroundElevated = Color(0xEBFFFFFF); // ~92% White
  static const Color glassBorder = Color(0x66FFFFFF); // 40% White Highlight
  static const Color glassBorderSpecular = Color(0xB3FFFFFF); // 70% White Specular
  static const Color glassBorderHairline = Color(0x14000000); // 8% Crisp Perimeter
  static const Color glassShadow = Color(0x14121212); // ~8% Ambient Shadow
  static const Color glassGlowCoral = Color(0x30FF4B3A); // Ambient Glow for SOS
  static const Color glassGlowSapphire = Color(0x262563EB); // Ambient Glow for Telemetry
  static const Color glassGlowEmerald = Color(0x2610B981); // Ambient Glow for Connectivity
}
