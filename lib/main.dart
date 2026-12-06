import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'core/network/node_client.dart';
import 'core/services/location_service.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/liquid_glass_background.dart';
import 'core/widgets/liquid_glass_nav.dart';
import 'features/chat/chat_screen.dart';
import 'features/contacts/contacts_screen.dart';
import 'features/home/home_screen.dart';
import 'features/map/map_screen.dart';
import 'features/settings/settings_screen.dart';

import 'core/models/lora_message.dart';
import 'core/services/fall_alarm_service.dart';
import 'core/services/fall_detection_service.dart';
import 'core/theme/liquid_glass_theme.dart';
import 'core/widgets/liquid_glass_pressable.dart';
import 'features/sos/fall_alert_overlay.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );
  runApp(const SafeZApp());
}

class SafeZApp extends StatelessWidget {
  const SafeZApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => NodeClient(initialPrefix: 'A')),
        ChangeNotifierProvider(create: (_) => LocationService()),
        ChangeNotifierProvider(create: (_) => FallAlarmService()),
        ChangeNotifierProxyProvider3<NodeClient, LocationService, FallAlarmService, FallDetectionService>(
          create: (ctx) => FallDetectionService(
            nodeClient: ctx.read<NodeClient>(),
            locationService: ctx.read<LocationService>(),
            alarmService: ctx.read<FallAlarmService>(),
          ),
          update: (_, client, loc, alarm, prev) =>
              prev ??
              FallDetectionService(
                nodeClient: client,
                locationService: loc,
                alarmService: alarm,
              ),
        ),
      ],
      child: MaterialApp(
        title: 'SafeZ',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.lightTheme,
        home: const MainNavigationShell(),
      ),
    );
  }
}

class MainNavigationShell extends StatefulWidget {
  const MainNavigationShell({super.key});

  @override
  State<MainNavigationShell> createState() => _MainNavigationShellState();
}

class _MainNavigationShellState extends State<MainNavigationShell>
    with WidgetsBindingObserver {
  int _currentTabIndex = 0;
  int? _dismissedIncomingSosId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (!mounted) return;
    final client = context.read<NodeClient>();
    if (state == AppLifecycleState.resumed) {
      client.startPolling();
    } else if (state == AppLifecycleState.paused) {
      client.stopPolling();
    }
  }

  void _onTabSelected(int index) {
    if (_currentTabIndex != index) {
      setState(() => _currentTabIndex = index);
    }
  }

  @override
  Widget build(BuildContext context) {
    final client = context.watch<NodeClient>();

    // Locate freshest incoming SOS message from peer
    LoraMessage? incomingSos;
    for (final m in client.messages.reversed) {
      if (!m.isFromMe && m.isSos) {
        incomingSos = m;
        break;
      }
    }

    final showIncomingSosBanner =
        incomingSos != null && incomingSos.id != _dismissedIncomingSosId;

    return Scaffold(
      backgroundColor: AppColors.canvas,
      body: LiquidGlassBackground(
        child: Stack(
          children: [
            // Preserves state of all 5 views cleanly in-place without horizontal sliding
            IndexedStack(
              index: _currentTabIndex,
              children: [
                HomeScreen(
                  onNavigateToChat: () => _onTabSelected(1),
                ),
                ChatScreen(
                  onNavigateToMap: () => _onTabSelected(2),
                ),
                const MapScreen(),
                const ContactsScreen(),
                const SettingsScreen(),
              ],
            ),

            // Top Incoming Emergency SOS Banner for Phone B / Remote Trekker
            if (showIncomingSosBanner) ...[
              Positioned(
                top: 10,
                left: 16,
                right: 16,
                child: SafeArea(
                  child: _buildIncomingSosBanner(incomingSos, client),
                ),
              ),
            ],

            // Floating Apple-inspired Liquid Glass navigation capsule
            LiquidGlassNav(
              currentIndex: _currentTabIndex,
              onTabSelected: _onTabSelected,
            ),

            // Full-screen Liquid Glass Fall Response Overlay for local fall detection
            FallAlertOverlay(
              onNavigateToChat: () => _onTabSelected(1),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildIncomingSosBanner(LoraMessage sosMsg, NodeClient client) {
    final isFall = sosMsg.isFallSos;
    final emergencyType = sosMsg.emergencyType ?? 'Emergency SOS';
    final loc = sosMsg.parsedLocation;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF1E0A0A).withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppColors.primarySos,
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primarySos.withValues(alpha: 0.35),
            blurRadius: 18,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: const BoxDecoration(
                  color: AppColors.primarySos,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  isFall ? Icons.personal_injury_rounded : Icons.emergency_rounded,
                  color: Colors.white,
                  size: 16,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '🚨 ${isFall ? "FALL SOS DETECTED" : "EMERGENCY SOS"}: NODE ${sosMsg.sender}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.5,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      emergencyType,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.white70,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded, size: 18, color: Colors.white70),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                onPressed: () {
                  setState(() {
                    _dismissedIncomingSosId = sosMsg.id;
                  });
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              if (loc != null && loc.isValid) ...[
                Expanded(
                  child: LiquidGlassPressable(
                    onTap: () {
                      client.focusLocationOnMap(
                        latitude: loc.latitude,
                        longitude: loc.longitude,
                        altitude: loc.altitude,
                        label: 'Node ${sosMsg.sender} ($emergencyType)',
                        sender: sosMsg.sender,
                        timestamp: sosMsg.timestamp,
                        rssi: sosMsg.rssi,
                      );
                      _onTabSelected(2); // Jump to Map
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      decoration: BoxDecoration(
                        color: AppColors.secondaryTelemetry,
                        borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.map_rounded, size: 13, color: Colors.white),
                          SizedBox(width: 4),
                          Text(
                            'View on Map',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: LiquidGlassPressable(
                  onTap: () => _onTabSelected(1), // Jump to Chat
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
                      border: Border.all(color: Colors.white24, width: 0.8),
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.chat_bubble_outline_rounded, size: 13, color: Colors.white),
                        SizedBox(width: 4),
                        Text(
                          'Open Chat',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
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
    );
  }
}
