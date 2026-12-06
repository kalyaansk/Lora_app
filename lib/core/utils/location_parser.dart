import 'dart:math' as math;
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// Represents parsed geographic location data with validation.
class ParsedLocation {
  final double latitude;
  final double longitude;
  final double? altitude;
  final bool isValid;
  final String? rawText;
  final String? parseError;

  const ParsedLocation({
    required this.latitude,
    required this.longitude,
    this.altitude,
    this.isValid = true,
    this.rawText,
    this.parseError,
  });

  const ParsedLocation.invalid({
    required String this.rawText,
    required String this.parseError,
  })  : latitude = 0.0,
        longitude = 0.0,
        altitude = null,
        isValid = false;

  /// Returns clean human-readable coordinate string, e.g. `34.21480° N, 118.17290° W`
  String toReadableString() {
    if (!isValid) return 'Invalid Coordinates';
    final latCard = latitude >= 0 ? 'N' : 'S';
    final lngCard = longitude >= 0 ? 'E' : 'W';
    final latAbs = latitude.abs().toStringAsFixed(5);
    final lngAbs = longitude.abs().toStringAsFixed(5);
    final altStr = altitude != null ? ' (Alt: ${altitude!.toStringAsFixed(0)}m)' : '';
    return '$latAbs° $latCard, $lngAbs° $lngCard$altStr';
  }

  /// Returns standard comma-separated decimal string, e.g. `34.214800, -118.172900`
  String toDecimalString() {
    if (!isValid) return 'N/A';
    return '${latitude.toStringAsFixed(6)}, ${longitude.toStringAsFixed(6)}';
  }

  /// Calculates geodesic distance in meters using Haversine formula
  double distanceToMeters(double targetLat, double targetLng) {
    return LocationParser.calculateDistanceMeters(latitude, longitude, targetLat, targetLng);
  }

  /// Calculates compass bearing in degrees [0, 360)
  double bearingToDegrees(double targetLat, double targetLng) {
    return LocationParser.calculateBearingDegrees(latitude, longitude, targetLat, targetLng);
  }
}

class LocationParser {
  // Regex to extract altitude: "Alt: 1842m" or "1842 m" or "1842m ASL"
  static final RegExp _altRegex = RegExp(r'(?:Alt|alt|Elevation|ASL)[:\s]+([0-9]+(?:\.[0-9]+)?)\s*m?', caseSensitive: false);

  // Regex for Cardinal coordinates: e.g. 34.2148N, 118.1729W or 34.2148 N, 118.1729 W
  static final RegExp _cardinalRegex = RegExp(
    r'([0-9]{1,2}(?:\.[0-9]+)?)\s*°?\s*([NSns])\s*[,;\s]+\s*([0-9]{1,3}(?:\.[0-9]+)?)\s*°?\s*([EWew])',
  );

  // Regex for Signed decimal coordinates: e.g. 34.2148, -118.1729 or LOC: 34.2148, -118.1729
  static final RegExp _signedDecimalRegex = RegExp(
    r'(?:^|[^\d.+-])([-+]?[0-9]+(?:\.[0-9]+)?)\s*[,;\s]+\s*([-+]?[0-9]+(?:\.[0-9]+)?)(?:$|[^\d.+-])',
  );

  /// Validates whether latitude and longitude are within standard physical ranges
  static bool isValidCoordinate(double lat, double lng) {
    if (lat.isNaN || lng.isNaN) return false;
    return lat >= -90.0 && lat <= 90.0 && lng >= -180.0 && lng <= 180.0;
  }

  /// Robustly extracts geographic coordinates from any text payload
  static ParsedLocation? extractLocation(String text) {
    final clean = text.trim();
    if (clean.isEmpty) return null;

    double? parsedAlt;
    final altMatch = _altRegex.firstMatch(clean);
    if (altMatch != null) {
      parsedAlt = double.tryParse(altMatch.group(1) ?? '');
    }

    // 1. Try Cardinal notation first: e.g. "34.2148N, 118.1729W"
    final cardMatch = _cardinalRegex.firstMatch(clean);
    if (cardMatch != null) {
      final latVal = double.tryParse(cardMatch.group(1) ?? '');
      final latDir = (cardMatch.group(2) ?? 'N').toUpperCase();
      final lngVal = double.tryParse(cardMatch.group(3) ?? '');
      final lngDir = (cardMatch.group(4) ?? 'E').toUpperCase();

      if (latVal != null && lngVal != null) {
        final double finalLat = latDir == 'S' ? -latVal : latVal;
        final double finalLng = lngDir == 'W' ? -lngVal : lngVal;

        if (isValidCoordinate(finalLat, finalLng)) {
          return ParsedLocation(
            latitude: finalLat,
            longitude: finalLng,
            altitude: parsedAlt,
            isValid: true,
            rawText: clean,
          );
        } else {
          return ParsedLocation.invalid(
            rawText: clean,
            parseError: 'Coordinates out of physical range: $finalLat, $finalLng',
          );
        }
      }
    }

    // 2. Try signed decimal notation: e.g. "34.2148, -118.1729" or "LOC: 34.2148, -118.1729"
    final matches = _signedDecimalRegex.allMatches(clean);
    for (final m in matches) {
      final latVal = double.tryParse(m.group(1) ?? '');
      final lngVal = double.tryParse(m.group(2) ?? '');

      if (latVal != null && lngVal != null) {
        final hasLocPrefix = clean.toUpperCase().contains('LOC') ||
            clean.toUpperCase().contains('BEACON') ||
            clean.toUpperCase().contains('GPS') ||
            clean.toUpperCase().contains('SOS') ||
            clean.contains('@');

        final hasDecimals = (m.group(1)?.contains('.') ?? false) && (m.group(2)?.contains('.') ?? false);

        if (hasLocPrefix || hasDecimals) {
          if (isValidCoordinate(latVal, lngVal)) {
            return ParsedLocation(
              latitude: latVal,
              longitude: lngVal,
              altitude: parsedAlt,
              isValid: true,
              rawText: clean,
            );
          } else if (hasLocPrefix) {
            return ParsedLocation.invalid(
              rawText: clean,
              parseError: 'Coordinates out of physical range: $latVal, $lngVal',
            );
          }
        }
      }
    }

    return null;
  }

  /// Calculates geodesic distance between two points in meters using Haversine formula
  static double calculateDistanceMeters(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const double earthRadiusMeters = 6371000.0;
    final dLat = _degToRad(lat2 - lat1);
    final dLon = _degToRad(lon2 - lon1);

    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_degToRad(lat1)) *
            math.cos(_degToRad(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);

    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadiusMeters * c;
  }

  /// Formats meters into human readable distance string (e.g. "450 m" or "4.6 km")
  static String formatDistance(double meters) {
    if (meters < 1000) {
      return '${meters.toStringAsFixed(0)} m';
    } else {
      return '${(meters / 1000.0).toStringAsFixed(1)} km';
    }
  }

  /// Calculates compass initial bearing from point 1 to point 2 in degrees [0, 360)
  static double calculateBearingDegrees(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    final dLon = _degToRad(lon2 - lon1);
    final y = math.sin(dLon) * math.cos(_degToRad(lat2));
    final x = math.cos(_degToRad(lat1)) * math.sin(_degToRad(lat2)) -
        math.sin(_degToRad(lat1)) * math.cos(_degToRad(lat2)) * math.cos(dLon);

    final initialBearingRad = math.atan2(y, x);
    final bearingDeg = (initialBearingRad * 180.0 / math.pi + 360.0) % 360.0;
    return bearingDeg;
  }

  /// Formats bearing in degrees into readable compass string (e.g. "042° NE")
  static String formatBearing(double bearingDeg) {
    const directions = ['N', 'NNE', 'NE', 'ENE', 'E', 'ESE', 'SE', 'SSE', 'S', 'SSW', 'SW', 'WSW', 'W', 'WNW', 'NW', 'NNW'];
    final index = ((bearingDeg + 11.25) / 22.5).floor() % 16;
    final dirStr = directions[index];
    final degFormatted = bearingDeg.toStringAsFixed(0).padLeft(3, '0');
    return '$degFormatted° $dirStr';
  }

  static double _degToRad(double deg) => deg * (math.pi / 180.0);

  /// Launches external mapping applications using standard geo URI or Google Maps fallback.
  /// Works without requiring any Google Maps SDK API key.
  static Future<bool> openExternalMaps(
    double lat,
    double lng, {
    String? label,
  }) async {
    final encodedLabel = Uri.encodeComponent(label ?? 'SafeZ Off-Grid Waypoint');
    
    // 1. Android/iOS standard geo URI scheme
    final geoUri = Uri.parse('geo:$lat,$lng?q=$lat,$lng($encodedLabel)');
    
    // 2. Universal HTTPS Google Maps fallback
    final webUri = Uri.parse('https://www.google.com/maps/search/?api=1&query=$lat,$lng');

    try {
      if (await canLaunchUrl(geoUri)) {
        return await launchUrl(geoUri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {}

    try {
      if (await canLaunchUrl(webUri)) {
        return await launchUrl(webUri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {}

    return false;
  }

  /// Copies coordinates to system clipboard
  static Future<void> copyCoordinates(double lat, double lng) async {
    await Clipboard.setData(
      ClipboardData(text: '${lat.toStringAsFixed(6)}, ${lng.toStringAsFixed(6)}'),
    );
  }
}
