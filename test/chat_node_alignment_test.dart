import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:safez_app/core/models/lora_message.dart';
import 'package:safez_app/core/network/node_client.dart';
import 'package:safez_app/features/chat/chat_screen.dart';

void main() {
  group('Chat Message Identification & Alignment - Unit Tests', () {
    test('1. LoraMessage.fromJson properly determines isFromMe for Node A and Node B perspectives', () {
      final msgFromJsonA = {
        'id': 101,
        'sender': 'A',
        'text': 'Well done',
        'type': 'chat',
        'isFromMe': true,
      };

      final msgFromJsonB = {
        'id': 102,
        'sender': 'B',
        'text': 'Thank you',
        'type': 'chat',
        'isFromMe': true,
      };

      // Node A perspective (Phone A)
      final phoneAMsgA = LoraMessage.fromJson(msgFromJsonA, 'A');
      final phoneAMsgB = LoraMessage.fromJson(msgFromJsonB, 'A');
      expect(phoneAMsgA.isFromMe, isTrue, reason: 'Node A message should be from me on Phone A');
      expect(phoneAMsgA.sender, equals('A'));
      expect(phoneAMsgB.sender, equals('B'));

      // Node B perspective (Phone B)
      final phoneBMsgA = LoraMessage.fromJson(msgFromJsonA, 'B');
      final phoneBMsgB = LoraMessage.fromJson(msgFromJsonB, 'B');
      expect(phoneBMsgB.isFromMe, isTrue, reason: 'Node B message should be from me on Phone B');
      expect(phoneBMsgA.sender, equals('A'));
      expect(phoneBMsgB.sender, equals('B'));
    });

    test('2. NodeClient auto-detects Node B from /api/status and realigns messages', () async {
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/status') {
          return http.Response(
            jsonEncode({
              'nodeId': 2,
              'nodeName': 'Node B',
              'ssid': 'LoRa_CHAT_B',
              'loraReady': true,
              'frequency': 433000000,
              'freeHeap': 28416,
              'lastRssi': -44,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        } else if (request.url.path == '/api/messages') {
          return http.Response(
            jsonEncode([
              {
                'id': 1,
                'sender': 'B',
                'type': 'sos',
                'text': 'SOS BROADCAST: [Medical Emergency] @ 11.07355N, 77.06784E. Immediate assistance requested!',
                'isFromMe': true,
                'status': 'delivered',
              },
              {
                'id': 2,
                'sender': 'A',
                'type': 'chat',
                'text': 'Well done',
                'isFromMe': false,
                'rssi': -44,
                'status': 'delivered',
              },
              {
                'id': 3,
                'sender': 'B',
                'type': 'chat',
                'text': 'Thank you',
                'isFromMe': true,
                'status': 'delivered',
              },
            ]),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('Not Found', 404);
      });

      // Initially starts with default prefix 'A'
      final client = NodeClient(
        initialPrefix: 'A',
        httpClient: mockClient,
        autoStartPolling: false,
        includeDemoData: false,
      );

      expect(client.localNodePrefix, equals('A'));
      expect(client.remoteNodePrefix, equals('B'));

      // Poll node to discover status and fetch messages
      await client.pollNode();

      // Auto-detection should have updated localNodePrefix to 'B'
      expect(client.localNodePrefix, equals('B'));
      expect(client.remoteNodePrefix, equals('A'));
      expect(client.status.nodeName, equals('Node B'));

      // Check message alignment from Node B perspective
      expect(client.messages.length, equals(3));

      // Message 1: SOS from B -> Should be from me (Node B)
      expect(client.messages[0].sender, equals('B'));
      expect(client.messages[0].isFromMe, isTrue);

      // Message 2: Chat from A -> Should NOT be from me on Phone B
      expect(client.messages[1].sender, equals('A'));
      expect(client.messages[1].isFromMe, isFalse);
      expect(client.messages[1].rssi, equals(-44));

      // Message 3: Chat from B -> Should be from me (Node B)
      expect(client.messages[2].sender, equals('B'));
      expect(client.messages[2].isFromMe, isTrue);
    });

    test('3. setTargetNodePrefix dynamically switches and realigns stored messages', () {
      final client = NodeClient(
        initialPrefix: 'A',
        autoStartPolling: false,
        includeDemoData: false,
      );

      // Add messages from both nodes
      client.sendMessage('Hello from A'); // id 1, sender A
      expect(client.messages.first.sender, equals('A'));
      expect(client.messages.first.isFromMe, isTrue);

      // Now switch perspective to Node B
      client.setTargetNodePrefix('B');
      expect(client.localNodePrefix, equals('B'));
      expect(client.remoteNodePrefix, equals('A'));

      // The message from sender 'A' should now have isFromMe == false
      expect(client.messages.first.isFromMe, isFalse);

      // Switch back to Node A
      client.setTargetNodePrefix('A');
      expect(client.localNodePrefix, equals('A'));
      expect(client.messages.first.isFromMe, isTrue);
    });
  });

  group('Chat Message Identification & Alignment - UI Widget Tests', () {
    testWidgets('4. Phone A (Node A) UI: Node A on right, Node B on left', (tester) async {
      final mockClientA = MockClient((request) async {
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
              {
                'id': 1,
                'sender': 'B',
                'type': 'sos',
                'text': 'SOS BROADCAST: [Medical Emergency] @ 11.07355N, 77.06784E. Immediate assistance requested!',
                'timestamp': DateTime(2026, 10, 19, 16, 2).millisecondsSinceEpoch,
                'isFromMe': false,
                'rssi': -42,
                'status': 'delivered',
              },
              {
                'id': 2,
                'sender': 'A',
                'type': 'chat',
                'text': 'Well done',
                'timestamp': DateTime(2026, 10, 19, 16, 3).millisecondsSinceEpoch,
                'isFromMe': true,
                'status': 'delivered',
              },
              {
                'id': 3,
                'sender': 'B',
                'type': 'chat',
                'text': 'Thank you',
                'timestamp': DateTime(2026, 10, 19, 16, 3).millisecondsSinceEpoch,
                'isFromMe': false,
                'rssi': -44,
                'status': 'delivered',
              },
              {
                'id': 4,
                'sender': 'A',
                'type': 'location',
                'text': 'LOC: 11.07355, 77.06784 (Alt: 420m)',
                'timestamp': DateTime(2026, 10, 19, 16, 4).millisecondsSinceEpoch,
                'isFromMe': true,
                'status': 'delivered',
              },
            ]),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('Not Found', 404);
      });

      final clientA = NodeClient(
        initialPrefix: 'A',
        httpClient: mockClientA,
        autoStartPolling: false,
        includeDemoData: false,
      );

      await clientA.pollNode();
      expect(clientA.messages.length, equals(4));

      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ChangeNotifierProvider<NodeClient>.value(
          value: clientA,
          child: const MaterialApp(
            home: Scaffold(
              body: ChatScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Check header title shows peer
      expect(find.text('Trekker B Link'), findsOneWidget);

      // Check sender labels
      expect(find.text('Node A (You)'), findsNWidgets(2)); // "Well done" and Location
      expect(find.text('Node B'), findsNWidgets(2)); // SOS and "Thank you"

      // Check RSSI badge displayed for remote node B
      expect(find.text('-42 dBm'), findsOneWidget);
      expect(find.text('-44 dBm'), findsOneWidget);

      // Verify Alignments:
      final alignWidgets = tester.widgetList<Align>(find.byType(Align));
      final bubbleAligns = alignWidgets.where((a) =>
          a.alignment == Alignment.centerRight || a.alignment == Alignment.centerLeft).toList();

      expect(bubbleAligns.length, equals(4));
      // Msg 1 (from B): centerLeft
      expect(bubbleAligns[0].alignment, equals(Alignment.centerLeft));
      // Msg 2 (from A): centerRight
      expect(bubbleAligns[1].alignment, equals(Alignment.centerRight));
      // Msg 3 (from B): centerLeft
      expect(bubbleAligns[2].alignment, equals(Alignment.centerLeft));
      // Msg 4 (from A): centerRight
      expect(bubbleAligns[3].alignment, equals(Alignment.centerRight));
    });

    testWidgets('5. Phone B (Node B) UI: Node B on right, Node A on left with same conversation', (tester) async {
      final mockClientB = MockClient((request) async {
        if (request.url.path == '/api/status') {
          return http.Response(
            jsonEncode({
              'nodeId': 2,
              'nodeName': 'Node B',
              'ssid': 'LoRa_CHAT_B',
              'loraReady': true,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        } else if (request.url.path == '/api/messages') {
          return http.Response(
            jsonEncode([
              {
                'id': 1,
                'sender': 'B',
                'type': 'sos',
                'text': 'SOS BROADCAST: [Medical Emergency] @ 11.07355N, 77.06784E. Immediate assistance requested!',
                'timestamp': DateTime(2026, 10, 19, 16, 2).millisecondsSinceEpoch,
                'isFromMe': true,
                'status': 'delivered',
              },
              {
                'id': 2,
                'sender': 'A',
                'type': 'chat',
                'text': 'Well done',
                'timestamp': DateTime(2026, 10, 19, 16, 3).millisecondsSinceEpoch,
                'isFromMe': false,
                'rssi': -44,
                'status': 'delivered',
              },
              {
                'id': 3,
                'sender': 'B',
                'type': 'chat',
                'text': 'Thank you',
                'timestamp': DateTime(2026, 10, 19, 16, 3).millisecondsSinceEpoch,
                'isFromMe': true,
                'status': 'delivered',
              },
              {
                'id': 4,
                'sender': 'A',
                'type': 'location',
                'text': 'LOC: 11.07355, 77.06784 (Alt: 420m)',
                'timestamp': DateTime(2026, 10, 19, 16, 4).millisecondsSinceEpoch,
                'isFromMe': false,
                'rssi': -45,
                'status': 'delivered',
              },
            ]),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('Not Found', 404);
      });

      final clientB = NodeClient(
        initialPrefix: 'B',
        httpClient: mockClientB,
        autoStartPolling: false,
        includeDemoData: false,
      );

      await clientB.pollNode();
      expect(clientB.messages.length, equals(4));

      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ChangeNotifierProvider<NodeClient>.value(
          value: clientB,
          child: const MaterialApp(
            home: Scaffold(
              body: ChatScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Check header title shows peer
      expect(find.text('Trekker A Link'), findsOneWidget);

      // Check sender labels on Phone B:
      // Node B should say "Node B (You)"
      expect(find.text('Node B (You)'), findsNWidgets(2)); // SOS and "Thank you"
      // Node A should say "Node A"
      expect(find.text('Node A'), findsNWidgets(2)); // "Well done" and Location

      // Check RSSI badge displayed for remote node A
      expect(find.text('-44 dBm'), findsOneWidget);
      expect(find.text('-45 dBm'), findsOneWidget);

      // Verify Alignments on Phone B:
      final alignWidgets = tester.widgetList<Align>(find.byType(Align));
      final bubbleAligns = alignWidgets.where((a) =>
          a.alignment == Alignment.centerRight || a.alignment == Alignment.centerLeft).toList();

      expect(bubbleAligns.length, equals(4));
      // Msg 1 (from B): centerRight (Local on Phone B!)
      expect(bubbleAligns[0].alignment, equals(Alignment.centerRight));
      // Msg 2 (from A): centerLeft (Remote peer on Phone B!)
      expect(bubbleAligns[1].alignment, equals(Alignment.centerLeft));
      // Msg 3 (from B): centerRight (Local on Phone B!)
      expect(bubbleAligns[2].alignment, equals(Alignment.centerRight));
      // Msg 4 (from A): centerLeft (Remote peer on Phone B!)
      expect(bubbleAligns[3].alignment, equals(Alignment.centerLeft));
    });

    testWidgets('6. Dynamic real-time perspective change updates bubble alignments immediately', (tester) async {
      int currentNodeId = 1;
      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/status') {
          return http.Response(
            jsonEncode({
              'nodeId': currentNodeId,
              'nodeName': currentNodeId == 1 ? 'Node A' : 'Node B',
              'ssid': currentNodeId == 1 ? 'LoRa_CHAT_A' : 'LoRa_CHAT_B',
              'loraReady': true,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        } else if (request.url.path == '/api/messages') {
          return http.Response(
            jsonEncode([
              {
                'id': 1,
                'sender': 'A',
                'type': 'chat',
                'text': 'From Node A',
                'isFromMe': currentNodeId == 1,
              },
              {
                'id': 2,
                'sender': 'B',
                'type': 'chat',
                'text': 'From Node B',
                'isFromMe': currentNodeId == 2,
                'rssi': -50,
              },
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

      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        client.stopPolling();
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ChangeNotifierProvider<NodeClient>.value(
          value: client,
          child: const MaterialApp(
            home: Scaffold(
              body: ChatScreen(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // On Node A: msgA is right, msgB is left
      expect(find.text('Node A (You)'), findsOneWidget);
      expect(find.text('Node B'), findsOneWidget);

      // Switch to Node B
      currentNodeId = 2;
      client.setTargetNodePrefix('B');
      await tester.pumpAndSettle();

      // On Node B: msgB is right, msgA is left
      expect(find.text('Node B (You)'), findsOneWidget);
      expect(find.text('Node A'), findsOneWidget);
      expect(find.text('Trekker A Link'), findsOneWidget);

      client.stopPolling();
    });
  });
}
