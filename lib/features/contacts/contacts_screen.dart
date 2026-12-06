import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/models/lora_message.dart';
import '../../core/network/node_client.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/theme/liquid_glass_theme.dart';
import '../../core/widgets/glass_segmented_control.dart';
import '../../core/widgets/liquid_glass_card.dart';
import '../../core/widgets/liquid_glass_pressable.dart';

enum ContactFilter { meshPeers, emergencySar }

class ContactsScreen extends StatefulWidget {
  const ContactsScreen({super.key});

  @override
  State<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends State<ContactsScreen> {
  ContactFilter _filter = ContactFilter.meshPeers;
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final client = context.watch<NodeClient>();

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
                      Text('Mesh Peers & Contacts', style: AppTypography.headlineSmall),
                      const SizedBox(height: 2),
                      Text(
                        'Radio Nodes & Search & Rescue Link',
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
                      Container(
                        width: 7,
                        height: 7,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppColors.tertiarySuccess,
                        ),
                      ),
                      const SizedBox(width: 5),
                      const Text(
                        '2 Nodes Active',
                        style: TextStyle(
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
            const SizedBox(height: 16),

            // Inset Pill Glass Segmented Control
            GlassSegmentedControl<ContactFilter>(
              values: const [ContactFilter.meshPeers, ContactFilter.emergencySar],
              selectedValue: _filter,
              onValueChanged: (val) => setState(() => _filter = val),
              labels: const {
                ContactFilter.meshPeers: 'Radio Mesh Peers',
                ContactFilter.emergencySar: 'Emergency SAR Contacts',
              },
              icons: const {
                ContactFilter.meshPeers: Icons.cell_tower_rounded,
                ContactFilter.emergencySar: Icons.health_and_safety_rounded,
              },
            ),
            const SizedBox(height: 18),

            // Translucent Glass Search Bar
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
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.glassBackgroundSubtle,
                      borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
                      border: Border.all(color: AppColors.glassBorder, width: 1.0),
                    ),
                    child: TextField(
                      controller: _searchController,
                      style: const TextStyle(fontSize: 14, color: AppColors.obsidianText),
                      decoration: const InputDecoration(
                        icon: Icon(Icons.search_rounded, color: AppColors.mutedText, size: 20),
                        hintText: 'Filter mesh nodes and contacts...',
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        isDense: true,
                        fillColor: Colors.transparent,
                        contentPadding: EdgeInsets.symmetric(vertical: 10),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),

            if (_filter == ContactFilter.meshPeers) ...[
              // Active LoRa Nodes Section
              Text('REACHABLE LORA NODES', style: AppTypography.labelMedium),
              const SizedBox(height: 12),

              _NodePeerTile(
                name: 'Node ${client.remoteNodePrefix} (Remote Trekker)',
                ssid: client.remoteNodePrefix == 'A' ? 'LoRa_CHAT_A' : 'LoRa_CHAT_B',
                frequency: '433.0 MHz',
                rssi: client.status.lastRssi ?? -84,
                snr: client.status.lastSnr ?? 7.2,
                isOnline: true,
                onPing: () {
                  client.sendMessage('PING: Node ${client.remoteNodePrefix}', type: MessageType.chat);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Dispatched radio ping to Node ${client.remoteNodePrefix}...'),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),

              _NodePeerTile(
                name: 'Node ${client.localNodePrefix} (Your Local Node)',
                ssid: client.localNodePrefix == 'A' ? 'LoRa_CHAT_A' : 'LoRa_CHAT_B',
                frequency: '433.0 MHz',
                rssi: null,
                snr: null,
                isOnline: client.status.isConnected,
                isSelf: true,
                onPing: null,
              ),
            ] else ...[
              // Emergency SAR Contacts Section
              Text('EXTERNAL EMERGENCY CONTACTS', style: AppTypography.labelMedium),
              const SizedBox(height: 4),
              Text(
                'Forwarded when base station detects internet connectivity.',
                style: AppTypography.bodySmall,
              ),
              const SizedBox(height: 12),

              LiquidGlassCard(
                tier: LiquidGlassTier.elevated,
                padding: const EdgeInsets.all(18),
                child: Column(
                  children: const [
                    _EmergencyContactItem(
                      name: 'Park Ranger Station (HQ)',
                      phone: '+1 (555) 019-2834',
                      role: 'SAR Dispatch',
                      icon: Icons.shield_rounded,
                    ),
                    Divider(color: AppColors.borderHairline, height: 26),
                    _EmergencyContactItem(
                      name: 'Trek Leader (Alex Chen)',
                      phone: '+1 (555) 014-9981',
                      role: 'Base Coordinator',
                      icon: Icons.navigation_rounded,
                    ),
                    Divider(color: AppColors.borderHairline, height: 26),
                    _EmergencyContactItem(
                      name: 'Wilderness Medical Response',
                      phone: '+1 (555) 017-4412',
                      role: 'Trauma Unit',
                      icon: Icons.medical_services_rounded,
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 100), // Clean clearance for floating bottom nav
          ],
        ),
      ),
    );
  }
}

class _NodePeerTile extends StatelessWidget {
  final String name;
  final String ssid;
  final String frequency;
  final int? rssi;
  final double? snr;
  final bool isOnline;
  final bool isSelf;
  final VoidCallback? onPing;

  const _NodePeerTile({
    required this.name,
    required this.ssid,
    required this.frequency,
    this.rssi,
    this.snr,
    required this.isOnline,
    this.isSelf = false,
    this.onPing,
  });

  @override
  Widget build(BuildContext context) {
    return LiquidGlassCard(
      tier: LiquidGlassTier.standard,
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: isSelf
                ? AppColors.obsidianText
                : AppColors.secondaryTelemetry.withValues(alpha: 0.12),
            child: Icon(
              isSelf ? Icons.radio_button_checked : Icons.cell_tower_rounded,
              color: isSelf ? Colors.white : AppColors.secondaryTelemetry,
              size: 22,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                ),
                const SizedBox(height: 2),
                Text(
                  '$ssid • $frequency',
                  style: AppTypography.bodySmall,
                ),
                if (rssi != null) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Container(
                        width: 6,
                        height: 6,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppColors.tertiarySuccess,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'RSSI: $rssi dBm | SNR: ${snr?.toStringAsFixed(1) ?? "--"} dB',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.tertiarySuccess,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (onPing != null) ...[
            LiquidGlassPressable(
              onTap: onPing,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.obsidianText,
                  borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x28000000),
                      offset: Offset(0, 3),
                      blurRadius: 8,
                    ),
                  ],
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.bolt_rounded, color: Colors.white, size: 14),
                    SizedBox(width: 4),
                    Text(
                      'Ping',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _EmergencyContactItem extends StatelessWidget {
  final String name;
  final String phone;
  final String role;
  final IconData icon;

  const _EmergencyContactItem({
    required this.name,
    required this.phone,
    required this.role,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        CircleAvatar(
          radius: 18,
          backgroundColor: AppColors.cardSurfaceMuted,
          child: Icon(icon, size: 18, color: AppColors.obsidianText),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
              const SizedBox(height: 2),
              Text(phone, style: AppTypography.bodySmall),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            color: AppColors.cardSurfaceMuted,
            borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
          ),
          child: Text(
            role,
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }
}
