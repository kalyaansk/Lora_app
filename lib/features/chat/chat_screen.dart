import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/models/lora_message.dart';
import '../../core/network/node_client.dart';
import '../../core/services/location_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/theme/liquid_glass_theme.dart';
import '../../core/utils/location_parser.dart';
import '../../core/widgets/glass_segmented_control.dart';
import '../../core/widgets/liquid_glass_pressable.dart';
import '../../core/widgets/node_status_badge.dart';

enum ChatFilter { all, telemetry }

class ChatScreen extends StatefulWidget {
  final VoidCallback? onNavigateToMap;

  const ChatScreen({
    super.key,
    this.onNavigateToMap,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  bool _isSending = false;
  int _lastMessageCount = 0;
  int _lastLatestMessageId = 0;
  bool _isUserScrolledUp = false;
  bool _hasNewUnreadWhileScrolledUp = false;
  ChatFilter _currentFilter = ChatFilter.all;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scrollToBottom(animated: false);
    });
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final max = _scrollController.position.maxScrollExtent;
    final current = _scrollController.offset;
    final isScrolledUp = (max - current) > 80;

    if (isScrolledUp != _isUserScrolledUp) {
      setState(() {
        _isUserScrolledUp = isScrolledUp;
        if (!isScrolledUp) {
          _hasNewUnreadWhileScrolledUp = false;
        }
      });
    }
  }

  void _scrollToBottom({bool animated = true}) {
    if (!_scrollController.hasClients) return;
    final target = _scrollController.position.maxScrollExtent;
    if (animated) {
      _scrollController.animateTo(
        target,
        duration: LiquidGlassTheme.durationMedium,
        curve: LiquidGlassTheme.curveFluid,
      );
    } else {
      _scrollController.jumpTo(target);
    }
  }

  Future<void> _handleSend() async {
    final text = _textController.text.trim();
    if (text.isEmpty || _isSending) return;

    _textController.clear();
    setState(() => _isSending = true);

    final client = context.read<NodeClient>();
    final success = await client.sendMessage(text);

    if (mounted) {
      setState(() {
        _isSending = false;
        _hasNewUnreadWhileScrolledUp = false;
      });
      _scrollToBottom(animated: true);

      if (!success) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to transmit over LoRa node. Check Wi-Fi connection.'),
            backgroundColor: AppColors.primarySos,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _shareLocation() async {
    final client = context.read<NodeClient>();
    final locService = context.read<LocationService>();

    if (!locService.hasValidFix) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Acquiring real GPS satellite fix... Please wait a moment.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      final refreshed = await locService.refreshCurrentPosition();
      if (refreshed == null || !locService.hasValidFix) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(locService.errorMessage ?? 'GPS satellite fix unavailable. Check phone location settings.'),
              backgroundColor: AppColors.primarySos,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
        return;
      }
    }

    final pos = locService.currentPosition!;
    final locText = 'LOC: ${pos.latitude.toStringAsFixed(5)}, ${pos.longitude.toStringAsFixed(5)} (Alt: ${pos.altitude.toStringAsFixed(0)}m)';
    final success = await client.sendMessage(locText, type: MessageType.location);
    if (mounted) {
      setState(() => _hasNewUnreadWhileScrolledUp = false);
      _scrollToBottom(animated: true);
      if (!success) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Failed to transmit location over LoRa.'),
            backgroundColor: AppColors.primarySos,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final client = context.watch<NodeClient>();
    final allMessages = client.messages;

    // Filter messages if telemetry/trail tab is selected
    final messages = _currentFilter == ChatFilter.all
        ? allMessages
        : allMessages.where((m) => m.type == MessageType.location || m.type == MessageType.sos).toList();

    final latestId = allMessages.isNotEmpty ? allMessages.last.id : 0;
    final count = allMessages.length;

    // Detect new messages from background polling or send
    if ((count > _lastMessageCount || latestId != _lastLatestMessageId) && _lastMessageCount > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (_isUserScrolledUp) {
          if (!_hasNewUnreadWhileScrolledUp) {
            setState(() => _hasNewUnreadWhileScrolledUp = true);
          }
        } else {
          _scrollToBottom(animated: true);
        }
      });
    } else if (_lastMessageCount == 0 && count > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scrollToBottom(animated: false);
      });
    }
    _lastMessageCount = count;
    _lastLatestMessageId = latestId;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Stack(
          children: [
            // Messages List scrolling under floating glass header & composer
            Positioned.fill(
              child: ListView.builder(
                controller: _scrollController,
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.only(
                  left: 16,
                  right: 16,
                  top: 130, // Clearance for floating glass header & filter
                  bottom: 176, // Clearance for floating glass composer & nav
                ),
                itemCount: messages.length,
                itemBuilder: (context, index) {
                  final msg = messages[index];
                  return _MessageBubble(
                    message: msg,
                    localNodePrefix: client.localNodePrefix,
                    onNavigateToMap: widget.onNavigateToMap,
                  );
                },
              ),
            ),

            // Top Floating Glass Header & Segmented Control
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: ClipRect(
                child: BackdropFilter(
                  filter: ImageFilter.blur(
                    sigmaX: LiquidGlassTheme.blurStandard,
                    sigmaY: LiquidGlassTheme.blurStandard,
                  ),
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
                    decoration: BoxDecoration(
                      color: AppColors.glassBackground.withValues(alpha: 0.85),
                      border: const Border(
                        bottom: BorderSide(
                          color: AppColors.glassBorder,
                          width: 1.0,
                        ),
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Trekker ${client.remoteNodePrefix} Link',
                                    style: AppTypography.headlineSmall,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'SX1278 RA-02 @ 433 MHz',
                                    style: AppTypography.bodySmall,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            NodeStatusBadge(status: client.status),
                          ],
                        ),
                        const SizedBox(height: 10),

                        // Inset Pill Glass Segmented Control
                        GlassSegmentedControl<ChatFilter>(
                          values: const [ChatFilter.all, ChatFilter.telemetry],
                          selectedValue: _currentFilter,
                          onValueChanged: (val) => setState(() => _currentFilter = val),
                          labels: const {
                            ChatFilter.all: 'Active Mesh Chat',
                            ChatFilter.telemetry: 'Trail & Beacons',
                          },
                          icons: const {
                            ChatFilter.all: Icons.chat_rounded,
                            ChatFilter.telemetry: Icons.location_on_rounded,
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // Floating Apple-inspired Translucent Glass Composer Area
            Positioned(
              left: 16,
              right: 16,
              bottom: 96, // Floats elegantly above bottom navigation
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
                  boxShadow: LiquidGlassTheme.elevationFloating,
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(
                      sigmaX: LiquidGlassTheme.blurFloating,
                      sigmaY: LiquidGlassTheme.blurFloating,
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppColors.glassBackground,
                        borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
                        border: Border.all(
                          color: AppColors.glassBorderSpecular,
                          width: 1.2,
                        ),
                      ),
                      child: Row(
                        children: [
                          LiquidGlassPressable(
                            onTap: _shareLocation,
                            child: Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: AppColors.secondaryTelemetry.withValues(alpha: 0.1),
                              ),
                              child: const Icon(
                                Icons.my_location_rounded,
                                color: AppColors.secondaryTelemetry,
                                size: 21,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _textController,
                              maxLines: null,
                              textCapitalization: TextCapitalization.sentences,
                              style: const TextStyle(
                                fontSize: 14.5,
                                color: AppColors.obsidianText,
                              ),
                              decoration: const InputDecoration(
                                hintText: 'Type off-grid LoRa message...',
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                isDense: true,
                                contentPadding: EdgeInsets.symmetric(vertical: 10),
                                fillColor: Colors.transparent,
                              ),
                              onSubmitted: (_) => _handleSend(),
                            ),
                          ),
                          const SizedBox(width: 6),
                          LiquidGlassPressable(
                            onTap: _handleSend,
                            child: Container(
                              width: 44,
                              height: 44,
                              decoration: const BoxDecoration(
                                color: AppColors.obsidianText,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: Color(0x33000000),
                                    offset: Offset(0, 3),
                                    blurRadius: 8,
                                  ),
                                ],
                              ),
                              child: _isSending
                                  ? const Center(
                                      child: SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          valueColor: AlwaysStoppedAnimation(Colors.white),
                                        ),
                                      ),
                                    )
                                  : const Icon(
                                      Icons.arrow_upward_rounded,
                                      color: Colors.white,
                                      size: 22,
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // Subtle Floating "New Messages" Pill Indicator
            if (_hasNewUnreadWhileScrolledUp)
              Positioned(
                bottom: 168,
                left: 0,
                right: 0,
                child: Center(
                  child: LiquidGlassPressable(
                    onTap: () {
                      setState(() => _hasNewUnreadWhileScrolledUp = false);
                      _scrollToBottom(animated: true);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                      decoration: BoxDecoration(
                        color: AppColors.obsidianText,
                        borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
                        boxShadow: LiquidGlassTheme.elevationFloating,
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.arrow_downward_rounded, color: Colors.white, size: 14),
                          SizedBox(width: 6),
                          Text(
                            'New messages',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  final LoraMessage message;
  final String? localNodePrefix;
  final VoidCallback? onNavigateToMap;

  const _MessageBubble({
    required this.message,
    this.localNodePrefix,
    this.onNavigateToMap,
  });

  @override
  Widget build(BuildContext context) {
    String? prefix = localNodePrefix;
    if (prefix == null) {
      try {
        prefix = context.read<NodeClient>().localNodePrefix;
      } catch (_) {
        prefix = null;
      }
    }
    final senderUpper = message.sender.toUpperCase();
    final effectiveLocalPrefix = (prefix ?? '').toUpperCase();

    // Dynamically resolve alignment relative to the current local node:
    // If sender is explicitly 'A' or 'B' and localNodePrefix is known,
    // match directly: sender == localNodePrefix -> isMe (Right side).
    // sender != localNodePrefix -> peer (Left side).
    // Otherwise fallback to message.isFromMe.
    final bool isMe = (effectiveLocalPrefix.isNotEmpty &&
            (senderUpper == 'A' || senderUpper == 'B'))
        ? (senderUpper == effectiveLocalPrefix)
        : message.isFromMe;

    final effectiveSender = (message.sender.isNotEmpty && message.sender.toUpperCase() != 'UNKNOWN')
        ? message.sender
        : (isMe
            ? (prefix ?? 'A')
            : ((prefix ?? 'A').toUpperCase() == 'A' ? 'B' : 'A'));

    final timeStr = DateFormat('HH:mm').format(message.timestamp);
    final isLocation = message.type == MessageType.location;
    final isSos = message.isSos;
    final isFall = message.isFallSos;
    final emergencyType = message.emergencyType;
    final loc = message.parsedLocation;

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.82,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(22),
            topRight: const Radius.circular(22),
            bottomLeft: Radius.circular(isMe ? 22 : 6),
            bottomRight: Radius.circular(isMe ? 6 : 22),
          ),
          boxShadow: isMe ? LiquidGlassTheme.elevationSubtle : LiquidGlassTheme.elevationCard,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(22),
            topRight: const Radius.circular(22),
            bottomLeft: Radius.circular(isMe ? 22 : 6),
            bottomRight: Radius.circular(isMe ? 6 : 22),
          ),
          child: BackdropFilter(
            filter: ImageFilter.blur(
              sigmaX: LiquidGlassTheme.blurStandard,
              sigmaY: LiquidGlassTheme.blurStandard,
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                gradient: isMe
                    ? (isSos
                        ? const LinearGradient(
                            colors: [Color(0xFFE6200E), Color(0xFFB51000)],
                          )
                        : LiquidGlassTheme.darkGlassSurfaceGradient)
                    : (isSos
                        ? const LinearGradient(
                            colors: [Color(0xFFFFF0EE), Color(0xFFFFDFDC)],
                          )
                        : LiquidGlassTheme.glassSurfaceGradient),
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(22),
                  topRight: const Radius.circular(22),
                  bottomLeft: Radius.circular(isMe ? 22 : 6),
                  bottomRight: Radius.circular(isMe ? 6 : 22),
                ),
                border: Border.all(
                  color: isMe
                      ? (isSos ? AppColors.primarySos : const Color(0x38FFFFFF))
                      : (isSos ? AppColors.primarySos.withValues(alpha: 0.5) : AppColors.glassBorderSpecular),
                  width: 1.1,
                ),
              ),
              child: Column(
                crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                children: [
                  // Prominent Emergency Header Badge when SOS
                  if (isSos) ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: isMe
                            ? Colors.white.withValues(alpha: 0.18)
                            : AppColors.primarySos.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
                        border: Border.all(
                          color: isMe ? Colors.white30 : AppColors.primarySos.withValues(alpha: 0.4),
                          width: 0.9,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isFall ? Icons.personal_injury_rounded : Icons.emergency_rounded,
                            size: 13,
                            color: isMe ? Colors.white : AppColors.primarySos,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            isFall
                                ? 'AUTOMATIC FALL SOS'
                                : (emergencyType != null ? 'SOS: $emergencyType' : 'EMERGENCY SOS'),
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                              color: isMe ? Colors.white : AppColors.primarySos,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  // Sender Header & RSSI telemetry
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        isMe ? 'Node $effectiveSender (You)' : 'Node $effectiveSender',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: isMe ? Colors.white70 : AppColors.secondaryText,
                        ),
                      ),
                      if (!isMe && message.rssi != null) ...[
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
                            '${message.rssi} dBm',
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: AppColors.secondaryTelemetry,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),

                  // Message Text with location icon if coordinates
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isLocation) ...[
                        Icon(
                          Icons.location_on_rounded,
                          size: 16,
                          color: isMe ? Colors.white : AppColors.secondaryTelemetry,
                        ),
                        const SizedBox(width: 4),
                      ] else if (isSos) ...[
                        Icon(
                          Icons.emergency_rounded,
                          size: 16,
                          color: isMe ? Colors.white : AppColors.primarySos,
                        ),
                        const SizedBox(width: 4),
                      ],
                      Flexible(
                        child: Text(
                          message.text,
                          style: TextStyle(
                            fontSize: 14.5,
                            color: isMe ? Colors.white : AppColors.obsidianText,
                            fontWeight: isSos ? FontWeight.w700 : FontWeight.w400,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),

                  // Interactive Location Card (Open in Map / Google Maps)
                  if (loc != null && loc.isValid) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: isMe
                            ? Colors.black.withValues(alpha: 0.28)
                            : AppColors.cardSurface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isMe
                              ? const Color(0x33FFFFFF)
                              : AppColors.secondaryTelemetry.withValues(alpha: 0.28),
                          width: 0.9,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(
                                Icons.pin_drop_rounded,
                                size: 14,
                                color: AppColors.secondaryTelemetry,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                'COORDINATES',
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0.8,
                                  color: isMe ? Colors.white70 : AppColors.secondaryTelemetry,
                                ),
                              ),
                              if (loc.altitude != null) ...[
                                const Spacer(),
                                Text(
                                  '${loc.altitude!.toStringAsFixed(0)}m ASL',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: isMe ? Colors.white70 : AppColors.secondaryText,
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            loc.toReadableString(),
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              fontFamily: 'monospace',
                              color: isMe ? Colors.white : AppColors.obsidianText,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              // Open in SafeZ Map
                              Expanded(
                                child: InkWell(
                                  onTap: () {
                                    final client = context.read<NodeClient>();
                                    client.focusLocationOnMap(
                                      latitude: loc.latitude,
                                      longitude: loc.longitude,
                                      altitude: loc.altitude,
                                      label: 'Node $effectiveSender Location',
                                      sender: effectiveSender,
                                      timestamp: message.timestamp,
                                      rssi: message.rssi,
                                    );
                                    onNavigateToMap?.call();
                                  },
                                  borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(vertical: 6),
                                    decoration: BoxDecoration(
                                      color: isMe
                                          ? Colors.white.withValues(alpha: 0.18)
                                          : AppColors.secondaryTelemetry,
                                      borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
                                    ),
                                    child: const Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          Icons.map_rounded,
                                          size: 13,
                                          color: Colors.white,
                                        ),
                                        SizedBox(width: 4),
                                        Text(
                                          'Open in Map',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),

                              // Open in Google Maps (External)
                              InkWell(
                                onTap: () {
                                  LocationParser.openExternalMaps(
                                    loc.latitude,
                                    loc.longitude,
                                    label: 'Node $effectiveSender',
                                  );
                                },
                                borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: isMe
                                        ? Colors.white.withValues(alpha: 0.1)
                                        : AppColors.cardSurfaceMuted,
                                    borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
                                    border: Border.all(
                                      color: isMe ? Colors.white24 : AppColors.borderHairline,
                                      width: 0.8,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.open_in_new_rounded,
                                        size: 12,
                                        color: isMe ? Colors.white : AppColors.obsidianText,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        'Google Maps',
                                        style: TextStyle(
                                          color: isMe ? Colors.white : AppColors.obsidianText,
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),

                              // Copy Coordinates button
                              IconButton(
                                constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                                padding: EdgeInsets.zero,
                                icon: Icon(
                                  Icons.copy_rounded,
                                  size: 13,
                                  color: isMe ? Colors.white70 : AppColors.secondaryText,
                                ),
                                tooltip: 'Copy Coordinates',
                                onPressed: () {
                                  LocationParser.copyCoordinates(loc.latitude, loc.longitude);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('Copied coordinates: ${loc.toDecimalString()}'),
                                      duration: const Duration(seconds: 2),
                                      behavior: SnackBarBehavior.floating,
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ] else if (isLocation && (loc == null || !loc.isValid)) ...[
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppColors.primarySos.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.warning_amber_rounded, size: 14, color: AppColors.primarySos),
                          SizedBox(width: 6),
                          Text(
                            'Invalid or missing coordinates',
                            style: TextStyle(fontSize: 11, color: AppColors.primarySos, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 6),

                  // Timestamp and LoRa Radio Status Checkmarks
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        timeStr,
                        style: TextStyle(
                          fontSize: 10,
                          color: isMe ? Colors.white54 : AppColors.mutedText,
                        ),
                      ),
                      if (isMe) ...[
                        const SizedBox(width: 6),
                        _StatusIcon(status: message.status),
                      ] else if (isSos) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: AppColors.tertiarySuccess.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(
                              color: AppColors.tertiarySuccess.withValues(alpha: 0.3),
                              width: 0.8,
                            ),
                          ),
                          child: const Text(
                            'LoRa Received',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              color: AppColors.tertiarySuccess,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusIcon extends StatelessWidget {
  final MessageStatus status;

  const _StatusIcon({required this.status});

  @override
  Widget build(BuildContext context) {
    switch (status) {
      case MessageStatus.queued:
      case MessageStatus.sending:
        return const SizedBox(
          width: 12,
          height: 12,
          child: CircularProgressIndicator(
            strokeWidth: 1.5,
            valueColor: AlwaysStoppedAnimation(Colors.white70),
          ),
        );
      case MessageStatus.sent:
        return const Icon(
          Icons.check_rounded,
          size: 13,
          color: Colors.white70,
        );
      case MessageStatus.delivered:
        return const Icon(
          Icons.done_all_rounded,
          size: 14,
          color: AppColors.tertiarySuccess,
        );
      case MessageStatus.failed:
        return const Icon(
          Icons.error_outline_rounded,
          size: 13,
          color: AppColors.primarySos,
        );
    }
  }
}
