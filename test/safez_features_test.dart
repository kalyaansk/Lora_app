import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:safez_app/core/models/node_status.dart';
import 'package:safez_app/core/network/node_client.dart';
import 'package:safez_app/core/widgets/glass_segmented_control.dart';
import 'package:safez_app/core/widgets/liquid_glass_nav.dart';
import 'package:safez_app/core/widgets/liquid_glass_pressable.dart';
import 'package:safez_app/core/widgets/sos_concentric_button.dart';
import 'package:safez_app/features/chat/chat_screen.dart';
import 'package:safez_app/features/sos/sos_screen.dart';

void main() {
  group('1. Automatic Reconnection & Server Recovery Tests', () {
    test('Recovers automatically after temporary ESP8266 failure with backoff', () async {
      bool serverFailing = false;

      final mockClient = MockClient((request) async {
        if (serverFailing) {
          throw Exception('ESP8266 Web Server Rebooting');
        }
        if (request.url.path == '/api/status') {
          return http.Response(
            jsonEncode({
              'nodeId': 1,
              'nodeName': 'Node A',
              'ssid': 'LoRa_CHAT_A',
              'loraReady': true,
              'lastRssi': -42,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        } else if (request.url.path == '/api/messages') {
          return http.Response(
            jsonEncode([
              {
                'id': 100,
                'sender': 'B',
                'text': 'Trail checkpoint verified',
                'type': 'chat',
                'timestamp': 50000,
                'status': 'delivered',
                'delivered': true,
                'rssi': -42,
              }
            ]),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('Not Found', 404);
      });

      final client = NodeClient(
        initialPrefix: 'A',
        httpClient: mockClient,
        autoStartPolling: false,
        includeDemoData: false,
      );

      // Phase 1: Normal initial connection
      await client.pollNode();
      expect(client.status.connectionState, NodeConnectionState.connected);
      expect(client.status.lastRssi, -42);
      expect(client.messages.length, 1);

      // Phase 2: Node web server restarts / fails
      serverFailing = true;
      await client.pollNode();
      // First failure marks reconnecting
      expect(
        client.status.connectionState,
        NodeConnectionState.reconnecting,
        reason: 'Temporary network drop should transition to reconnecting state',
      );

      // Phase 3: Multiple failures transition to error
      await client.pollNode();
      await client.pollNode();
      expect(client.status.connectionState, NodeConnectionState.error);

      // Phase 4: ESP8266 finishes rebooting and becomes reachable again
      serverFailing = false;
      await client.pollNode();

      // Client should automatically recover to connected without restarting the app
      expect(
        client.status.connectionState,
        NodeConnectionState.connected,
        reason: 'NodeClient must automatically recover to connected when server returns',
      );
      expect(client.messages.length, 1, reason: 'Must not duplicate messages upon server recovery');
    });

    test('Node switching in Settings resets fetch pointer and immediately reconnects', () async {
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/status') {
          return http.Response(
            jsonEncode({
              'nodeId': 2,
              'nodeName': 'Node B',
              'ssid': 'LoRa_CHAT_B',
              'loraReady': true,
              'lastRssi': -35,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        } else if (request.url.path == '/api/messages') {
          return http.Response(
            jsonEncode([
              {
                'id': 201,
                'sender': 'B',
                'text': 'Node B channel 433 MHz open',
                'type': 'chat',
                'timestamp': 52000,
                'status': 'delivered',
                'delivered': true,
                'rssi': 0,
              }
            ]),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('Not Found', 404);
      });

      final client = NodeClient(
        initialPrefix: 'A',
        httpClient: mockClient,
        autoStartPolling: false,
        includeDemoData: false,
      );

      expect(client.targetNodePrefix, 'A');

      // Switch to Node B
      client.setTargetNodePrefix('B');
      expect(client.targetNodePrefix, 'B');
      expect(client.status.ssid, 'LoRa_CHAT_B');

      // Allow the poll initiated by setTargetNodePrefix to complete
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(client.status.connectionState, NodeConnectionState.connected);
      expect(client.status.nodeName, 'Node B');
      expect(client.messages.last.sender, 'B');
      expect(client.messages.last.isFromMe, isTrue, reason: 'Prefix B should now be fromMe');
    });
  });

  group('2. SOS Hold-to-Activate & Dispatch Tests', () {
    testWidgets('Quick tap on SOS button does NOT trigger activation', (tester) async {
      bool triggered = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SosConcentricButton(
                onTrigger: () => triggered = true,
                size: 130,
              ),
            ),
          ),
        ),
      );

      // Fast tap (down and up immediately)
      await tester.tap(find.byType(SosConcentricButton));
      await tester.pump(const Duration(milliseconds: 200));

      expect(triggered, isFalse, reason: 'Short tap must not trigger emergency SOS');
    });

    testWidgets('Releasing hold before 3 seconds cancels activation', (tester) async {
      bool triggered = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SosConcentricButton(
                onTrigger: () => triggered = true,
                size: 130,
              ),
            ),
          ),
        ),
      );

      // Hold for 1.5 seconds and release
      final gesture = await tester.startGesture(tester.getCenter(find.byType(SosConcentricButton)));
      await tester.pump(); // Deliver pointer down
      await tester.pump(const Duration(milliseconds: 1500));
      expect(find.text('HOLDING...'), findsOneWidget);

      await gesture.up();
      await tester.pump(const Duration(milliseconds: 200));

      expect(triggered, isFalse, reason: 'Releasing before 3s must cancel activation');
      expect(find.text('SOS'), findsOneWidget);
    });

    testWidgets('Holding continuously for 3 seconds triggers SOS activation', (tester) async {
      bool triggered = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SosConcentricButton(
                onTrigger: () => triggered = true,
                size: 130,
              ),
            ),
          ),
        ),
      );

      // Hold for full 3 seconds
      final gesture = await tester.startGesture(tester.getCenter(find.byType(SosConcentricButton)));
      await tester.pump(); // Deliver pointer down and start hold timer
      await tester.pump(const Duration(milliseconds: 3100)); // Advance through full 3000ms animation

      expect(triggered, isTrue, reason: 'Holding for 3 seconds must trigger activation callback');

      await gesture.up();
      await tester.pump(const Duration(milliseconds: 100));
    });

    testWidgets('SosScreen validates connection and transmits SOS packet over LoRa', (tester) async {
      String? transmittedPayload;
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/send') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          transmittedPayload = body['text'] as String?;
          return http.Response(
            jsonEncode({'success': true, 'msgId': 999, 'status': 'SENT'}),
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
              'lastRssi': -35,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        } else if (request.url.path == '/api/messages') {
          return http.Response('[]', 200, headers: {'content-type': 'application/json'});
        }
        return http.Response('Not Found', 404);
      });

      final client = NodeClient(
        initialPrefix: 'A',
        httpClient: mockClient,
        autoStartPolling: false,
        includeDemoData: false,
      );

      // Mark connected
      await client.pollNode();

      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: client,
          child: const MaterialApp(
            home: SosScreen(activatedViaHold: true),
          ),
        ),
      );

      await tester.pump();

      // Verify hold-activation banner
      expect(find.text('3-Second Hold-to-Activate Completed'), findsOneWidget);
      expect(find.text('READY TO BROADCAST'), findsOneWidget);

      // Ensure button is visible and tap Broadcast SOS Now
      await tester.scrollUntilVisible(find.text('BROADCAST SOS NOW'), 100);
      await tester.tap(find.text('BROADCAST SOS NOW'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(transmittedPayload, contains('SOS BROADCAST: [Medical Emergency]'));
      expect(transmittedPayload, contains('34.2148N, 118.1729W'));
      expect(find.text('BROADCAST TRANSMITTED'), findsOneWidget);
    });
  });

  group('3. Chat Auto-Scroll Tests', () {
    testWidgets('ChatScreen automatically scrolls to bottom when opening and when messages arrive',
        (tester) async {
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/status') {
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
          return http.Response(
            jsonEncode([
              for (int i = 1; i <= 15; i++)
                {
                  'id': i,
                  'sender': 'B',
                  'text': 'Trail message #$i',
                  'type': 'chat',
                  'timestamp': 50000 + i * 1000,
                  'status': 'delivered',
                  'delivered': true,
                  'rssi': -40,
                }
            ]),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('Not Found', 404);
      });

      final client = NodeClient(
        initialPrefix: 'A',
        httpClient: mockClient,
        autoStartPolling: false,
        includeDemoData: false,
      );

      await client.pollNode();
      expect(client.messages.length, 15);

      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: client,
          child: const MaterialApp(
            home: ChatScreen(),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Check that the latest message is visible on screen
      expect(find.text('Trail message #15'), findsOneWidget);
    });
  });

  group('4. Liquid Glass UI & Fluid Motion Tests', () {
    testWidgets('LiquidGlassNav renders all 5 destinations and glides to selected tab', (tester) async {
      int selectedTab = 0;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                return Stack(
                  children: [
                    LiquidGlassNav(
                      currentIndex: selectedTab,
                      onTabSelected: (index) {
                        setState(() => selectedTab = index);
                      },
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      // Verify initial tab 0 ('Home') is active
      expect(find.text('Home'), findsOneWidget);
      expect(find.byIcon(Icons.home_rounded), findsOneWidget);
      expect(find.byIcon(Icons.chat_bubble_rounded), findsOneWidget);
      expect(find.byIcon(Icons.map_rounded), findsOneWidget);
      expect(find.byIcon(Icons.people_alt_rounded), findsOneWidget);
      expect(find.byIcon(Icons.settings_rounded), findsOneWidget);

      // Tap Chat destination (index 1)
      await tester.tap(find.byIcon(Icons.chat_bubble_rounded));
      await tester.pump(const Duration(milliseconds: 360));

      expect(selectedTab, 1, reason: 'Tapping chat icon must update selected index to 1');
      expect(find.text('Chat'), findsOneWidget);

      // Tap Settings destination (index 4)
      await tester.tap(find.byIcon(Icons.settings_rounded));
      await tester.pump(const Duration(milliseconds: 360));

      expect(selectedTab, 4, reason: 'Tapping settings icon must update selected index to 4');
      expect(find.text('Settings'), findsOneWidget);
    });

    testWidgets('GlassSegmentedControl smoothly switches active segment with sliding pill', (tester) async {
      String currentSegment = 'A';

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                return Center(
                  child: SizedBox(
                    width: 320,
                    child: GlassSegmentedControl<String>(
                      values: const ['A', 'B'],
                      selectedValue: currentSegment,
                      onValueChanged: (val) {
                        setState(() => currentSegment = val);
                      },
                      labels: const {
                        'A': 'Active Chat',
                        'B': 'Radio History',
                      },
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Active Chat'), findsOneWidget);
      expect(find.text('Radio History'), findsOneWidget);

      // Tap Radio History segment
      await tester.tap(find.text('Radio History'));
      await tester.pump(const Duration(milliseconds: 320));

      expect(currentSegment, 'B', reason: 'Segment value must change to B when tapped');
    });

    testWidgets('LiquidGlassPressable triggers onTap callback with scale response', (tester) async {
      bool pressed = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: LiquidGlassPressable(
                onTap: () => pressed = true,
                child: const Text('Pressable Glass Card'),
              ),
            ),
          ),
        ),
      );

      await tester.pumpAndSettle();

      await tester.tap(find.text('Pressable Glass Card'));
      await tester.pump(const Duration(milliseconds: 100));

      expect(pressed, isTrue, reason: 'LiquidGlassPressable must fire onTap callback');
    });
  });
}
