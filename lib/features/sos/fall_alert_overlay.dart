import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/services/fall_detection_service.dart';
import '../../core/services/location_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/liquid_glass_theme.dart';
import '../../core/widgets/liquid_glass_pressable.dart';

/// Full-screen high-priority Liquid Glass overlay displayed when an automatic fall event is detected.
class FallAlertOverlay extends StatelessWidget {
  final VoidCallback? onNavigateToChat;

  const FallAlertOverlay({
    super.key,
    this.onNavigateToChat,
  });

  @override
  Widget build(BuildContext context) {
    final fallService = context.watch<FallDetectionService>();
    final state = fallService.state;

    // Only render when active
    if (state == FallDetectionState.idle) {
      return const SizedBox.shrink();
    }

    final locationService = context.watch<LocationService>();
    final pos = locationService.currentPosition;
    final totalSeconds = fallService.settings.countdownSeconds;
    final remaining = fallService.remainingSeconds;
    final progress = totalSeconds > 0 ? (remaining / totalSeconds) : 0.0;

    return Positioned.fill(
      child: Material(
        color: Colors.transparent,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            color: Colors.black.withValues(alpha: 0.72),
            child: SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                  child: state == FallDetectionState.dispatched
                      ? _buildDispatchedCard(context, fallService)
                      : state == FallDetectionState.canceled
                          ? _buildCanceledCard(context)
                          : _buildCountdownCard(context, fallService, pos, remaining, progress),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCountdownCard(
    BuildContext context,
    FallDetectionService fallService,
    dynamic pos,
    int remaining,
    double progress,
  ) {
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(maxWidth: 380),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      decoration: BoxDecoration(
        color: const Color(0xFF1C1313).withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: AppColors.primarySos.withValues(alpha: 0.6),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primarySos.withValues(alpha: 0.35),
            blurRadius: 24,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Header Badge
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: AppColors.primarySos.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
              border: Border.all(
                color: AppColors.primarySos,
                width: 1.0,
              ),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.warning_amber_rounded, color: AppColors.primarySos, size: 15),
                SizedBox(width: 5),
                Text(
                  'AUTOMATIC FALL DETECTED',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                    color: AppColors.primarySos,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // High-visibility Circular Countdown Timer
          SizedBox(
            width: 104,
            height: 104,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 104,
                  height: 104,
                  child: CircularProgressIndicator(
                    value: progress,
                    strokeWidth: 7,
                    backgroundColor: Colors.white12,
                    valueColor: const AlwaysStoppedAnimation<Color>(AppColors.primarySos),
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '$remaining',
                      style: const TextStyle(
                        fontSize: 38,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        height: 1.0,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 1),
                    const Text(
                      'SECONDS',
                      style: TextStyle(
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.0,
                        color: Colors.white60,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          const Text(
            'Are you okay?',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Emergency SOS with location will automatically broadcast over LoRa if not canceled.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: Colors.white70,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 14),

          // Telemetry details: G-force & GPS
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.06),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white12, width: 0.8),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.speed_rounded, size: 13, color: AppColors.secondaryTelemetry),
                        SizedBox(width: 4),
                        Text('IMPACT FORCE', style: TextStyle(fontSize: 10, color: Colors.white60, fontWeight: FontWeight.w700)),
                      ],
                    ),
                    Flexible(
                      child: Text(
                        fallService.lastFallG != null
                            ? '${fallService.lastFallG!.toStringAsFixed(2)} g'
                            : '≥ 2.50 g',
                        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: Colors.white),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const Divider(color: Colors.white10, height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.my_location_rounded, size: 13, color: AppColors.tertiarySuccess),
                        SizedBox(width: 4),
                        Text('GPS DISPATCH', style: TextStyle(fontSize: 10, color: Colors.white60, fontWeight: FontWeight.w700)),
                      ],
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        pos != null
                            ? '${pos.latitude.toStringAsFixed(4)}, ${pos.longitude.toStringAsFixed(4)}'
                            : 'Acquiring GPS fix...',
                        style: const TextStyle(fontSize: 10.5, fontFamily: 'monospace', color: Colors.white),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Prominent "I'M OK — CANCEL SOS" Button
          LiquidGlassPressable(
            onTap: () => fallService.cancelFallAlert(),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF2E7D32), Color(0xFF1B5E20)],
                ),
                borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF2E7D32).withValues(alpha: 0.4),
                    blurRadius: 14,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.check_circle_outline_rounded, color: Colors.white, size: 20),
                  SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      "I'M OK — CANCEL SOS",
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.4,
                        color: Colors.white,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCanceledCard(BuildContext context) {
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(maxWidth: 380),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xFF162418).withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.tertiarySuccess, width: 1.2),
      ),
      child: const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.check_circle_rounded, color: AppColors.tertiarySuccess, size: 54),
          SizedBox(height: 12),
          Text(
            'FALL ALERT CANCELED',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: Colors.white,
            ),
          ),
          SizedBox(height: 6),
          Text(
            'Alarm sound stopped. Automatic LoRa dispatch aborted.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: Colors.white70),
          ),
        ],
      ),
    );
  }

  Widget _buildDispatchedCard(BuildContext context, FallDetectionService fallService) {
    final success = fallService.lastDispatchSuccess;

    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(maxWidth: 400),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xFF1E1414).withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(28),
        border: Border.all(
          color: success ? AppColors.primarySos : AppColors.warning,
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: (success ? AppColors.primarySos : AppColors.warning).withValues(alpha: 0.3),
            blurRadius: 24,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            success ? Icons.emergency_share_rounded : Icons.warning_rounded,
            color: success ? AppColors.primarySos : AppColors.warning,
            size: 56,
          ),
          const SizedBox(height: 14),
          Text(
            success ? 'FALL SOS BROADCASTED' : 'BROADCAST FAILED',
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w900,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            success
                ? 'Emergency beacon transmitted over 433 MHz SX1278 LoRa radio to Node B and peer trekkers.'
                : 'Failed to communicate with local Node A over Wi-Fi. Check node power.',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: Colors.white70),
          ),
          const SizedBox(height: 16),

          // Payload summary box
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.black45,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.radio_rounded, size: 14, color: AppColors.secondaryTelemetry),
                    SizedBox(width: 5),
                    Text(
                      'LORA PACKET CONTENT',
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.white60),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  fallService.dispatchedPayload ?? 'SOS BROADCAST: [Fall / Possible Unconsciousness]',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontFamily: 'monospace',
                    color: Colors.white,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          Row(
            children: [
              Expanded(
                child: LiquidGlassPressable(
                  onTap: () {
                    fallService.dismissDispatchedDialog();
                    onNavigateToChat?.call();
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      color: AppColors.primarySos,
                      borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
                    ),
                    child: const Center(
                      child: Text(
                        'View in Chat',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: LiquidGlassPressable(
                  onTap: () => fallService.dismissDispatchedDialog(),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: const Center(
                      child: Text(
                        'Dismiss',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
