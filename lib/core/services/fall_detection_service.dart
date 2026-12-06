import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/fall_settings_model.dart';
import '../models/lora_message.dart';
import '../network/node_client.dart';
import '../utils/location_parser.dart';
import 'fall_alarm_service.dart';
import 'location_service.dart';

enum FallDetectionState {
  idle,
  countdown,
  dispatched,
  canceled,
}

class FallDetectionService extends ChangeNotifier {
  final NodeClient nodeClient;
  final LocationService locationService;
  final FallAlarmService alarmService;
  final http.Client _httpClient;

  FallSettings _settings = const FallSettings();
  FallDetectionState _state = FallDetectionState.idle;
  int _remainingSeconds = 30;
  int _lastHandledFallCount = 0;
  bool _isInitialized = false;
  Timer? _countdownTimer;
  Timer? _idleResetTimer;

  // Metadata of current fall event
  double? _lastFallG;
  DateTime? _fallTriggerTime;
  String? _dispatchedPayload;
  bool _lastDispatchSuccess = false;

  FallSettings get settings => _settings;
  FallDetectionState get state => _state;
  int get remainingSeconds => _remainingSeconds;
  double? get lastFallG => _lastFallG;
  DateTime? get fallTriggerTime => _fallTriggerTime;
  String? get dispatchedPayload => _dispatchedPayload;
  bool get lastDispatchSuccess => _lastDispatchSuccess;
  bool get isCountdownActive => _state == FallDetectionState.countdown;

  FallDetectionService({
    required this.nodeClient,
    required this.locationService,
    required this.alarmService,
    http.Client? httpClient,
  }) : _httpClient = httpClient ?? http.Client() {
    nodeClient.addListener(_onNodeStatusChanged);
  }

  void updateSettings(FallSettings newSettings) {
    _settings = newSettings;
    notifyListeners();
  }

  void _onNodeStatusChanged() {
    final status = nodeClient.status;
    final isNodeA = nodeClient.localNodePrefix.toUpperCase() == 'A';

    // Fall detection sensor is physically on Node A only.
    if (!isNodeA || !_settings.isEnabled) return;

    // First time we connect to Node A, sync baseline count so we don't fire on stale historical events
    if (!_isInitialized) {
      if (status.isConnected) {
        _lastHandledFallCount = status.fallCount;
        _isInitialized = true;
      }
      return;
    }

    // If node restarted/rebooted and counter rolled over, re-sync baseline
    if (status.fallCount < _lastHandledFallCount) {
      _lastHandledFallCount = 0;
    }

    // Check for NEW fall event using monotonically increasing fall count
    if (status.fallCount > _lastHandledFallCount) {
      final newCount = status.fallCount;
      _lastHandledFallCount = newCount;
      _lastFallG = status.fallG;

      // Prevent duplicate countdowns if already active or recently dispatched
      if (_state == FallDetectionState.countdown || _state == FallDetectionState.dispatched) return;

      _triggerFallCountdown(gForce: status.fallG);
    }
  }

  /// Triggers the fall cancellation countdown. Can also be called directly for simulation/testing.
  void triggerFallCountdownForTesting({double gForce = 2.8}) {
    _triggerFallCountdown(gForce: gForce);
  }

  void _triggerFallCountdown({double? gForce}) {
    // Prevent duplicate countdowns if already in countdown or dispatched
    if (_state == FallDetectionState.countdown || _state == FallDetectionState.dispatched) {
      return;
    }

    _countdownTimer?.cancel();
    _idleResetTimer?.cancel();
    _lastFallG = gForce;
    _fallTriggerTime = DateTime.now();
    _remainingSeconds = _settings.countdownSeconds;
    _state = FallDetectionState.countdown;
    notifyListeners();

    // Start auditory and tactile alarm immediately
    alarmService.startAlarm(
      soundType: _settings.soundType,
      vibration: _settings.vibrationEnabled,
    );

    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_remainingSeconds > 1) {
        _remainingSeconds--;
        notifyListeners();
      } else {
        _remainingSeconds = 0;
        timer.cancel();
        _countdownTimer = null;
        _dispatchAutomaticFallSos();
      }
    });
  }

  /// Called when the user presses "I'M OK — CANCEL SOS"
  Future<void> cancelFallAlert() async {
    _countdownTimer?.cancel();
    _countdownTimer = null;

    // Immediately stop auditory alarm and haptics
    alarmService.stopAlarm();

    _state = FallDetectionState.canceled;
    notifyListeners();

    // Acknowledge event on Node A without decrementing the monotonically increasing counter
    await _acknowledgeNodeFallEvent();

    // Return to idle after a brief feedback delay
    _idleResetTimer?.cancel();
    _idleResetTimer = Timer(const Duration(milliseconds: 1500), () {
      if (_state == FallDetectionState.canceled) {
        _state = FallDetectionState.idle;
        notifyListeners();
      }
    });
  }

  /// Automatically dispatches SOS over LoRa radio when countdown expires
  Future<void> _dispatchAutomaticFallSos() async {
    // Immediately stop alarm audio/vibration before sending
    alarmService.stopAlarm();

    final pos = locationService.currentPosition;
    String locationText;

    if (pos != null &&
        LocationParser.isValidCoordinate(pos.latitude, pos.longitude) &&
        !(pos.latitude == 0.0 && pos.longitude == 0.0)) {
      final latDir = pos.latitude >= 0 ? 'N' : 'S';
      final lngDir = pos.longitude >= 0 ? 'E' : 'W';
      final latStr = '${pos.latitude.abs().toStringAsFixed(5)}$latDir';
      final lngStr = '${pos.longitude.abs().toStringAsFixed(5)}$lngDir';
      if (pos.isStale) {
        locationText = '$latStr, $lngStr (Stale GPS fix)';
      } else {
        final altStr = pos.altitude != 0 ? ' (Alt: ${pos.altitude.toStringAsFixed(0)}m)' : '';
        locationText = '$latStr, $lngStr$altStr';
      }
    } else {
      locationText = 'Unavailable / Satellite fix pending';
    }

    final payload =
        'SOS: FALL DETECTED / POSSIBLE UNCONSCIOUSNESS. Immediate assistance required. Location: $locationText.';
    _dispatchedPayload = payload;

    final success = await nodeClient.sendMessage(payload, type: MessageType.sos);
    _lastDispatchSuccess = success;
    _state = FallDetectionState.dispatched;
    notifyListeners();

    // Acknowledge latch on node
    _acknowledgeNodeFallEvent();
  }

  Future<void> _acknowledgeNodeFallEvent() async {
    try {
      final url = '${nodeClient.baseUrl}/api/fall?clear=1';
      await _httpClient
          .get(Uri.parse(url))
          .timeout(const Duration(milliseconds: 2000));
    } catch (_) {
      // Non-blocking acknowledgement failure does not affect local state
    }
  }

  void dismissDispatchedDialog() {
    if (_state == FallDetectionState.dispatched) {
      _state = FallDetectionState.idle;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _idleResetTimer?.cancel();
    alarmService.stopAlarm();
    nodeClient.removeListener(_onNodeStatusChanged);
    super.dispose();
  }
}
