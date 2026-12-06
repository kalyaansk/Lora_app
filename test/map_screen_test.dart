import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:safez_app/core/network/node_client.dart';
import 'package:safez_app/core/services/location_service.dart';
import 'package:safez_app/features/map/map_screen.dart';

void main() {
  group('MapScreen Widget & Interactive Feature Tests', () {
    testWidgets('Renders Hardware GPS status, map, and controls', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final client = NodeClient(autoStartPolling: false, includeDemoData: true);
      final locService = LocationService(autoStart: false);

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<NodeClient>.value(value: client),
            ChangeNotifierProvider<LocationService>.value(value: locService),
          ],
          child: const MaterialApp(
            home: MapScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Verify header elements
      expect(find.text('Offline Map & Vectors'), findsOneWidget);
      expect(find.text('HARDWARE GPS POSITION'), findsOneWidget);

      // Verify controls
      expect(find.byIcon(Icons.my_location_rounded), findsOneWidget);
      expect(find.byIcon(Icons.add_rounded), findsOneWidget);
      expect(find.byIcon(Icons.remove_rounded), findsOneWidget);

      // Scroll to make sure broadcast button is visible
      await tester.scrollUntilVisible(
        find.text('Broadcast Real GPS Over LoRa'),
        300,
      );
      expect(find.text('Broadcast Real GPS Over LoRa'), findsOneWidget);
    });

    testWidgets('Focuses on target location and shows detail card when passed from Chat', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final client = NodeClient(autoStartPolling: false, includeDemoData: true);
      final locService = LocationService(autoStart: false);

      // Simulate Chat clicking "Open in Map"
      client.focusLocationOnMap(
        latitude: 34.2148,
        longitude: -118.1729,
        altitude: 1840,
        label: 'Node B Distress Beacon',
        sender: 'B',
        rssi: -72,
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<NodeClient>.value(value: client),
            ChangeNotifierProvider<LocationService>.value(value: locService),
          ],
          child: const MaterialApp(
            home: MapScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Scroll to marker details card if needed
      await tester.scrollUntilVisible(
        find.text('Node B Distress Beacon'),
        300,
      );

      // Verify that the marker details card opened
      expect(find.text('Node B Distress Beacon'), findsOneWidget);
      expect(find.text('Google Maps'), findsOneWidget);
      expect(find.text('Copy'), findsOneWidget);
    });
  });
}
