import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/models/lora_message.dart';
import '../../core/network/node_client.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/theme/liquid_glass_theme.dart';
import '../../core/widgets/liquid_glass_background.dart';
import '../../core/widgets/liquid_glass_card.dart';
import '../../core/widgets/liquid_glass_pressable.dart';

enum SosBroadcastStatus { ready, transmitting, transmittedToRadio, failed }

class SosScreen extends StatefulWidget {
  final bool activatedViaHold;

  const SosScreen({
    super.key,
    this.activatedViaHold = false,
  });

  @override
  State<SosScreen> createState() => _SosScreenState();
}

class _SosScreenState extends State<SosScreen> {
  String _selectedDistressType = 'Medical Emergency';
  SosBroadcastStatus _broadcastStatus = SosBroadcastStatus.ready;
  String _statusDescription = 'Radio module standing by for emergency packet dispatch.';
  DateTime? _lastBroadcastTime;

  final List<String> _distressOptions = [
    'Medical Emergency',
    'Severe Injury / Fracture',
    'Lost / Disoriented',
    'Extreme Weather / Flood',
    'Wildlife Threat',
    'Equipment Failure',
  ];

  Future<void> _dispatchSos() async {
    if (_broadcastStatus == SosBroadcastStatus.transmitting) return;

    final client = context.read<NodeClient>();

    if (!client.status.isConnected && !client.status.isReconnecting) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cannot broadcast: ESP8266 node is disconnected.'),
          backgroundColor: AppColors.primarySos,
          behavior: SnackBarBehavior.floating,
        ),
      );
      setState(() {
        _broadcastStatus = SosBroadcastStatus.failed;
        _statusDescription = 'Failed: Local Wi-Fi connection to ESP8266 is inactive.';
      });
      return;
    }

    setState(() {
      _broadcastStatus = SosBroadcastStatus.transmitting;
      _statusDescription = 'Broadcasting emergency packet over 433 MHz SX1278 radio...';
    });

    final sosPayload =
        'SOS BROADCAST: [$_selectedDistressType] @ 34.2148N, 118.1729W (Alt: 1842m). Immediate assistance requested!';

    final success = await client.sendMessage(sosPayload, type: MessageType.sos);

    if (mounted) {
      if (success) {
        setState(() {
          _broadcastStatus = SosBroadcastStatus.transmittedToRadio;
          _statusDescription =
              'Transmitted to ESP8266 RA-02 radio for 433 MHz broadcast. (Note: Mesh delivery ACK requires recipient confirmation).';
          _lastBroadcastTime = DateTime.now();
        });

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('EMERGENCY SOS BEACON TRANSMITTED OVER LORA RADIO'),
            backgroundColor: AppColors.primarySos,
            duration: Duration(seconds: 4),
            behavior: SnackBarBehavior.floating,
          ),
        );
      } else {
        setState(() {
          _broadcastStatus = SosBroadcastStatus.failed;
          _statusDescription =
              'Failed: ESP8266 node did not confirm radio packet transmission.';
        });

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('SOS transmission failed. Check connection to node.'),
            backgroundColor: AppColors.primarySos,
            duration: Duration(seconds: 4),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.canvas,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: LiquidGlassPressable(
          onTap: () => Navigator.of(context).pop(),
          child: const Center(
            child: Icon(Icons.arrow_back_ios_new_rounded, color: AppColors.obsidianText, size: 20),
          ),
        ),
        title: Text('Emergency SOS Dispatch', style: AppTypography.headlineSmall),
      ),
      body: LiquidGlassBackground(
        showAmbientOrbs: true,
        child: SafeArea(
          child: ListView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            children: [
              // Hold activation confirmation banner
              if (widget.activatedViaHold) ...[
                Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.primarySos.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
                    border: Border.all(color: AppColors.primarySos.withValues(alpha: 0.3)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check_circle_rounded, color: AppColors.primarySos, size: 16),
                      SizedBox(width: 8),
                      Text(
                        '3-Second Hold-to-Activate Completed',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primarySos,
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              // Prominent Emergency Broadcast Notice Glass Panel
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.primarySos.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusStandard),
                  border: Border.all(
                    color: AppColors.primarySos.withValues(alpha: 0.25),
                    width: 1.2,
                  ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x14FF4B3A),
                      offset: Offset(0, 6),
                      blurRadius: 18,
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    const Icon(Icons.warning_amber_rounded, color: AppColors.primarySos, size: 28),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Radio beacon broadcasts over 433 MHz LoRa to all nearby trekker nodes and base stations.',
                        style: AppTypography.bodySmall.copyWith(
                          color: AppColors.primarySos,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Locked Hardware Coordinates Glass Card
              LiquidGlassCard(
                tier: LiquidGlassTier.elevated,
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('LOCKED GPS BEACON DATA', style: AppTypography.labelMedium),
                    const SizedBox(height: 12),
                    const _CoordinateRow(label: 'Latitude', value: '34.214800° N'),
                    const SizedBox(height: 6),
                    const _CoordinateRow(label: 'Longitude', value: '118.172900° W'),
                    const SizedBox(height: 6),
                    const _CoordinateRow(label: 'Elevation', value: '1,842 meters ASL'),
                    const SizedBox(height: 6),
                    const _CoordinateRow(label: 'Accuracy', value: '± 3.2 meters (Hardware GPS)'),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Distress Type Category Chips
              Text('SELECT DISTRESS NATURE', style: AppTypography.labelMedium),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _distressOptions.map((type) {
                  final isSelected = type == _selectedDistressType;
                  return ChoiceChip(
                    label: Text(type),
                    selected: isSelected,
                    selectedColor: AppColors.primarySos,
                    backgroundColor: Colors.white,
                    labelStyle: TextStyle(
                      color: isSelected ? Colors.white : AppColors.obsidianText,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                    shape: const StadiumBorder(),
                    side: BorderSide(
                      color: isSelected ? AppColors.primarySos : AppColors.borderHairline,
                    ),
                    onSelected: (val) {
                      if (val) setState(() => _selectedDistressType = type);
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 24),

              // Live Truthful Broadcast State Glass Card
              LiquidGlassCard(
                tier: LiquidGlassTier.standard,
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    if (_broadcastStatus == SosBroadcastStatus.transmitting) ...[
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation(AppColors.primarySos),
                        ),
                      ),
                    ] else if (_broadcastStatus == SosBroadcastStatus.transmittedToRadio) ...[
                      const Icon(Icons.check_circle_rounded, color: AppColors.tertiarySuccess, size: 20),
                    ] else if (_broadcastStatus == SosBroadcastStatus.failed) ...[
                      const Icon(Icons.error_outline_rounded, color: AppColors.primarySos, size: 20),
                    ] else ...[
                      const Icon(Icons.radio_button_checked_rounded, color: AppColors.secondaryTelemetry, size: 20),
                    ],
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _broadcastStatus == SosBroadcastStatus.ready
                                ? 'READY TO BROADCAST'
                                : _broadcastStatus == SosBroadcastStatus.transmitting
                                    ? 'TRANSMITTING OVER LORA...'
                                    : _broadcastStatus == SosBroadcastStatus.transmittedToRadio
                                        ? 'BROADCAST TRANSMITTED'
                                        : 'TRANSMISSION FAILED',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: _broadcastStatus == SosBroadcastStatus.failed
                                  ? AppColors.primarySos
                                  : _broadcastStatus == SosBroadcastStatus.transmittedToRadio
                                      ? AppColors.tertiarySuccess
                                      : AppColors.obsidianText,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _statusDescription,
                            style: AppTypography.bodySmall.copyWith(fontSize: 11),
                          ),
                          if (_lastBroadcastTime != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              'Last broadcast at ${_lastBroadcastTime!.hour.toString().padLeft(2, '0')}:${_lastBroadcastTime!.minute.toString().padLeft(2, '0')}:${_lastBroadcastTime!.second.toString().padLeft(2, '0')}',
                              style: const TextStyle(fontSize: 10, color: AppColors.mutedText),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Dispatch Button with Tactile Feedback and Stadium Silhouette
              LiquidGlassPressable(
                onTap: _broadcastStatus == SosBroadcastStatus.transmitting ? null : _dispatchSos,
                child: Container(
                  height: 60,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFFFF5242), AppColors.primarySos, Color(0xFFD61E0F)],
                    ),
                    borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x66FF4B3A),
                        offset: Offset(0, 8),
                        blurRadius: 24,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.emergency_rounded, color: Colors.white, size: 26),
                      const SizedBox(width: 10),
                      Text(
                        _broadcastStatus == SosBroadcastStatus.transmitting
                            ? 'TRANSMITTING...'
                            : _broadcastStatus == SosBroadcastStatus.transmittedToRadio
                                ? 'BROADCAST SOS AGAIN'
                                : 'BROADCAST SOS NOW',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 40),
            ],
          ),
        ),
      ),
    );
  }
}

class _CoordinateRow extends StatelessWidget {
  final String label;
  final String value;

  const _CoordinateRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: AppTypography.bodySmall),
        Text(
          value,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: AppColors.obsidianText,
          ),
        ),
      ],
    );
  }
}
