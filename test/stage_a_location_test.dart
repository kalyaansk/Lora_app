import 'package:flutter_test/flutter_test.dart';
import 'package:safez_app/core/models/lora_message.dart';
import 'package:safez_app/core/network/node_client.dart';
import 'package:safez_app/core/utils/location_parser.dart';

void main() {
  group('Stage A: Location Parser & Validation Tests', () {
    test('Extracts signed decimal coordinates and altitude', () {
      const text = 'LOC: 34.21480, -118.17290 (Alt: 1840m)';
      final loc = LocationParser.extractLocation(text);
      expect(loc, isNotNull);
      expect(loc!.isValid, isTrue);
      expect(loc.latitude, closeTo(34.21480, 0.00001));
      expect(loc.longitude, closeTo(-118.17290, 0.00001));
      expect(loc.altitude, equals(1840.0));
      expect(loc.toReadableString(), contains('34.21480° N, 118.17290° W (Alt: 1840m)'));
    });

    test('Extracts cardinal coordinates from SOS broadcast payload', () {
      const text = 'SOS BROADCAST: [Medical Emergency] @ 34.2148N, 118.1729W (Alt: 1842m). Immediate assistance requested!';
      final loc = LocationParser.extractLocation(text);
      expect(loc, isNotNull);
      expect(loc!.isValid, isTrue);
      expect(loc.latitude, closeTo(34.2148, 0.0001));
      expect(loc.longitude, closeTo(-118.1729, 0.0001));
      expect(loc.altitude, equals(1842.0));
    });

    test('Rejects invalid coordinates out of physical latitude/longitude range', () {
      const invalidLat = 'LOC: 125.0, -118.1729'; // Lat > 90
      final loc = LocationParser.extractLocation(invalidLat);
      // Must either return null or invalid
      expect(loc == null || !loc.isValid, isTrue);
    });

    test('Calculates distance and compass bearing accurately', () {
      // Points ~111km apart along latitude
      const lat1 = 0.0;
      const lon1 = 0.0;
      const lat2 = 1.0;
      const lon2 = 0.0;

      final dist = LocationParser.calculateDistanceMeters(lat1, lon1, lat2, lon2);
      expect(dist, closeTo(111195, 500)); // ~111.19 km
      expect(LocationParser.formatDistance(dist), equals('111.2 km'));

      final bearing = LocationParser.calculateBearingDegrees(lat1, lon1, lat2, lon2);
      expect(bearing, closeTo(0.0, 0.5)); // Heading North
      expect(LocationParser.formatBearing(bearing), equals('000° N'));
    });

    test('Auto-populates coordinates in LoraMessage from raw text', () {
      final msg = LoraMessage.fromJson({
        'id': 101,
        'sender': 'B',
        'text': 'BEACON: 34.2148, -118.1729, Alt: 1842m',
        'type': 'location',
        'timestamp': DateTime.now().millisecondsSinceEpoch,
        'delivered': true,
      }, 'A');

      expect(msg.latitude, isNotNull);
      expect(msg.longitude, isNotNull);
      expect(msg.latitude, closeTo(34.2148, 0.0001));
      expect(msg.longitude, closeTo(-118.1729, 0.0001));
      expect(msg.parsedLocation, isNotNull);
      expect(msg.parsedLocation!.isValid, isTrue);
    });

    test('Cross-screen map focus targeting via NodeClient', () {
      final client = NodeClient(autoStartPolling: false, includeDemoData: false);
      expect(client.focusedMapLocation, isNull);

      client.focusLocationOnMap(
        latitude: 34.2148,
        longitude: -118.1729,
        altitude: 1840,
        label: 'Node B',
        sender: 'B',
        rssi: -72,
      );

      expect(client.focusedMapLocation, isNotNull);
      expect(client.focusedMapLocation!.latitude, closeTo(34.2148, 0.0001));
      expect(client.focusedMapSender, equals('B'));
      expect(client.focusedMapRssi, equals(-72));

      client.clearFocusedLocation();
      expect(client.focusedMapLocation, isNull);
      expect(client.focusedMapSender, isNull);
    });
  });
}
