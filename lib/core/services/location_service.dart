import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

enum GpsFixStatus {
  unknown,
  serviceDisabled,
  permissionDenied,
  permissionDeniedForever,
  acquiring,
  locked,
  stale,
}

class GpsPosition {
  final double latitude;
  final double longitude;
  final double altitude;
  final double accuracy;
  final double? heading;
  final double? speed;
  final DateTime timestamp;

  const GpsPosition({
    required this.latitude,
    required this.longitude,
    required this.altitude,
    required this.accuracy,
    this.heading,
    this.speed,
    required this.timestamp,
  });

  bool get isStale => DateTime.now().difference(timestamp).inSeconds > 120;
}

class LocationService extends ChangeNotifier {
  GpsFixStatus _status = GpsFixStatus.unknown;
  GpsPosition? _currentPosition;
  String? _errorMessage;
  StreamSubscription<Position>? _positionSubscription;
  bool _isDisposed = false;

  /// Optional test hook to mock [refreshCurrentPosition]
  @visibleForTesting
  Future<GpsPosition?> Function()? mockRefreshHandler;

  GpsFixStatus get status => _status;
  GpsPosition? get currentPosition => _currentPosition;
  String? get errorMessage => _errorMessage;
  bool get hasValidFix => _status == GpsFixStatus.locked && _currentPosition != null;

  @visibleForTesting
  void updatePositionForTesting({
    required double latitude,
    required double longitude,
    double altitude = 0.0,
    double accuracy = 1.0,
    GpsFixStatus status = GpsFixStatus.locked,
  }) {
    _currentPosition = GpsPosition(
      latitude: latitude,
      longitude: longitude,
      altitude: altitude,
      accuracy: accuracy,
      timestamp: DateTime.now(),
    );
    _status = status;
    notifyListeners();
  }

  @visibleForTesting
  void setMockStatusForTesting({
    required GpsFixStatus status,
    String? errorMessage,
  }) {
    _status = status;
    _errorMessage = errorMessage;
    if (status != GpsFixStatus.locked) {
      _currentPosition = null;
    }
    notifyListeners();
  }

  LocationService({bool autoStart = true}) {
    if (autoStart) {
      init();
    }
  }

  Future<void> init() async {
    await checkAndRequestPermissions();
    if (_status == GpsFixStatus.acquiring || _status == GpsFixStatus.locked) {
      startListening();
    }
  }

  Future<bool> checkAndRequestPermissions() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        _status = GpsFixStatus.serviceDisabled;
        _errorMessage = 'Location services disabled on device';
        notifyListeners();
        return false;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          _status = GpsFixStatus.permissionDenied;
          _errorMessage = 'Location permission denied by user';
          notifyListeners();
          return false;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        _status = GpsFixStatus.permissionDeniedForever;
        _errorMessage = 'Location permissions permanently denied. Enable in Settings.';
        notifyListeners();
        return false;
      }

      _status = GpsFixStatus.acquiring;
      _errorMessage = null;
      notifyListeners();

      // Attempt to get last known or immediate position
      try {
        final lastKnown = await Geolocator.getLastKnownPosition();
        if (lastKnown != null && !_isDisposed) {
          _currentPosition = GpsPosition(
            latitude: lastKnown.latitude,
            longitude: lastKnown.longitude,
            altitude: lastKnown.altitude,
            accuracy: lastKnown.accuracy,
            heading: lastKnown.heading,
            speed: lastKnown.speed,
            timestamp: lastKnown.timestamp,
          );
          _status = _currentPosition!.isStale ? GpsFixStatus.stale : GpsFixStatus.locked;
          notifyListeners();
        }
      } catch (_) {}

      return true;
    } catch (e) {
      _status = GpsFixStatus.unknown;
      _errorMessage = 'Failed to query GPS hardware: $e';
      notifyListeners();
      return false;
    }
  }

  void startListening() {
    _positionSubscription?.cancel();
    const locationSettings = LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 2, // notify every 2 meters
    );

    try {
      _positionSubscription = Geolocator.getPositionStream(
        locationSettings: locationSettings,
      ).listen(
        (Position pos) {
          if (_isDisposed) return;
          _currentPosition = GpsPosition(
            latitude: pos.latitude,
            longitude: pos.longitude,
            altitude: pos.altitude,
            accuracy: pos.accuracy,
            heading: pos.heading,
            speed: pos.speed,
            timestamp: pos.timestamp,
          );
          _status = GpsFixStatus.locked;
          _errorMessage = null;
          notifyListeners();
        },
        onError: (err) {
          if (_isDisposed) return;
          _status = GpsFixStatus.stale;
          _errorMessage = 'GPS Stream Error: $err';
          notifyListeners();
        },
      );
    } catch (e) {
      _errorMessage = 'Cannot start GPS stream: $e';
      notifyListeners();
    }
  }

  Future<GpsPosition?> refreshCurrentPosition() async {
    if (mockRefreshHandler != null) {
      final res = await mockRefreshHandler!();
      _currentPosition = res;
      _status = res != null ? GpsFixStatus.locked : GpsFixStatus.unknown;
      notifyListeners();
      return _currentPosition;
    }

    final hasPerm = await checkAndRequestPermissions();
    if (!hasPerm) return null;

    try {
      _status = GpsFixStatus.acquiring;
      notifyListeners();

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.best,
          timeLimit: Duration(seconds: 10),
        ),
      );

      _currentPosition = GpsPosition(
        latitude: pos.latitude,
        longitude: pos.longitude,
        altitude: pos.altitude,
        accuracy: pos.accuracy,
        heading: pos.heading,
        speed: pos.speed,
        timestamp: pos.timestamp,
      );
      _status = GpsFixStatus.locked;
      _errorMessage = null;
      notifyListeners();
      return _currentPosition;
    } catch (e) {
      if (_currentPosition != null) {
        _status = GpsFixStatus.stale;
      }
      _errorMessage = 'Timeout acquiring GPS lock: $e';
      notifyListeners();
      return _currentPosition;
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    _positionSubscription?.cancel();
    super.dispose();
  }
}
