import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import '../../core/models/lora_message.dart';
import '../../core/network/node_client.dart';
import '../../core/services/location_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/theme/liquid_glass_theme.dart';
import '../../core/utils/location_parser.dart';
import '../../core/widgets/glass_segmented_control.dart';
import '../../core/widgets/liquid_glass_card.dart';
import '../../core/widgets/liquid_glass_pressable.dart';

enum MapLayer { all, peers, waypoints }

class MapMarkerData {
  final String id;
  final String title;
  final String sender;
  final double latitude;
  final double longitude;
  final double? altitude;
  final DateTime timestamp;
  final bool isSos;
  final bool isUser;
  final int? rssi;
  final double? snr;
  final String? snippet;

  const MapMarkerData({
    required this.id,
    required this.title,
    required this.sender,
    required this.latitude,
    required this.longitude,
    this.altitude,
    required this.timestamp,
    this.isSos = false,
    this.isUser = false,
    this.rssi,
    this.snr,
    this.snippet,
  });

  LatLng get toLatLng => LatLng(latitude, longitude);

  bool get isStale => DateTime.now().difference(timestamp).inMinutes > 30;
}

class MapScreen extends StatefulWidget {
  final VoidCallback? onNavigateToChat;

  const MapScreen({
    super.key,
    this.onNavigateToChat,
  });

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  final MapController _mapController = MapController();
  MapLayer _selectedLayer = MapLayer.all;
  MapMarkerData? _selectedMarker;
  bool _isBroadcastingGps = false;
  double _currentZoom = 14.0;
  ParsedLocation? _lastFocusedLocation;

  // Fallback initial coordinate (Mount Wilson / Angeles Crest Trailhead)
  static const LatLng _defaultCenter = LatLng(34.2148, -118.1729);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final client = context.watch<NodeClient>();
    final focused = client.focusedMapLocation;

    if (focused != null && focused.isValid && focused != _lastFocusedLocation) {
      _lastFocusedLocation = focused;
      _selectedMarker = MapMarkerData(
        id: 'focused_${focused.latitude}_${focused.longitude}',
        title: client.focusedMapLabel ?? 'Selected Location',
        sender: client.focusedMapSender ?? 'Target',
        latitude: focused.latitude,
        longitude: focused.longitude,
        altitude: focused.altitude,
        timestamp: client.focusedMapTime ?? DateTime.now(),
        rssi: client.focusedMapRssi,
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _mapController.move(LatLng(focused.latitude, focused.longitude), 15.5);
        }
      });
    }
  }

  void _zoomIn() {
    _currentZoom = (_currentZoom + 1).clamp(3.0, 18.0);
    _mapController.move(_mapController.camera.center, _currentZoom);
  }

  void _zoomOut() {
    _currentZoom = (_currentZoom - 1).clamp(3.0, 18.0);
    _mapController.move(_mapController.camera.center, _currentZoom);
  }

  void _recenterOnUser() {
    final locService = context.read<LocationService>();
    if (locService.hasValidFix) {
      final pos = locService.currentPosition!;
      final target = LatLng(pos.latitude, pos.longitude);
      _mapController.move(target, 16.0);
      setState(() {
        _selectedMarker = MapMarkerData(
          id: 'user_live',
          title: 'My GPS Location',
          sender: 'You',
          latitude: pos.latitude,
          longitude: pos.longitude,
          altitude: pos.altitude,
          timestamp: pos.timestamp,
          isUser: true,
        );
      });
    } else {
      locService.refreshCurrentPosition();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Acquiring current GPS location from phone sensors...'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _broadcastGpsOverLora() async {
    if (_isBroadcastingGps) return;
    final locService = context.read<LocationService>();
    final client = context.read<NodeClient>();

    if (!locService.hasValidFix) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Acquiring real GPS lock... Please verify location permissions.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      final refreshed = await locService.refreshCurrentPosition();
      if (refreshed == null || !locService.hasValidFix) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(locService.errorMessage ?? 'GPS satellite fix unavailable.'),
              backgroundColor: AppColors.primarySos,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
        return;
      }
    }

    setState(() => _isBroadcastingGps = true);
    final pos = locService.currentPosition!;
    final locText = 'LOC: ${pos.latitude.toStringAsFixed(5)}, ${pos.longitude.toStringAsFixed(5)} (Alt: ${pos.altitude.toStringAsFixed(0)}m)';
    final success = await client.sendMessage(locText, type: MessageType.location);

    if (mounted) {
      setState(() => _isBroadcastingGps = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              Icon(
                success ? Icons.check_circle_rounded : Icons.error_outline_rounded,
                color: Colors.white,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  success
                    ? 'Transmitted live coordinates to Node ${client.remoteNodePrefix}'
                    : 'Failed to broadcast coordinates. LoRa node unreachable.',
                ),
              ),
            ],
          ),
          backgroundColor: success ? AppColors.tertiarySuccess : AppColors.primarySos,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  List<MapMarkerData> _extractMarkers(List<LoraMessage> messages, GpsPosition? userPos) {
    final List<MapMarkerData> markers = [];

    // 1. Current user GPS marker (if fix available)
    if (userPos != null) {
      markers.add(
        MapMarkerData(
          id: 'user_position',
          title: 'My Position',
          sender: 'You',
          latitude: userPos.latitude,
          longitude: userPos.longitude,
          altitude: userPos.altitude,
          timestamp: userPos.timestamp,
          isUser: true,
        ),
      );
    }

    // 2. Extract locations from received messages (Node A, Node B, SOS)
    for (final msg in messages) {
      final loc = msg.parsedLocation;
      if (loc != null && loc.isValid) {
        final isSos = msg.type == MessageType.sos;
        markers.add(
          MapMarkerData(
            id: 'msg_${msg.id}',
            title: isSos ? '🚨 SOS: Node ${msg.sender}' : 'Node ${msg.sender} Beacon',
            sender: msg.sender,
            latitude: loc.latitude,
            longitude: loc.longitude,
            altitude: loc.altitude,
            timestamp: msg.timestamp,
            isSos: isSos,
            rssi: msg.rssi,
            snr: msg.snr,
            snippet: msg.text,
          ),
        );
      }
    }

    // Filter by selected layer
    switch (_selectedLayer) {
      case MapLayer.all:
        return markers;
      case MapLayer.peers:
        return markers.where((m) => !m.isSos).toList();
      case MapLayer.waypoints:
        return markers.where((m) => m.isSos || m.isUser).toList();
    }
  }

  @override
  Widget build(BuildContext context) {
    final client = context.watch<NodeClient>();
    final locService = context.watch<LocationService>();
    final userPos = locService.currentPosition;
    final allMarkers = _extractMarkers(client.messages, userPos);

    final LatLng initialCenter = userPos != null
        ? LatLng(userPos.latitude, userPos.longitude)
        : (allMarkers.isNotEmpty ? allMarkers.last.toLatLng : _defaultCenter);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Stack(
          children: [
            // Scrollable Content Layout
            ListView(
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
                          Text('Offline Map & Vectors', style: AppTypography.headlineSmall),
                          const SizedBox(height: 2),
                          Text(
                            'P2P Bearing & Distance over LoRa',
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
                            locService.hasValidFix
                                ? Icons.gps_fixed_rounded
                                : Icons.satellite_alt_rounded,
                            size: 14,
                            color: locService.hasValidFix
                                ? AppColors.tertiarySuccess
                                : AppColors.secondaryTelemetry,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            locService.hasValidFix ? 'GPS Active' : 'Offline Mode',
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
                const SizedBox(height: 16),

                // Inset Pill Glass Layer Selector
                GlassSegmentedControl<MapLayer>(
                  values: const [MapLayer.all, MapLayer.peers, MapLayer.waypoints],
                  selectedValue: _selectedLayer,
                  onValueChanged: (layer) => setState(() => _selectedLayer = layer),
                  labels: const {
                    MapLayer.all: 'All Vectors',
                    MapLayer.peers: 'Active Peers',
                    MapLayer.waypoints: 'Waypoints / SOS',
                  },
                  icons: const {
                    MapLayer.all: Icons.hub_rounded,
                    MapLayer.peers: Icons.people_outline_rounded,
                    MapLayer.waypoints: Icons.emergency_rounded,
                  },
                ),
                const SizedBox(height: 16),

                // Real Hardware GPS Fix Glass Card
                _buildGpsStatusCard(locService),
                const SizedBox(height: 16),

                // Interactive Map Container
                Container(
                  height: 380,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusStandard),
                    boxShadow: LiquidGlassTheme.elevationCard,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusStandard),
                    child: Stack(
                      children: [
                        // Underlying High-Tech Radar Mesh Canvas (Visible when offline/fallback)
                        Positioned.fill(
                          child: CustomPaint(
                            painter: _MeshGridPainter(),
                          ),
                        ),

                        // Interactive FlutterMap Layer
                        FlutterMap(
                          mapController: _mapController,
                          options: MapOptions(
                            initialCenter: initialCenter,
                            initialZoom: _currentZoom,
                            minZoom: 3.0,
                            maxZoom: 18.0,
                            interactionOptions: const InteractionOptions(
                              flags: InteractiveFlag.all,
                            ),
                            onTap: (tapPosition, point) {
                              if (_selectedMarker != null) {
                                setState(() => _selectedMarker = null);
                              }
                            },
                          ),
                          children: [
                            // OpenStreetMap Tile Layer with Offline-friendly user-agent
                            TileLayer(
                              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                              userAgentPackageName: 'com.safez.app.safez_app',
                              tileBuilder: (context, tileWidget, tile) {
                                return Opacity(
                                  opacity: 0.92,
                                  child: tileWidget,
                                );
                              },
                            ),

                            // Map Markers Layer
                            MarkerLayer(
                              markers: allMarkers.map((marker) {
                                return Marker(
                                  point: marker.toLatLng,
                                  width: marker.isUser ? 54 : 44,
                                  height: marker.isUser ? 54 : 44,
                                  child: _buildMarkerWidget(marker),
                                );
                              }).toList(),
                            ),
                          ],
                        ),

                        // Offline Status Strip across top of map
                        Positioned(
                          top: 10,
                          left: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppColors.obsidianText.withValues(alpha: 0.85),
                              borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
                              border: Border.all(color: Colors.white24, width: 0.8),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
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
                                const Text(
                                  'LoRa Mesh Grid • OpenStreetMap',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),

                        // Floating Map Controls: Recenter, Zoom In, Zoom Out
                        Positioned(
                          right: 12,
                          bottom: 12,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _buildMapControlButton(
                                icon: Icons.my_location_rounded,
                                tooltip: 'My GPS Location',
                                onTap: _recenterOnUser,
                              ),
                              const SizedBox(height: 8),
                              _buildMapControlButton(
                                icon: Icons.add_rounded,
                                tooltip: 'Zoom In',
                                onTap: _zoomIn,
                              ),
                              const SizedBox(height: 8),
                              _buildMapControlButton(
                                icon: Icons.remove_rounded,
                                tooltip: 'Zoom Out',
                                onTap: _zoomOut,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // Selected Marker Details Panel
                if (_selectedMarker != null) ...[
                  _buildMarkerDetailCard(_selectedMarker!, userPos),
                  const SizedBox(height: 16),
                ],

                // Broadcast GPS Button with Real Device Coordinates
                LiquidGlassPressable(
                  onTap: _broadcastGpsOverLora,
                  child: Container(
                    height: 56,
                    decoration: BoxDecoration(
                      color: AppColors.obsidianText,
                      borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
                      boxShadow: LiquidGlassTheme.elevationFloating,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _isBroadcastingGps
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: AlwaysStoppedAnimation(Colors.white),
                                ),
                              )
                            : const Icon(Icons.share_location_rounded, color: Colors.white, size: 20),
                        const SizedBox(width: 10),
                        Text(
                          _isBroadcastingGps
                              ? 'Transmitting GPS over LoRa...'
                              : 'Broadcast Real GPS Over LoRa',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 80), // Clearance for bottom navigation capsule
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGpsStatusCard(LocationService locService) {
    final status = locService.status;
    final pos = locService.currentPosition;

    String badgeText;
    Color badgeColor;
    switch (status) {
      case GpsFixStatus.locked:
        badgeText = 'FIX: 3D LOCK';
        badgeColor = AppColors.tertiarySuccess;
        break;
      case GpsFixStatus.acquiring:
        badgeText = 'ACQUIRING FIX...';
        badgeColor = Colors.orange;
        break;
      case GpsFixStatus.stale:
        badgeText = 'STALE FIX';
        badgeColor = Colors.amber;
        break;
      case GpsFixStatus.serviceDisabled:
        badgeText = 'GPS DISABLED';
        badgeColor = AppColors.primarySos;
        break;
      case GpsFixStatus.permissionDenied:
      case GpsFixStatus.permissionDeniedForever:
        badgeText = 'NO PERMISSION';
        badgeColor = AppColors.primarySos;
        break;
      case GpsFixStatus.unknown:
        badgeText = 'INITIALIZING';
        badgeColor = AppColors.secondaryText;
        break;
    }

    return LiquidGlassCard(
      tier: LiquidGlassTier.elevated,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.gps_fixed_rounded,
                    size: 16,
                    color: badgeColor,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'HARDWARE GPS POSITION',
                    style: AppTypography.labelMedium.copyWith(
                      letterSpacing: 1.0,
                      color: AppColors.secondaryText,
                    ),
                  ),
                ],
              ),
              InkWell(
                onTap: () => locService.refreshCurrentPosition(),
                borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill),
                    border: Border.all(
                      color: badgeColor.withValues(alpha: 0.3),
                      width: 0.8,
                    ),
                  ),
                  child: Text(
                    badgeText,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: badgeColor,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          if (pos != null) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _CoordinateField(
                  label: 'LATITUDE',
                  value: '${pos.latitude.toStringAsFixed(5)}°',
                ),
                _CoordinateField(
                  label: 'LONGITUDE',
                  value: '${pos.longitude.toStringAsFixed(5)}°',
                ),
                _CoordinateField(
                  label: 'ALTITUDE',
                  value: '${pos.altitude.toStringAsFixed(0)} m ASL',
                ),
              ],
            ),
          ] else ...[
            Row(
              children: [
                const Icon(Icons.info_outline_rounded, size: 16, color: AppColors.secondaryText),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    locService.errorMessage ?? 'Waiting for physical satellite signal...',
                    style: const TextStyle(fontSize: 12, color: AppColors.secondaryText),
                  ),
                ),
                TextButton(
                  onPressed: () => locService.init(),
                  child: const Text('Retry', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMarkerWidget(MapMarkerData marker) {
    return GestureDetector(
      onTap: () {
        setState(() => _selectedMarker = marker);
        _mapController.move(marker.toLatLng, _mapController.camera.zoom);
      },
      child: Center(
        child: marker.isUser
            ? _buildUserPuck()
            : (marker.isSos ? _buildSosPuck(marker) : _buildPeerPuck(marker)),
      ),
    );
  }

  Widget _buildUserPuck() {
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.secondaryTelemetry.withValues(alpha: 0.22),
        border: Border.all(color: AppColors.secondaryTelemetry, width: 2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x662563EB),
            blurRadius: 10,
            spreadRadius: 2,
          ),
        ],
      ),
      child: const Center(
        child: Icon(
          Icons.navigation_rounded,
          color: AppColors.secondaryTelemetry,
          size: 24,
        ),
      ),
    );
  }

  Widget _buildPeerPuck(MapMarkerData marker) {
    final isNodeB = marker.sender.toUpperCase() == 'B';
    final color = isNodeB ? AppColors.tertiarySuccess : const Color(0xFF00B0FF);

    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: AppColors.obsidianText,
        shape: BoxShape.circle,
        border: Border.all(color: color, width: 2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Center(
        child: Text(
          marker.sender,
          style: TextStyle(
            color: color,
            fontWeight: FontWeight.w900,
            fontSize: 14,
          ),
        ),
      ),
    );
  }

  Widget _buildSosPuck(MapMarkerData marker) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: AppColors.primarySos,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x80E6200E),
            blurRadius: 12,
            spreadRadius: 2,
          ),
        ],
      ),
      child: const Center(
        child: Icon(
          Icons.emergency_rounded,
          color: Colors.white,
          size: 20,
        ),
      ),
    );
  }

  Widget _buildMarkerDetailCard(MapMarkerData marker, GpsPosition? userPos) {
    final distanceStr = userPos != null
        ? LocationParser.formatDistance(
            LocationParser.calculateDistanceMeters(
              userPos.latitude,
              userPos.longitude,
              marker.latitude,
              marker.longitude,
            ),
          )
        : 'Unknown (No GPS fix)';

    final bearingStr = userPos != null
        ? LocationParser.formatBearing(
            LocationParser.calculateBearingDegrees(
              userPos.latitude,
              userPos.longitude,
              marker.latitude,
              marker.longitude,
            ),
          )
        : 'N/A';

    final timeStr = DateFormat('HH:mm:ss').format(marker.timestamp);

    return LiquidGlassCard(
      tier: LiquidGlassTier.elevated,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: marker.isSos
                      ? AppColors.primarySos.withValues(alpha: 0.12)
                      : AppColors.secondaryTelemetry.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  marker.isSos
                      ? Icons.emergency_rounded
                      : (marker.isUser ? Icons.person_pin_circle_rounded : Icons.cell_tower_rounded),
                  color: marker.isSos ? AppColors.primarySos : AppColors.secondaryTelemetry,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      marker.title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.obsidianText,
                      ),
                    ),
                    Text(
                      'Updated at $timeStr ${marker.isStale ? "• Stale (>30m)" : "• Recent"}',
                      style: const TextStyle(fontSize: 11, color: AppColors.secondaryText),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded, size: 20, color: AppColors.secondaryText),
                onPressed: () => setState(() => _selectedMarker = null),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Coordinates & Vector Details
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.cardSurface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.borderHairline, width: 0.8),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${marker.latitude.toStringAsFixed(5)}°, ${marker.longitude.toStringAsFixed(5)}°',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                        color: AppColors.obsidianText,
                      ),
                    ),
                    if (marker.altitude != null)
                      Text(
                        '${marker.altitude!.toStringAsFixed(0)}m ASL',
                        style: const TextStyle(fontSize: 12, color: AppColors.secondaryText, fontWeight: FontWeight.w600),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.straighten_rounded, size: 14, color: AppColors.secondaryTelemetry),
                        const SizedBox(width: 4),
                        Text(
                          'Dist: $distanceStr',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.obsidianText),
                        ),
                      ],
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.explore_rounded, size: 14, color: AppColors.tertiarySuccess),
                        const SizedBox(width: 4),
                        Text(
                          'Bearing: $bearingStr',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.obsidianText),
                        ),
                      ],
                    ),
                  ],
                ),
                if (marker.rssi != null) ...[
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(Icons.wifi_tethering_rounded, size: 13, color: AppColors.secondaryTelemetry),
                      const SizedBox(width: 4),
                      Text(
                        'Signal: ${marker.rssi} dBm ${marker.snr != null ? "• ${marker.snr} dB SNR" : ""}',
                        style: const TextStyle(fontSize: 11, color: AppColors.secondaryText),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Action Buttons: Open in Google Maps & Copy Coordinates
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () {
                    LocationParser.openExternalMaps(
                      marker.latitude,
                      marker.longitude,
                      label: marker.title,
                    );
                  },
                  icon: const Icon(Icons.open_in_new_rounded, size: 15),
                  label: const Text('Google Maps', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.obsidianText,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () {
                  LocationParser.copyCoordinates(marker.latitude, marker.longitude);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Copied: ${marker.latitude.toStringAsFixed(6)}, ${marker.longitude.toStringAsFixed(6)}'),
                      duration: const Duration(seconds: 2),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                },
                icon: const Icon(Icons.copy_rounded, size: 15),
                label: const Text('Copy', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.obsidianText,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(LiquidGlassTheme.radiusPill)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMapControlButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.glassBackground,
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.glassBorderSpecular, width: 1.0),
        boxShadow: LiquidGlassTheme.elevationFloating,
      ),
      child: IconButton(
        icon: Icon(icon, color: AppColors.obsidianText, size: 20),
        tooltip: tooltip,
        onPressed: onTap,
      ),
    );
  }
}

class _CoordinateField extends StatelessWidget {
  final String label;
  final String value;

  const _CoordinateField({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.8,
            color: AppColors.secondaryText,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: const TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: AppColors.obsidianText,
            fontFamily: 'monospace',
          ),
        ),
      ],
    );
  }
}

class _MeshGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0x18000000)
      ..strokeWidth = 0.8;

    const double step = 28.0;

    for (double x = 0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }

    for (double y = 0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
