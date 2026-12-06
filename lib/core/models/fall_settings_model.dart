enum AlarmSoundType { siren, pulse, staccato }

class FallSettings {
  final bool isEnabled;
  final int countdownSeconds; // 15, 30, or 60
  final AlarmSoundType soundType;
  final bool vibrationEnabled;

  const FallSettings({
    this.isEnabled = true,
    this.countdownSeconds = 30,
    this.soundType = AlarmSoundType.siren,
    this.vibrationEnabled = true,
  });

  FallSettings copyWith({
    bool? isEnabled,
    int? countdownSeconds,
    AlarmSoundType? soundType,
    bool? vibrationEnabled,
  }) {
    return FallSettings(
      isEnabled: isEnabled ?? this.isEnabled,
      countdownSeconds: countdownSeconds ?? this.countdownSeconds,
      soundType: soundType ?? this.soundType,
      vibrationEnabled: vibrationEnabled ?? this.vibrationEnabled,
    );
  }

  static String soundTypeName(AlarmSoundType type) {
    switch (type) {
      case AlarmSoundType.siren:
        return 'Urgent Siren';
      case AlarmSoundType.pulse:
        return 'Pulsed Warning';
      case AlarmSoundType.staccato:
        return 'Staccato Beep';
    }
  }
}
