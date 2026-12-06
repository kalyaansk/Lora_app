import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/models/fall_settings_model.dart';
import '../../core/network/node_client.dart';
import '../../core/services/fall_alarm_service.dart';
import '../../core/services/fall_detection_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/theme/liquid_glass_theme.dart';
import '../../core/widgets/glass_segmented_control.dart';
import '../../core/widgets/liquid_glass_card.dart';
import '../../core/widgets/liquid_glass_pressable.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late TextEditingController _urlController;

  @override
  void initState() {
    super.initState();
    final client = context.read<NodeClient>();
    _urlController = TextEditingController(text: client.baseUrl);
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final client = context.watch<NodeClient>();
    final status = client.status;
    final fallService = context.watch<FallDetectionService>();
    final alarmService = context.read<FallAlarmService>();
    final fallSettings = fallService.settings;
    final isNodeA = client.localNodePrefix.toUpperCase() == 'A';

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: ListView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          children: [
            // Header Bar
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Node & App Settings', style: AppTypography.headlineSmall),
                      const SizedBox(height: 2),
                      Text(
                        'Radio Parameters & Hardware Telemetry',
                        style: AppTypography.bodySmall,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppColors.glassBackground,
                    borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
                    border: Border.all(color: AppColors.glassBorderSpecular, width: 1.0),
                    boxShadow: LiquidGlassTheme.elevationSubtle,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        status.isConnected ? Icons.check_circle_rounded : Icons.sync_problem_rounded,
                        size: 14,
                        color: status.isConnected ? AppColors.tertiarySuccess : AppColors.warning,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        status.nodeName,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.obsidianText,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Node Identity Selection using Inset Pill Glass Segmented Control
            Text('PHONE NODE IDENTITY', style: AppTypography.labelMedium),
            const SizedBox(height: 6),
            Text(
              'Select whether this device connects to Node A or Node B.',
              style: AppTypography.bodySmall,
            ),
            const SizedBox(height: 12),

            GlassSegmentedControl<String>(
              values: const ['A', 'B'],
              selectedValue: client.targetNodePrefix,
              onValueChanged: (val) {
                client.setTargetNodePrefix(val);
                _urlController.text = client.baseUrl;
              },
              labels: const {
                'A': 'Node A (LoRa_CHAT_A)',
                'B': 'Node B (LoRa_CHAT_B)',
              },
              icons: const {
                'A': Icons.router_rounded,
                'B': Icons.router_rounded,
              },
              height: 48,
            ),
            const SizedBox(height: 24),

            // ESP8266 Gateway IP Glass Panel
            Text('ESP8266 GATEWAY IP', style: AppTypography.labelMedium),
            const SizedBox(height: 10),
            Container(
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
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
                    decoration: BoxDecoration(
                      color: AppColors.glassBackgroundSubtle,
                      borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
                      border: Border.all(color: AppColors.glassBorder, width: 1.0),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.wifi_rounded, size: 20, color: AppColors.secondaryText),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _urlController,
                            style: const TextStyle(fontSize: 14, color: AppColors.obsidianText),
                            decoration: const InputDecoration(
                              hintText: 'http://192.168.4.1',
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              isDense: true,
                              fillColor: Colors.transparent,
                              contentPadding: EdgeInsets.symmetric(vertical: 8),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        LiquidGlassPressable(
                          onTap: () {
                            client.setBaseUrl(_urlController.text);
                            client.pollNode();
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Updated gateway URL: ${client.baseUrl}'),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            decoration: BoxDecoration(
                              color: AppColors.obsidianText,
                              borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
                            ),
                            child: const Text(
                              'Save',
                              style: TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),

            // Automatic Fall Detection & Alarm Settings Section
            Text('AUTOMATIC FALL DETECTION & ALARM', style: AppTypography.labelMedium),
            const SizedBox(height: 6),
            Text(
              'Configures countdown duration, alarm audio tone, and tactile feedback.',
              style: AppTypography.bodySmall,
            ),
            const SizedBox(height: 12),

            LiquidGlassCard(
              tier: LiquidGlassTier.elevated,
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Sensor presence note
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: isNodeA
                          ? AppColors.tertiarySuccess.withValues(alpha: 0.12)
                          : AppColors.secondaryTelemetry.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isNodeA
                            ? AppColors.tertiarySuccess.withValues(alpha: 0.25)
                            : AppColors.secondaryTelemetry.withValues(alpha: 0.25),
                        width: 0.8,
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          isNodeA ? Icons.sensors_rounded : Icons.info_outline_rounded,
                          size: 16,
                          color: isNodeA ? AppColors.tertiarySuccess : AppColors.secondaryTelemetry,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            isNodeA
                                ? 'MPU sensor active on Node A (0x68). Events: ${status.fallCount}'
                                : 'Sensor on Node A only. Node B receives & displays incoming Fall SOS.',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: isNodeA ? AppColors.tertiarySuccess : AppColors.secondaryTelemetry,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Fall Detection Master Switch
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Fall Detection Active', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.obsidianText)),
                          Text('Monitor hardware sensor for impacts (≥ 2.5g)', style: TextStyle(fontSize: 11, color: AppColors.secondaryText)),
                        ],
                      ),
                      Switch.adaptive(
                        value: fallSettings.isEnabled,
                        activeThumbColor: AppColors.primarySos,
                        onChanged: (val) {
                          fallService.updateSettings(fallSettings.copyWith(isEnabled: val));
                        },
                      ),
                    ],
                  ),
                  const Divider(color: AppColors.borderHairline, height: 24),

                  // Countdown Duration
                  const Text('Cancellation Countdown Duration', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.obsidianText)),
                  const SizedBox(height: 4),
                  const Text('Time to press "I\'m OK" before SOS transmits over LoRa', style: TextStyle(fontSize: 11, color: AppColors.secondaryText)),
                  const SizedBox(height: 10),
                  GlassSegmentedControl<int>(
                    values: const [15, 30, 60],
                    selectedValue: fallSettings.countdownSeconds,
                    onValueChanged: (val) {
                      fallService.updateSettings(fallSettings.copyWith(countdownSeconds: val));
                    },
                    labels: const {
                      15: '15s',
                      30: '30s (Default)',
                      60: '60s',
                    },
                    height: 42,
                  ),
                  const Divider(color: AppColors.borderHairline, height: 24),

                  // Alarm Sound Style
                  const Text('Alarm Sound Tone', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.obsidianText)),
                  const SizedBox(height: 4),
                  const Text('Urgent audible alert played during countdown', style: TextStyle(fontSize: 11, color: AppColors.secondaryText)),
                  const SizedBox(height: 10),
                  GlassSegmentedControl<AlarmSoundType>(
                    values: const [AlarmSoundType.siren, AlarmSoundType.pulse, AlarmSoundType.staccato],
                    selectedValue: fallSettings.soundType,
                    onValueChanged: (val) {
                      fallService.updateSettings(fallSettings.copyWith(soundType: val));
                    },
                    labels: const {
                      AlarmSoundType.siren: 'Siren',
                      AlarmSoundType.pulse: 'Pulse',
                      AlarmSoundType.staccato: 'Beep',
                    },
                    height: 42,
                  ),
                  const Divider(color: AppColors.borderHairline, height: 24),

                  // Tactile Vibration Switch
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Tactile Vibration', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppColors.obsidianText)),
                          Text('Vibrate phone urgently during countdown', style: TextStyle(fontSize: 11, color: AppColors.secondaryText)),
                        ],
                      ),
                      Switch.adaptive(
                        value: fallSettings.vibrationEnabled,
                        activeThumbColor: AppColors.primarySos,
                        onChanged: (val) {
                          fallService.updateSettings(fallSettings.copyWith(vibrationEnabled: val));
                        },
                      ),
                    ],
                  ),
                  const Divider(color: AppColors.borderHairline, height: 24),

                  // Action Buttons: Preview Sound & Simulate Fall
                  Row(
                    children: [
                      Expanded(
                        child: LiquidGlassPressable(
                          onTap: () {
                            alarmService.previewAlarm(
                              soundType: fallSettings.soundType,
                              vibration: fallSettings.vibrationEnabled,
                            );
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Playing 2-second alarm preview...'),
                                duration: Duration(seconds: 2),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              color: AppColors.glassBackgroundSubtle,
                              borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
                              border: Border.all(color: AppColors.glassBorder),
                            ),
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.volume_up_rounded, size: 14, color: AppColors.obsidianText),
                                SizedBox(width: 4),
                                Text(
                                  'Preview Alarm',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.obsidianText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: LiquidGlassPressable(
                          onTap: () {
                            fallService.triggerFallCountdownForTesting();
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              color: AppColors.primarySos.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
                              border: Border.all(color: AppColors.primarySos.withValues(alpha: 0.4)),
                            ),
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.play_circle_outline_rounded, size: 14, color: AppColors.primarySos),
                                SizedBox(width: 4),
                                Text(
                                  'Test Countdown',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primarySos,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // ESP8266 Hardware Diagnostics Glass Card
            Text('HARDWARE DIAGNOSTICS', style: AppTypography.labelMedium),
            const SizedBox(height: 10),
            LiquidGlassCard(
              tier: LiquidGlassTier.elevated,
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  const _DiagnosticRow(
                    label: 'Microcontroller',
                    value: 'ESP8266 (ESP-12E / NodeMCU)',
                  ),
                  const Divider(color: AppColors.borderHairline, height: 22),
                  _DiagnosticRow(
                    label: 'Fall Sensor Hardware',
                    value: isNodeA ? 'MPU-6050 / MPU-6500 (D4/D3)' : 'None (Base Station)',
                    valueColor: isNodeA ? AppColors.tertiarySuccess : AppColors.secondaryText,
                  ),
                  const Divider(color: AppColors.borderHairline, height: 22),
                  _DiagnosticRow(
                    label: 'Fall Events Registered',
                    value: isNodeA ? '${status.fallCount} events' : 'N/A',
                  ),
                  const Divider(color: AppColors.borderHairline, height: 22),
                  const _DiagnosticRow(
                    label: 'LoRa Transceiver',
                    value: 'Semtech SX1278 (RA-02)',
                  ),
                  const Divider(color: AppColors.borderHairline, height: 22),
                  _DiagnosticRow(
                    label: 'RF Center Frequency',
                    value: '${status.frequencyMhz.toStringAsFixed(1)} MHz',
                  ),
                  const Divider(color: AppColors.borderHairline, height: 22),
                  const _DiagnosticRow(
                    label: 'SPI Bus Pins',
                    value: 'SCK:D5, MISO:D6, MOSI:D7, NSS:D1',
                  ),
                  const Divider(color: AppColors.borderHairline, height: 22),
                  _DiagnosticRow(
                    label: 'Free Heap Memory',
                    value: status.freeHeap > 0 ? '${status.freeHeap} bytes' : 'Connected',
                  ),
                  const Divider(color: AppColors.borderHairline, height: 22),
                  _DiagnosticRow(
                    label: 'Connection Status',
                    value: status.isConnected
                        ? 'Connected to SoftAP'
                        : (status.isReconnecting ? 'Reconnecting...' : 'Unreachable'),
                    valueColor: status.isConnected
                        ? AppColors.tertiarySuccess
                        : (status.isReconnecting ? AppColors.warning : AppColors.primarySos),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 100), // Clean clearance for floating bottom nav
          ],
        ),
      ),
    );
  }
}

class _DiagnosticRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;

  const _DiagnosticRow({
    required this.label,
    required this.value,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: AppTypography.bodySmall),
        Text(
          value,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: valueColor ?? AppColors.obsidianText,
          ),
        ),
      ],
    );
  }
}
