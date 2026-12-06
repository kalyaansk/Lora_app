import 'dart:ui';
import 'package:flutter/material.dart';
import '../models/node_status.dart';
import '../theme/app_colors.dart';
import '../theme/liquid_glass_theme.dart';
import 'liquid_glass_pressable.dart';

class NodeStatusBadge extends StatelessWidget {
  final NodeStatus status;
  final VoidCallback? onTap;

  const NodeStatusBadge({
    super.key,
    required this.status,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    Color indicatorColor;
    String statusText;

    switch (status.connectionState) {
      case NodeConnectionState.connected:
        indicatorColor = AppColors.tertiarySuccess;
        statusText = status.nodeName;
        break;
      case NodeConnectionState.connecting:
        indicatorColor = AppColors.warning;
        statusText = 'Connecting...';
        break;
      case NodeConnectionState.reconnecting:
        indicatorColor = AppColors.warning;
        statusText = 'Reconnecting...';
        break;
      case NodeConnectionState.error:
        indicatorColor = AppColors.primarySos;
        statusText = 'Node Unreachable';
        break;
      case NodeConnectionState.disconnected:
        indicatorColor = AppColors.mutedText;
        statusText = 'Disconnected';
        break;
    }

    Widget badgeContent = Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
        boxShadow: LiquidGlassTheme.elevationSubtle,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
        child: BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: LiquidGlassTheme.blurStandard,
            sigmaY: LiquidGlassTheme.blurStandard,
          ),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: AppColors.glassBackground,
              borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
              border: Border.all(
                color: AppColors.glassBorderSpecular,
                width: 1.0,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Glowing Animated Status Dot
                AnimatedContainer(
                  duration: LiquidGlassTheme.durationMedium,
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: indicatorColor,
                    boxShadow: [
                      BoxShadow(
                        color: indicatorColor.withValues(alpha: 0.5),
                        blurRadius: 6,
                        spreadRadius: 1.5,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  statusText,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.obsidianText,
                    letterSpacing: 0.1,
                  ),
                ),
                if (status.isConnected && status.lastRssi != null) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.secondaryTelemetry.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
                      border: Border.all(
                        color: AppColors.secondaryTelemetry.withValues(alpha: 0.25),
                        width: 0.8,
                      ),
                    ),
                    child: Text(
                      '${status.lastRssi} dBm',
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.secondaryTelemetry,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );

    if (onTap != null) {
      return LiquidGlassPressable(
        onTap: onTap,
        child: badgeContent,
      );
    }

    return badgeContent;
  }
}
