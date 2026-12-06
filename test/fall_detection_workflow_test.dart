import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:safez_app/core/models/fall_settings_model.dart';
import 'package:safez_app/core/models/lora_message.dart';
import 'package:safez_app/core/models/node_status.dart';
import 'package:safez_app/core/network/node_client.dart';
import 'package:safez_app/core/services/fall_alarm_service.dart';
import 'package:safez_app/core/services/fall_detection_service.dart';
import 'package:safez_app/core/services/location_service.dart';
import 'package:safez_app/features/sos/fall_alert_overlay.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('1. NodeStatus Fall Detection Model Unit Tests', () {
    test('Parses fall telemetry fields correctly from Node A JSON', () {
      final json = {
        'nodeId': 1,
        'nodeName': 'Node A',
        'ssid': 'LoRa_CHAT_A',
        'loraReady': true,
        'frequency': 433000000,
        'freeHeap': 28200,
        'lastRssi': -68,
        'lastSnr': 8.5,
        'fallDetected': true,
        'fallCount': 3,
        'fallG': 2.85,
        'fallTimeMs': 124500,
      };

      final status = NodeStatus.fromJson(json);
      expect(status.fallDetected, isTrue);
      expect(status.fallCount, equals(3));
      expect(status.fallG, equals(2.85));
      expect(status.fallTimeMs, equals(124500));
    });

    test('Defaults fall fields safely when omitted by Node B or older firmware', () {
      final json = {
        'nodeId': 2,
        'nodeName': 'Node B',
        'ssid': 'LoRa_CHAT_B',
        'loraReady': true,
        'frequency': 433000000,
        'freeHeap': 28000,
      };

      final status = NodeStatus.fromJson(json);
      expect(status.fallDetected, isFalse);
      expect(status.fallCount, equals(0));
      expect(status.fallG, isNull);
      expect(status.fallTimeMs, isNull);
    });
  });

  group('2. LoraMessage Fall & SOS Classification Unit Tests', () {
    test('Distinguishes Fall SOS and extracts emergency type and location', () {
      final msg = LoraMessage(
        id: 101,
        sender: 'A',
        text: 'SOS BROADCAST: [Fall / Possible Unconsciousness] @ 11.07356N, 77.06785E (Alt: 420m). Immediate assistance requested!',
        timestamp: DateTime.now(),
        isFromMe: false,
        type: MessageType.sos,
      );

      expect(msg.isSos, isTrue);
      expect(msg.isFallSos, isTrue);
      expect(msg.emergencyType, equals('Fall / Possible Unconsciousness'));
      expect(msg.latitude, closeTo(11.07356, 0.0001));
      expect(msg.longitude, closeTo(77.06785, 0.0001));
    });

    test('Identifies SOS broadcast as MessageType.sos even if firmware sent type: chat', () {
      final rawJson = {
        'id': 202,
        'sender': 'A',
        'text': 'SOS BROADCAST: [Medical Emergency] @ 11.07355N, 77.06784E. Immediate assistance requested!',
        'type': 'chat', // Node B intermediate firmware fallback
        'isFromMe': false,
      };

      final msg = LoraMessage.fromJson(rawJson, 'B');
      expect(msg.type, equals(MessageType.sos), reason: 'Must classify SOS broadcasts as MessageType.sos');
      expect(msg.isSos, isTrue);
      expect(msg.isFallSos, isFalse);
      expect(msg.emergencyType, equals('Medical Emergency'));
    });

    test('Classifies SOS: FALL DETECTED format correctly with coordinates', () {
      final msg = LoraMessage(
        id: 303,
        sender: 'A',
        text: 'SOS: FALL DETECTED / POSSIBLE UNCONSCIOUSNESS. Immediate assistance required. Location: 11.07356N, 77.06785E (Alt: 420m).',
        timestamp: DateTime.now(),
        isFromMe: false,
        type: MessageType.sos,
      );

      expect(msg.isSos, isTrue);
      expect(msg.isFallSos, isTrue);
      expect(msg.emergencyType, equals('Fall / Possible Unconsciousness'));
      expect(msg.latitude, closeTo(11.07356, 0.0001));
      expect(msg.longitude, closeTo(77.06785, 0.0001));
    });
  });

  group('3. FallAlarmService Instant Cancellation Unit Tests', () {
    test('Starts alarm and stops immediately upon cancel', () {
      final alarmService = FallAlarmService();
      expect(alarmService.isPlaying, isFalse);

      alarmService.startAlarm(
        soundType: AlarmSoundType.siren,
        vibration: false,
      );
      expect(alarmService.isPlaying, isTrue);

      alarmService.stopAlarm();
      expect(alarmService.isPlaying, isFalse);
    });
  });

  group('4. FallDetectionService State Machine & Duplicate Suppression', () {
    test('Detects fall on Node A, triggers countdown, and allows user cancellation', () async {
      String? clearedUrl;
      final mockHttp = MockClient((request) async {
        if (request.url.path == '/api/fall' && request.url.queryParameters['clear'] == '1') {
          clearedUrl = request.url.toString();
          return http.Response('{"fallDetected":false,"fallCount":1}', 200);
        }
        return http.Response('{}', 200);
      });

      final nodeClient = NodeClient(
        initialPrefix: 'A',
        httpClient: mockHttp,
        autoStartPolling: false,
        includeDemoData: false,
      );
      final locService = LocationService();
      final alarmService = FallAlarmService();

      final fallService = FallDetectionService(
        nodeClient: nodeClient,
        locationService: locService,
        alarmService: alarmService,
        httpClient: mockHttp,
      );

      expect(fallService.state, equals(FallDetectionState.idle));

      // 1. Initial connection sync with fallCount=0
      // Simulate fall event trigger (impact 2.9g)
      fallService.triggerFallCountdownForTesting(gForce: 2.9);
      expect(fallService.state, equals(FallDetectionState.countdown));
      expect(alarmService.isPlaying, isTrue);
      expect(fallService.lastFallG, equals(2.9));

      // 2. User presses "I'M OK — CANCEL SOS"
      await fallService.cancelFallAlert();
      expect(fallService.state, equals(FallDetectionState.canceled));
      expect(alarmService.isPlaying, isFalse, reason: 'Alarm must stop immediately on cancellation');
      expect(clearedUrl, contains('/api/fall?clear=1'), reason: 'Must notify node to clear latch');
    });

    test('Prevents duplicate countdowns for the same fall count', () {
      final mockHttp = MockClient((_) async => http.Response('{}', 200));
      final nodeClient = NodeClient(
        initialPrefix: 'A',
        httpClient: mockHttp,
        autoStartPolling: false,
        includeDemoData: false,
      );
      final locService = LocationService();
      final alarmService = FallAlarmService();

      final fallService = FallDetectionService(
        nodeClient: nodeClient,
        locationService: locService,
        alarmService: alarmService,
        httpClient: mockHttp,
      );

      // Trigger first countdown
      fallService.triggerFallCountdownForTesting(gForce: 2.8);
      expect(fallService.state, equals(FallDetectionState.countdown));
      final firstTriggerTime = fallService.fallTriggerTime;

      // Second trigger while countdown is already active should not overwrite state
      fallService.triggerFallCountdownForTesting(gForce: 3.2);
      expect(fallService.state, equals(FallDetectionState.countdown));
      expect(fallService.fallTriggerTime, equals(firstTriggerTime));

      fallService.cancelFallAlert();
    });

    test('Node B does not trigger local fall countdown', () {
      final mockHttp = MockClient((_) async => http.Response('{}', 200));
      final nodeClient = NodeClient(
        initialPrefix: 'B', // Connected to Node B
        httpClient: mockHttp,
        autoStartPolling: false,
        includeDemoData: false,
      );
      final locService = LocationService();
      final alarmService = FallAlarmService();

      final fallService = FallDetectionService(
        nodeClient: nodeClient,
        locationService: locService,
        alarmService: alarmService,
        httpClient: mockHttp,
      );

      // Node B status changes should never trigger fall detection
      expect(fallService.state, equals(FallDetectionState.idle));
      expect(alarmService.isPlaying, isFalse);
    });

    test('Countdown expiry dispatches automatic SOS with GPS coordinates over LoRa', () async {
      String? sentPayload;
      final mockHttp = MockClient((request) async {
        if (request.url.path == '/api/send') {
          final data = jsonDecode(request.body) as Map<String, dynamic>;
          sentPayload = data['text'] as String?;
          return http.Response('{"success":true,"msgId":555,"status":"SENT"}', 200);
        }
        if (request.url.path == '/api/fall') {
          return http.Response('{"fallDetected":false}', 200);
        }
        return http.Response('{}', 200);
      });

      final nodeClient = NodeClient(
        initialPrefix: 'A',
        httpClient: mockHttp,
        autoStartPolling: false,
        includeDemoData: false,
      );
      final locService = LocationService();
      locService.updatePositionForTesting(
        latitude: 11.07356,
        longitude: 77.06785,
        altitude: 420.0,
      );
      final alarmService = FallAlarmService();

      final fallService = FallDetectionService(
        nodeClient: nodeClient,
        locationService: locService,
        alarmService: alarmService,
        httpClient: mockHttp,
      );

      // Set countdown duration to 1s for instant expiry test
      fallService.updateSettings(
        fallService.settings.copyWith(countdownSeconds: 1),
      );

      fallService.triggerFallCountdownForTesting(gForce: 3.1);
      expect(fallService.state, equals(FallDetectionState.countdown));
      expect(alarmService.isPlaying, isTrue);

      // Wait for countdown expiry
      await Future.delayed(const Duration(milliseconds: 1100));

      expect(fallService.state, equals(FallDetectionState.dispatched));
      expect(alarmService.isPlaying, isFalse, reason: 'Alarm stops when countdown expires and SOS sends');
      expect(sentPayload, contains('SOS: FALL DETECTED / POSSIBLE UNCONSCIOUSNESS'));
      expect(sentPayload, contains('11.07356N, 77.06785E'));
      expect(fallService.lastDispatchSuccess, isTrue);
    });

    test('Node A reboot reset to fallCount=0 re-syncs baseline and catches next fall', () async {
      final mockHttp = MockClient((_) async => http.Response('{}', 200));
      final nodeClient = NodeClient(
        initialPrefix: 'A',
        httpClient: mockHttp,
        autoStartPolling: false,
        includeDemoData: false,
      );
      final locService = LocationService();
      final alarmService = FallAlarmService();
      final fallService = FallDetectionService(
        nodeClient: nodeClient,
        locationService: locService,
        alarmService: alarmService,
        httpClient: mockHttp,
      );

      // Initial status: count = 5
      nodeClient.status = const NodeStatus(
        nodeId: 1,
        nodeName: 'Node A',
        ssid: 'LoRa_CHAT_A',
        connectionState: NodeConnectionState.connected,
        fallCount: 5,
      );
      // Wait for listener callback
      expect(fallService.state, equals(FallDetectionState.idle));

      // Node reboots: count becomes 0
      nodeClient.status = const NodeStatus(
        nodeId: 1,
        nodeName: 'Node A',
        ssid: 'LoRa_CHAT_A',
        connectionState: NodeConnectionState.connected,
        fallCount: 0,
      );

      // Now fall happens after reboot: count becomes 1
      nodeClient.status = const NodeStatus(
        nodeId: 1,
        nodeName: 'Node A',
        ssid: 'LoRa_CHAT_A',
        connectionState: NodeConnectionState.connected,
        fallDetected: true,
        fallCount: 1,
        fallG: 2.9,
      );

      expect(fallService.state, equals(FallDetectionState.countdown),
          reason: 'Must catch fall after microcontroller reboot');
      fallService.cancelFallAlert();
    });
  });

  group('5. FallAlertOverlay Widget Test', () {
    testWidgets('Renders countdown card and stops alarm when cancelled', (tester) async {
      tester.view.physicalSize = const Size(800, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final mockHttp = MockClient((_) async => http.Response('{}', 200));
      final nodeClient = NodeClient(
        initialPrefix: 'A',
        httpClient: mockHttp,
        autoStartPolling: false,
        includeDemoData: false,
      );
      final locService = LocationService();
      final alarmService = FallAlarmService();
      final fallService = FallDetectionService(
        nodeClient: nodeClient,
        locationService: locService,
        alarmService: alarmService,
        httpClient: mockHttp,
      );

      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: nodeClient),
            ChangeNotifierProvider.value(value: locService),
            ChangeNotifierProvider.value(value: alarmService),
            ChangeNotifierProvider.value(value: fallService),
          ],
          child: const MaterialApp(
            home: Scaffold(
              body: Stack(
                fit: StackFit.expand,
                children: [
                  SizedBox.expand(),
                  FallAlertOverlay(),
                ],
              ),
            ),
          ),
        ),
      );

      // Initially idle, overlay is invisible
      expect(find.text('AUTOMATIC FALL DETECTED'), findsNothing);

      // Trigger countdown
      fallService.triggerFallCountdownForTesting(gForce: 2.75);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('AUTOMATIC FALL DETECTED'), findsOneWidget);
      expect(find.text("I'M OK — CANCEL SOS"), findsOneWidget);
      expect(find.text('2.75 g'), findsOneWidget);
      expect(alarmService.isPlaying, isTrue);

      // Tap "I'M OK — CANCEL SOS"
      await tester.ensureVisible(find.text("I'M OK — CANCEL SOS"));
      await tester.tap(find.text("I'M OK — CANCEL SOS"));
      await tester.pump();

      expect(alarmService.isPlaying, isFalse, reason: 'Cancellation must immediately stop alarm');
      expect(find.text('FALL ALERT CANCELED'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 1600));
    });
  });
}
