import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/models/lora_message.dart';
import '../../core/network/node_client.dart';
import '../../core/services/location_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/theme/liquid_glass_theme.dart';
import '../../core/utils/location_parser.dart';
import '../../core/widgets/liquid_glass_card.dart';
import '../../core/widgets/node_status_badge.dart';
import '../../core/widgets/sos_concentric_button.dart';

class HomeScreen extends StatefulWidget {
  final VoidCallback onNavigateToChat;
  final VoidCallback? onTriggerSos;

  const HomeScreen({
    super.key,
    required this.onNavigateToChat,
    this.onTriggerSos,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  String _selectedSosType = 'Medical Emergency';
  String _customSosText = '';
  bool _isDispatching = false;
  DateTime? _lastDispatchedTime;
  String? _lastDispatchedText;

  static const List<_SosPreset> _presets = [
    _SosPreset(
      title: 'Medical Emergency',
      subtitle: 'Acute medical distress or evacuation needed',
      icon: Icons.medical_services_rounded,
    ),
    _SosPreset(
      title: 'Severe Injury / Fall',
      subtitle: 'Fracture, severe trauma, or unable to hike',
      icon: Icons.personal_injury_rounded,
    ),
    _SosPreset(
      title: 'Lost / Disoriented',
      subtitle: 'Off-trail, zero visibility, search needed',
      icon: Icons.explore_off_rounded,
    ),
    _SosPreset(
      title: 'Extreme Weather / Storm',
      subtitle: 'Flash flood, blizzard, hypothermia risk',
      icon: Icons.thunderstorm_rounded,
    ),
    _SosPreset(
      title: 'Wildlife Threat',
      subtitle: 'Predator or immediate animal hazard',
      icon: Icons.pets_rounded,
    ),
    _SosPreset(
      title: 'Equipment Failure',
      subtitle: 'Broken survival gear or shelter collapse',
      icon: Icons.build_circle_rounded,
    ),
  ];

  IconData _getActiveIcon() {
    if (_selectedSosType == 'Custom') {
      return Icons.edit_note_rounded;
    }
    final match = _presets.firstWhere(
      (p) => p.title == _selectedSosType,
      orElse: () => _presets.first,
    );
    return match.icon;
  }

  Future<void> _dispatchSosDirectly() async {
    if (_isDispatching) return;

    final client = context.read<NodeClient>();
    final locService = context.read<LocationService>();
    final targetNode = client.remoteNodePrefix;

    setState(() => _isDispatching = true);
    HapticFeedback.heavyImpact();

    // 1. Obtain a fresh GPS location fix (same reliable provider as in-app GPS sharing)
    GpsPosition? pos = locService.currentPosition;
    if (!locService.hasValidFix || pos == null || pos.isStale) {
      pos = await locService.refreshCurrentPosition();
    }

    // 2. Validate coordinates to ensure fresh fix and prevent transmitting stale/demo coordinates
    final bool hasValidCoordinates = pos != null &&
        locService.hasValidFix &&
        !pos.isStale &&
        LocationParser.isValidCoordinate(pos.latitude, pos.longitude) &&
        !(pos.latitude == 0.0 && pos.longitude == 0.0);

    if (!hasValidCoordinates) {
      if (mounted) {
        setState(() => _isDispatching = false);
        final errorMsg = locService.errorMessage ??
            'GPS satellite fix unavailable. Check phone location settings and sky visibility.';
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.location_off_rounded, color: Colors.white, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '🚨 SOS ABORTED: NO GPS LOCK',
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                      ),
                      Text(
                        errorMsg,
                        style: const TextStyle(fontSize: 12),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            backgroundColor: AppColors.primarySos,
            duration: const Duration(seconds: 5),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }

    final String distressContent = _selectedSosType == 'Custom' && _customSosText.trim().isNotEmpty
        ? _customSosText.trim()
        : _selectedSosType;

    // 3. Format coordinates preserving signs (N/S, E/W) and order (latitude first, longitude second)
    final latDir = pos.latitude >= 0 ? 'N' : 'S';
    final lngDir = pos.longitude >= 0 ? 'E' : 'W';
    final latStr = '${pos.latitude.abs().toStringAsFixed(5)}$latDir';
    final lngStr = '${pos.longitude.abs().toStringAsFixed(5)}$lngDir';
    final altStr = '(Alt: ${pos.altitude.toStringAsFixed(0)}m)';
    final coordStr = '$latStr, $lngStr $altStr';

    final String sosPayload =
        'SOS BROADCAST: [$distressContent] @ $coordStr. Immediate assistance requested!';

    final success = await client.sendMessage(sosPayload, type: MessageType.sos);

    if (mounted) {
      setState(() {
        _isDispatching = false;
        _lastDispatchedTime = DateTime.now();
        _lastDispatchedText = distressContent;
      });

      // Invoke optional callback if provided
      widget.onTriggerSos?.call();

      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.emergency_rounded, color: Colors.white, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      success
                          ? '🚨 SOS DISPATCHED TO NODE $targetNode'
                          : '🚨 SOS QUEUED FOR NODE $targetNode',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                    ),
                    Text(
                      distressContent,
                      style: const TextStyle(fontSize: 12),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          backgroundColor: AppColors.primarySos,
          duration: const Duration(seconds: 5),
          behavior: SnackBarBehavior.floating,
          action: SnackBarAction(
            label: 'VIEW IN CHAT',
            textColor: Colors.white,
            onPressed: widget.onNavigateToChat,
          ),
        ),
      );
    }
  }

  void _showSosTypeSelector() {
    final textController = TextEditingController(text: _customSosText);
    String tempSelected = _selectedSosType;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (modalContext, setModalState) {
            final bottomInset = MediaQuery.of(modalContext).viewInsets.bottom;

            return Container(
              padding: EdgeInsets.only(bottom: bottomInset),
              decoration: const BoxDecoration(
                color: AppColors.canvas,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                boxShadow: [
                  BoxShadow(
                    color: Color(0x33000000),
                    blurRadius: 30,
                    offset: Offset(0, -6),
                  ),
                ],
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Draggable pill handle
                        Center(
                          child: Container(
                            width: 38,
                            height: 4,
                            decoration: BoxDecoration(
                              color: AppColors.mutedText.withValues(alpha: 0.35),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Title & Subtitle
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(7),
                              decoration: BoxDecoration(
                                color: AppColors.primarySos.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.emergency_rounded,
                                color: AppColors.primarySos,
                                size: 20,
                              ),
                            ),
                            const SizedBox(width: 10),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Configure SOS Emergency',
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.obsidianText,
                                    ),
                                  ),
                                  Text(
                                    'Selected type will be dispatched upon 3s hold',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: AppColors.secondaryText,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),

                        // Preset Types
                        const Text(
                          'PRESET EMERGENCY TYPES',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                            color: AppColors.secondaryText,
                          ),
                        ),
                        const SizedBox(height: 8),

                        ..._presets.map((preset) {
                          final isChosen = tempSelected == preset.title;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Material(
                              color: isChosen ? AppColors.primarySos.withValues(alpha: 0.08) : AppColors.cardSurface,
                              borderRadius: BorderRadius.circular(16),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(16),
                                onTap: () {
                                  setModalState(() => tempSelected = preset.title);
                                  setState(() {
                                    _selectedSosType = preset.title;
                                  });
                                  Navigator.pop(ctx);
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: isChosen ? AppColors.primarySos : AppColors.borderHairline,
                                      width: isChosen ? 1.5 : 1.0,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        preset.icon,
                                        size: 22,
                                        color: isChosen ? AppColors.primarySos : AppColors.secondaryText,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              preset.title,
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w700,
                                                color: isChosen ? AppColors.primarySos : AppColors.obsidianText,
                                              ),
                                            ),
                                            const SizedBox(height: 1),
                                            Text(
                                              preset.subtitle,
                                              style: const TextStyle(
                                                fontSize: 11.5,
                                                color: AppColors.secondaryText,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (isChosen)
                                        const Icon(
                                          Icons.check_circle_rounded,
                                          color: AppColors.primarySos,
                                          size: 18,
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),

                        const SizedBox(height: 14),

                        // Custom SOS Section
                        const Text(
                          'CUSTOM DISTRESS MESSAGE',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                            color: AppColors.secondaryText,
                          ),
                        ),
                        const SizedBox(height: 8),

                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: tempSelected == 'Custom'
                                ? AppColors.primarySos.withValues(alpha: 0.06)
                                : AppColors.cardSurface,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: tempSelected == 'Custom'
                                  ? AppColors.primarySos
                                  : AppColors.borderHairline,
                              width: tempSelected == 'Custom' ? 1.5 : 1.0,
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              TextField(
                                controller: textController,
                                maxLines: 2,
                                style: const TextStyle(fontSize: 13.5, color: AppColors.obsidianText),
                                decoration: const InputDecoration(
                                  hintText: 'e.g. Broken ankle near checkpoint 4, 1 liter water left...',
                                  hintStyle: TextStyle(fontSize: 13, color: AppColors.mutedText),
                                  border: InputBorder.none,
                                  isDense: true,
                                  contentPadding: EdgeInsets.zero,
                                  fillColor: Colors.transparent,
                                ),
                                onChanged: (val) {
                                  setModalState(() => tempSelected = 'Custom');
                                },
                              ),
                              const SizedBox(height: 10),
                              Align(
                                alignment: Alignment.centerRight,
                                child: ElevatedButton.icon(
                                  onPressed: () {
                                    final text = textController.text.trim();
                                    if (text.isEmpty) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(
                                          content: Text('Please enter custom emergency details'),
                                          behavior: SnackBarBehavior.floating,
                                        ),
                                      );
                                      return;
                                    }
                                    setState(() {
                                      _selectedSosType = 'Custom';
                                      _customSosText = text;
                                    });
                                    Navigator.pop(ctx);
                                  },
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.obsidianText,
                                    foregroundColor: Colors.white,
                                    minimumSize: const Size(0, 36),
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
                                    ),
                                  ),
                                  icon: const Icon(Icons.check_rounded, size: 16),
                                  label: const Text(
                                    'Set Custom SOS',
                                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final client = context.watch<NodeClient>();
    final status = client.status;
    final targetNode = client.remoteNodePrefix;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: ListView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          children: [
            // Top Bar: Header & Liquid Glass Node Badge
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Trekker SafeZ',
                        style: AppTypography.displayLarge.copyWith(fontSize: 26),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Off-Grid LoRa Mesh Link',
                        style: AppTypography.bodySmall,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                    NodeStatusBadge(
                      status: status,
                      onTap: () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Local: Node ${client.localNodePrefix} | Peer: Node ${client.remoteNodePrefix} | ${status.ssid} @ ${client.baseUrl}',
                            ),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                      },
                    ),
              ],
            ),
            const SizedBox(height: 26),

            // Central Concentric SOS Trigger with ambient breathing halo
            Center(
              child: Column(
                children: [
                  SosConcentricButton(
                    onTrigger: _dispatchSosDirectly,
                    size: 130,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    _isDispatching
                        ? 'DISPATCHING SOS TO NODE $targetNode...'
                        : 'HOLD 3 SEC TO DISPATCH SOS',
                    style: AppTypography.labelMedium.copyWith(
                      letterSpacing: 1.2,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primarySos,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // Emergency SOS Type Selector Option
            LiquidGlassCard(
              tier: LiquidGlassTier.subtle,
              onTap: _showSosTypeSelector,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.primarySos.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      _getActiveIcon(),
                      size: 20,
                      color: AppColors.primarySos,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Text(
                              'ARMED SOS TYPE',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.8,
                                color: AppColors.primarySos,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                              decoration: BoxDecoration(
                                color: AppColors.primarySos.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                _selectedSosType == 'Custom' ? 'CUSTOM' : 'PRESET',
                                style: const TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primarySos,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _selectedSosType == 'Custom'
                              ? (_customSosText.isNotEmpty ? _customSosText : 'Custom emergency message')
                              : _selectedSosType,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.obsidianText,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppColors.cardSurfaceMuted,
                      borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
                      border: Border.all(color: AppColors.borderHairline, width: 0.8),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Change',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.obsidianText,
                          ),
                        ),
                        SizedBox(width: 4),
                        Icon(Icons.tune_rounded, size: 13, color: AppColors.obsidianText),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Dispatched SOS Confirmation Pill
            if (_lastDispatchedTime != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: AppColors.primarySos.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.primarySos.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.check_circle_rounded, color: AppColors.primarySos, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'SOS SENT TO NODE $targetNode AT ${DateFormat.Hm().format(_lastDispatchedTime!)}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primarySos,
                              letterSpacing: 0.5,
                            ),
                          ),
                          Text(
                            '$_lastDispatchedText • Over 433 MHz LoRa',
                            style: const TextStyle(fontSize: 11, color: AppColors.secondaryText),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: widget.onNavigateToChat,
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text(
                        'View ›',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primarySos,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 20),

            // Radio Link Telemetry Glass Card
            LiquidGlassCard(
              tier: LiquidGlassTier.elevated,
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppColors.secondaryTelemetry,
                              boxShadow: [
                                BoxShadow(
                                  color: Color(0x662563EB),
                                  blurRadius: 6,
                                  spreadRadius: 1,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'HARDWARE RF LINK',
                            style: AppTypography.labelMedium.copyWith(
                              letterSpacing: 1.0,
                              color: AppColors.secondaryText,
                            ),
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppColors.cardSurfaceMuted,
                          borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
                          border: Border.all(
                            color: AppColors.borderHairline,
                            width: 0.8,
                          ),
                        ),
                        child: Text(
                          '${status.frequencyMhz.toStringAsFixed(1)} MHz',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.obsidianText,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const _MetricItem(
                        label: 'Node Hardware',
                        value: 'ESP8266 + RA-02',
                        icon: Icons.developer_board_rounded,
                      ),
                      _MetricItem(
                        label: 'Link RSSI',
                        value: status.lastRssi != null
                            ? '${status.lastRssi} dBm'
                            : 'Scanning...',
                        icon: Icons.signal_cellular_alt_rounded,
                      ),
                      _MetricItem(
                        label: 'Memory Free',
                        value: status.freeHeap > 0
                            ? '${(status.freeHeap / 1024).toStringAsFixed(1)} KB'
                            : 'Normal',
                        icon: Icons.memory_rounded,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Recent LoRa Chat Card with Tactile Press Feedback
            LiquidGlassCard(
              tier: LiquidGlassTier.standard,
              onTap: widget.onNavigateToChat,
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('RECENT MESH CHAT', style: AppTypography.labelMedium),
                      const Row(
                        children: [
                          Text(
                            'Open Chat',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.secondaryTelemetry,
                            ),
                          ),
                          SizedBox(width: 4),
                          Icon(
                            Icons.arrow_forward_ios_rounded,
                            size: 11,
                            color: AppColors.secondaryTelemetry,
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (client.messages.isNotEmpty) ...[
                    Builder(
                      builder: (context) {
                        final last = client.messages.last;
                        return Row(
                          children: [
                            CircleAvatar(
                              radius: 17,
                              backgroundColor: last.isFromMe
                                  ? AppColors.obsidianText
                                  : AppColors.secondaryTelemetry,
                              child: Text(
                                last.sender,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    last.isFromMe ? 'Me (${last.sender})' : 'Trekker ${last.sender}',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                      color: AppColors.obsidianText,
                                    ),
                                  ),
                                  Text(
                                    last.text,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ] else ...[
                    Text(
                      'No radio messages received yet. Tap to start.',
                      style: AppTypography.bodySmall,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 100), // Clean breathing room for floating bottom nav
          ],
        ),
      ),
    );
  }
}

class _SosPreset {
  final String title;
  final String subtitle;
  final IconData icon;

  const _SosPreset({
    required this.title,
    required this.subtitle,
    required this.icon,
  });
}

class _MetricItem extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;

  const _MetricItem({
    required this.label,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 14, color: AppColors.secondaryText),
            const SizedBox(width: 4),
            Text(label, style: const TextStyle(fontSize: 11, color: AppColors.secondaryText)),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: AppColors.obsidianText,
          ),
        ),
      ],
    );
  }
}
