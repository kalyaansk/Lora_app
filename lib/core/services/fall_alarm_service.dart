import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../models/fall_settings_model.dart';

/// Service responsible for managing high-priority auditory and haptic alarm feedback
/// during an emergency fall countdown.
class FallAlarmService extends ChangeNotifier {
  static const MethodChannel _platformChannel = MethodChannel('safez/alarm');

  Timer? _alarmTimer;
  bool _isPlaying = false;
  int _tickCount = 0;

  bool get isPlaying => _isPlaying;
  int get pulseCount => _tickCount;

  /// Starts repeating alarm sound and vibration patterns according to the selected sound type.
  void startAlarm({
    AlarmSoundType soundType = AlarmSoundType.siren,
    bool vibration = true,
  }) {
    stopAlarm(); // Ensure any existing alarm cycle is terminated cleanly
    _isPlaying = true;
    _tickCount = 0;
    notifyListeners();

    // 1. Invoke native Android audio stream & hardware vibration
    _invokeNativeStart(soundType, vibration);

    // 2. Determine cadence based on sound type for fallback / UI state
    final intervalMs = _getIntervalMs(soundType);

    // Immediate first pulse
    _triggerPulse(soundType, vibration);

    _alarmTimer = Timer.periodic(Duration(milliseconds: intervalMs), (_) {
      _tickCount++;
      _triggerPulse(soundType, vibration);
    });
  }

  void _invokeNativeStart(AlarmSoundType soundType, bool vibration) {
    _platformChannel.invokeMethod('startAlarm', {
      'soundType': soundType.name,
      'vibration': vibration,
    }).catchError((_) {
      // Safely ignore missing channel in headless tests or non-Android environments
    });
  }

  void _invokeNativeStop() {
    _platformChannel.invokeMethod('stopAlarm').catchError((_) {});
  }

  int _getIntervalMs(AlarmSoundType type) {
    switch (type) {
      case AlarmSoundType.siren:
        return 450; // Fast urgent sweep
      case AlarmSoundType.pulse:
        return 750; // Steady warning pulse
      case AlarmSoundType.staccato:
        return 280; // High-frequency rapid beeps
    }
  }

  void _triggerPulse(AlarmSoundType type, bool vibration) {
    if (!_isPlaying) return;

    // Trigger audible alert tone via platform sound services (fallback)
    try {
      SystemSound.play(SystemSoundType.alert);
    } catch (_) {}

    // Trigger tactile haptics if enabled (fallback)
    if (vibration) {
      try {
        if (type == AlarmSoundType.staccato) {
          HapticFeedback.heavyImpact();
        } else {
          HapticFeedback.vibrate();
        }
      } catch (_) {}
    }
  }

  /// Stops both alarm audio and vibration immediately.
  void stopAlarm() {
    if (_alarmTimer != null || _isPlaying) {
      _alarmTimer?.cancel();
      _alarmTimer = null;
      _isPlaying = false;
      _tickCount = 0;
      _invokeNativeStop();
      notifyListeners();
    }
  }

  /// Plays a short 2-second preview of the chosen alarm style for the Settings screen.
  void previewAlarm({
    AlarmSoundType soundType = AlarmSoundType.siren,
    bool vibration = true,
  }) {
    startAlarm(soundType: soundType, vibration: vibration);
    Timer(const Duration(milliseconds: 2000), () {
      stopAlarm();
    });
  }

  @override
  void dispose() {
    stopAlarm();
    super.dispose();
  }
}
