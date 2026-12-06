import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:safez_app/core/models/lora_message.dart';
import 'package:safez_app/core/network/node_client.dart';
import 'package:safez_app/core/services/location_service.dart';
import 'package:safez_app/core/utils/location_parser.dart';
import 'package:safez_app/core/widgets/sos_concentric_button.dart';
import 'package:safez_app/features/chat/chat_screen.dart';
import 'package:safez_app/features/home/home_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Home Screen SOS GPS Coordinate & Reliability Tests', () {
    testWidgets('Home screen SOS transmits real coordinates from LocationService (Coimbatore, India)',
        (tester) async {
      String? transmittedPayload;
      MessageType? transmittedType;

      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/send') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          transmittedPayload = body['text'] as String?;
          if (body['type'] == 'sos') transmittedType = MessageType.sos;
          return http.Response(
            jsonEncode({'success': true, 'msgId': 501, 'status': 'SENT'}),
            200,
            headers: {'content-type': 'application/json'},
          );
        } else if (request.url.path == '/api/status') {
          return http.Response(
            jsonEncode({
              'nodeId': 1,
              'nodeName': 'Node A',
              'ssid': 'LoRa_CHAT_A',
              'loraReady': true,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        } else if (request.url.path == '/api/messages') {
          return http.Response('[]', 200, headers: {'content-type': 'application/json'});
        }
        return http.Response('Not Found', 404);
      });

      final nodeClient = NodeClient(
        initialPrefix: 'A',
        httpClient: mockClient,
        autoStartPolling: false,
        includeDemoData: false,
      );

      final locService = LocationService(autoStart: false);
      // Mock Coimbatore, India coordinates (same as user's testing)
      const testLat = 11.07356;
      const testLng = 77.06785;
      const testAlt = 425.0;
      locService.updatePositionForTesting(
        latitude: testLat,
        longitude: testLng,
        altitude: testAlt,
      );

      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<NodeClient>.value(value: nodeClient),
            ChangeNotifierProvider<LocationService>.value(value: locService),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: HomeScreen(
                onNavigateToChat: () {},
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // Trigger SOS via 3-second hold on concentric SOS button
      final sosFinder = find.byType(SosConcentricButton);
      expect(sosFinder, findsOneWidget);

      final gesture = await tester.startGesture(tester.getCenter(sosFinder));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 3100)); // Advance through full 3000ms animation
      await gesture.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // 1. Verify a message was sent over LoRa
      expect(transmittedPayload, isNotNull);
      expect(transmittedType, equals(MessageType.sos));

      // 2. CRITICAL: Verify California mock coordinates are NOT sent
      expect(transmittedPayload, isNot(contains('34.2148')));
      expect(transmittedPayload, isNot(contains('118.1729')));

      // 3. Verify real coordinates (Coimbatore) are in payload
      expect(transmittedPayload, contains('11.07356N, 77.06785E (Alt: 425m)'));

      // 4. Verify recipient parses exact coordinates
      final parsed = LocationParser.extractLocation(transmittedPayload!);
      expect(parsed, isNotNull);
      expect(parsed!.isValid, isTrue);
      expect(parsed.latitude, closeTo(testLat, 0.00001));
      expect(parsed.longitude, closeTo(testLng, 0.00001));
      expect(parsed.altitude, equals(testAlt));

      nodeClient.dispose();
      locService.dispose();
    });

    testWidgets('Home SOS coordinates match working in-app GPS sharing feature',
        (tester) async {
      String? chatSharedPayload;
      String? sosPayload;

      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/send') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final type = body['type'] as String?;
          if (type == 'location') {
            chatSharedPayload = body['text'] as String?;
          } else if (type == 'sos') {
            sosPayload = body['text'] as String?;
          }
          return http.Response(
            jsonEncode({'success': true, 'msgId': 502, 'status': 'SENT'}),
            200,
            headers: {'content-type': 'application/json'},
          );
        } else if (request.url.path == '/api/status') {
          return http.Response(
            jsonEncode({'nodeId': 1, 'nodeName': 'Node A', 'ssid': 'LoRa_CHAT_A', 'loraReady': true}),
            200,
            headers: {'content-type': 'application/json'},
          );
        } else if (request.url.path == '/api/messages') {
          return http.Response('[]', 200, headers: {'content-type': 'application/json'});
        }
        return http.Response('Not Found', 404);
      });

      final nodeClient = NodeClient(
        initialPrefix: 'A',
        httpClient: mockClient,
        autoStartPolling: false,
        includeDemoData: false,
      );

      final locService = LocationService(autoStart: false);
      const testLat = 11.07356;
      const testLng = 77.06785;
      const testAlt = 425.0;
      locService.updatePositionForTesting(
        latitude: testLat,
        longitude: testLng,
        altitude: testAlt,
      );

      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      // 1. Share location from ChatScreen
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<NodeClient>.value(value: nodeClient),
            ChangeNotifierProvider<LocationService>.value(value: locService),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: ChatScreen(onNavigateToMap: () {}),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // Tap GPS Share button in chat bar (my_location icon)
      final shareGpsFinder = find.byIcon(Icons.my_location_rounded);
      expect(shareGpsFinder, findsOneWidget);
      await tester.tap(shareGpsFinder);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(chatSharedPayload, isNotNull);
      final chatLoc = LocationParser.extractLocation(chatSharedPayload!);
      expect(chatLoc, isNotNull);

      // 2. Dispatch SOS from HomeScreen with same location service
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<NodeClient>.value(value: nodeClient),
            ChangeNotifierProvider<LocationService>.value(value: locService),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: HomeScreen(onNavigateToChat: () {}),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      final sosFinder = find.byType(SosConcentricButton);
      final gesture = await tester.startGesture(tester.getCenter(sosFinder));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 3100));
      await gesture.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(sosPayload, isNotNull);
      final sosLoc = LocationParser.extractLocation(sosPayload!);
      expect(sosLoc, isNotNull);

      // 3. Coordinate comparison: SOS MUST match in-app GPS sharing
      expect(sosLoc!.latitude, equals(chatLoc!.latitude));
      expect(sosLoc.longitude, equals(chatLoc.longitude));
      expect(sosLoc.latitude, closeTo(testLat, 0.00001));
      expect(sosLoc.longitude, closeTo(testLng, 0.00001));

      nodeClient.dispose();
      locService.dispose();
    });

    testWidgets('Preserves signs and order for Southern/Western hemisphere coordinates',
        (tester) async {
      String? transmittedPayload;

      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/send') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          transmittedPayload = body['text'] as String?;
          return http.Response(
            jsonEncode({'success': true, 'msgId': 503, 'status': 'SENT'}),
            200,
            headers: {'content-type': 'application/json'},
          );
        } else if (request.url.path == '/api/status') {
          return http.Response(
            jsonEncode({'nodeId': 1, 'nodeName': 'Node A', 'ssid': 'LoRa_CHAT_A', 'loraReady': true}),
            200,
            headers: {'content-type': 'application/json'},
          );
        } else if (request.url.path == '/api/messages') {
          return http.Response('[]', 200, headers: {'content-type': 'application/json'});
        }
        return http.Response('Not Found', 404);
      });

      final nodeClient = NodeClient(
        initialPrefix: 'A',
        httpClient: mockClient,
        autoStartPolling: false,
        includeDemoData: false,
      );

      final locService = LocationService(autoStart: false);
      // South America coordinates (negative lat = S, negative lng = W)
      const southLat = -22.90684;
      const westLng = -43.17291;
      const altitude = 15.0;

      locService.updatePositionForTesting(
        latitude: southLat,
        longitude: westLng,
        altitude: altitude,
      );

      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<NodeClient>.value(value: nodeClient),
            ChangeNotifierProvider<LocationService>.value(value: locService),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: HomeScreen(onNavigateToChat: () {}),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      final sosFinder = find.byType(SosConcentricButton);
      final gesture = await tester.startGesture(tester.getCenter(sosFinder));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 3100));
      await gesture.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(transmittedPayload, contains('22.90684S, 43.17291W (Alt: 15m)'));

      final parsed = LocationParser.extractLocation(transmittedPayload!);
      expect(parsed, isNotNull);
      expect(parsed!.latitude, closeTo(southLat, 0.00001));
      expect(parsed.longitude, closeTo(westLng, 0.00001));

      nodeClient.dispose();
      locService.dispose();
    });

    testWidgets('Aborts transmission and shows clear error if GPS fix is unavailable',
        (tester) async {
      int sendCallCount = 0;

      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/send') {
          sendCallCount++;
          return http.Response(
            jsonEncode({'success': true, 'msgId': 504}),
            200,
            headers: {'content-type': 'application/json'},
          );
        } else if (request.url.path == '/api/status') {
          return http.Response(
            jsonEncode({'nodeId': 1, 'nodeName': 'Node A', 'ssid': 'LoRa_CHAT_A', 'loraReady': true}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('[]', 200, headers: {'content-type': 'application/json'});
      });

      final nodeClient = NodeClient(
        initialPrefix: 'A',
        httpClient: mockClient,
        autoStartPolling: false,
        includeDemoData: false,
      );

      final locService = LocationService(autoStart: false);
      locService.setMockStatusForTesting(
        status: GpsFixStatus.serviceDisabled,
        errorMessage: 'Location services disabled on device',
      );
      // Simulate refresh returning null (no fix)
      locService.mockRefreshHandler = () async => null;

      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider<NodeClient>.value(value: nodeClient),
            ChangeNotifierProvider<LocationService>.value(value: locService),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: HomeScreen(onNavigateToChat: () {}),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      final sosFinder = find.byType(SosConcentricButton);
      final gesture = await tester.startGesture(tester.getCenter(sosFinder));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 3100));
      await gesture.up();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // Ensure NO message was transmitted over LoRa
      expect(sendCallCount, equals(0));

      // Verify clear user-facing error SnackBar is displayed
      expect(find.text('🚨 SOS ABORTED: NO GPS LOCK'), findsOneWidget);
      expect(find.textContaining('Location services disabled on device'), findsOneWidget);

      nodeClient.dispose();
      locService.dispose();
    });
  });
}
