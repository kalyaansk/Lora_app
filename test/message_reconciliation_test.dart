import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:safez_app/core/models/lora_message.dart';
import 'package:safez_app/core/models/node_status.dart';
import 'package:safez_app/core/network/node_client.dart';
import 'package:test/test.dart';

void main() {
  group('Message Reconciliation & Deduplication Tests', () {
    test('1. Optimistic send followed by polling does NOT duplicate message', () async {
      int nextServerMsgId = 101;
      final serverMessages = <Map<String, dynamic>>[];

      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/send') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final msgId = nextServerMsgId++;
          serverMessages.add({
            'id': msgId,
            'sender': 'A',
            'text': body['text'],
            'type': 'chat',
            'timestamp': 55000, // ESP8266 uptime millis
            'status': 'delivered',
            'delivered': true,
            'rssi': 0,
          });
          return http.Response(
            jsonEncode({'success': true, 'msgId': msgId, 'status': 'SENT'}),
            200,
            headers: {'content-type': 'application/json'},
          );
        } else if (request.url.path == '/api/messages') {
          return http.Response(
            jsonEncode(serverMessages),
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
              'lastRssi': -45,
            }),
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

      expect(client.messages.length, 0);

      // Act 1: Send optimistic message
      final sendFuture = client.sendMessage('Where are youu');
      // While in-flight, message is optimistic with status sending
      expect(client.messages.length, 1);
      expect(client.messages.first.text, 'Where are youu');
      expect(client.messages.first.status, MessageStatus.sending);

      final sendOk = await sendFuture;
      expect(sendOk, isTrue);

      // After send returns, server msgId 101 has been assigned and status is sent
      expect(client.messages.length, 1);
      expect(client.messages.first.id, 101);
      expect(client.messages.first.status, MessageStatus.sent);

      // Act 2: Poll returns the message as delivered
      await client.pollNode();

      // Assert: Exactly ONE message exists, reconciled with delivered status
      expect(client.messages.length, 1, reason: 'Polled message must not create a duplicate');
      expect(client.messages.first.id, 101);
      expect(client.messages.first.status, MessageStatus.delivered);
      expect(client.messages.first.text, 'Where are youu');
    });

    test('2. Multiple consecutive polls returning identical messages do NOT duplicate', () async {
      final serverMessages = [
        {
          'id': 100,
          'sender': 'A',
          'text': "What's up",
          'type': 'chat',
          'timestamp': 45000,
          'status': 'delivered',
          'delivered': true,
          'rssi': 0,
        },
        {
          'id': 101,
          'sender': 'B',
          'text': 'Helloo',
          'type': 'chat',
          'timestamp': 48000,
          'status': 'delivered',
          'delivered': true,
          'rssi': -31,
        },
      ];

      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/messages') {
          return http.Response(
            jsonEncode(serverMessages),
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
              'lastRssi': -31,
            }),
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

      // Poll 1
      await client.pollNode();
      expect(client.messages.length, 2);

      // Poll 2 (consecutive with same data)
      await client.pollNode();
      expect(client.messages.length, 2, reason: 'Second poll should not add duplicates');

      // Poll 3 (consecutive with same data)
      await client.pollNode();
      expect(client.messages.length, 2, reason: 'Third poll should not add duplicates');

      expect(client.messages[0].id, 100);
      expect(client.messages[0].text, "What's up");
      expect(client.messages[1].id, 101);
      expect(client.messages[1].text, 'Helloo');
      expect(client.messages[1].rssi, -31);
    });

    test('3. Two intentional sends with identical text remain two separate messages', () async {
      int idCounter = 200;
      final serverMessages = <Map<String, dynamic>>[];

      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/send') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final msgId = ++idCounter;
          serverMessages.add({
            'id': msgId,
            'sender': 'A',
            'text': body['text'],
            'type': 'chat',
            'timestamp': 50000,
            'status': 'delivered',
            'delivered': true,
            'rssi': 0,
          });
          return http.Response(
            jsonEncode({'success': true, 'msgId': msgId, 'status': 'SENT'}),
            200,
            headers: {'content-type': 'application/json'},
          );
        } else if (request.url.path == '/api/messages') {
          return http.Response(
            jsonEncode(serverMessages),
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
              'lastRssi': -40,
            }),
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

      // Intentional send 1: "Where are youu"
      final send1 = await client.sendMessage('Where are youu');
      expect(send1, isTrue);
      expect(client.messages.length, 1);
      expect(client.messages[0].id, 201);
      expect(client.messages[0].text, 'Where are youu');

      // Intentional send 2: "Where are youu" (exact same text!)
      final send2 = await client.sendMessage('Where are youu');
      expect(send2, isTrue);
      expect(client.messages.length, 2, reason: 'Intentional second send must create second message');
      expect(client.messages[1].id, 202);
      expect(client.messages[1].text, 'Where are youu');

      // Poll server - both messages returned
      await client.pollNode();

      // Assert both distinct messages remain
      expect(client.messages.length, 2, reason: 'Both messages must remain distinct');
      expect(client.messages[0].id, 201);
      expect(client.messages[1].id, 202);
      expect(client.messages[0].text, client.messages[1].text);
      expect(client.messages[0].status, MessageStatus.delivered);
      expect(client.messages[1].status, MessageStatus.delivered);
    });

    test('4. In-flight poll before send completion reconciles cleanly', () async {
      // Simulate poll arriving before POST /api/send finishes
      final serverMessages = [
        {
          'id': 301,
          'sender': 'A',
          'text': 'Heading to checkpoint',
          'type': 'chat',
          'timestamp': 60000,
          'status': 'delivered',
          'delivered': true,
          'rssi': 0,
        }
      ];

      final sendCompleter = Completer<http.Response>();

      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/send') {
          return sendCompleter.future;
        } else if (request.url.path == '/api/messages') {
          return http.Response(
            jsonEncode(serverMessages),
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
        }
        return http.Response('Not Found', 404);
      });

      final client = NodeClient(
        initialPrefix: 'A',
        httpClient: mockClient,
        autoStartPolling: false,
        includeDemoData: false,
      );

      // Start optimistic send without network returning yet (mock sending status)
      final sendFuture = client.sendMessage('Heading to checkpoint'); // starts send
      expect(client.messages.length, 1);
      expect(client.messages.first.status, MessageStatus.sending);

      // Poll runs while message is still in-flight
      await client.pollNode();

      // The unconfirmed message was reconciled with server id 301
      expect(
        client.messages.length,
        1,
        reason: 'In-flight send must reconcile with incoming poll without duplication',
      );
      expect(client.messages.first.id, 301);
      expect(client.messages.first.status, MessageStatus.delivered);

      // Now complete the HTTP send response
      sendCompleter.complete(
        http.Response(
          jsonEncode({'success': true, 'msgId': 301, 'status': 'SENT'}),
          200,
          headers: {'content-type': 'application/json'},
        ),
      );
      await sendFuture;

      expect(client.messages.length, 1);
      expect(client.messages.first.id, 301);
    });
  });

  group('Node Status & Reachability Tests', () {
    test('5. Single transient timeout does not flip connection state to error (debouncing)', () async {
      bool failNext = false;
      final mockClient = MockClient((request) async {
        if (failNext) {
          throw Exception('Connection timed out');
        }
        if (request.url.path == '/api/status') {
          return http.Response(
            jsonEncode({
              'nodeId': 1,
              'nodeName': 'Node A',
              'ssid': 'LoRa_CHAT_A',
              'loraReady': true,
              'lastRssi': -38,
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

      // Initial successful poll
      await client.pollNode();
      expect(client.status.connectionState, NodeConnectionState.connected);
      expect(client.status.lastRssi, -38);

      // 1 transient failure (ESP8266 busy transmitting or Wi-Fi jitter)
      failNext = true;
      await client.pollNode();

      // Status should transition to reconnecting (not immediately flipped to hard error)
      expect(
        client.status.connectionState,
        NodeConnectionState.reconnecting,
        reason: 'A single transient network drop should transition to reconnecting state',
      );

      // Second consecutive failure remains in reconnecting
      await client.pollNode();
      expect(client.status.connectionState, NodeConnectionState.reconnecting);

      // Third consecutive failure transitions to error
      await client.pollNode();
      expect(client.status.connectionState, NodeConnectionState.error);

      // Recovery on next success
      failNext = false;
      await client.pollNode();
      expect(client.status.connectionState, NodeConnectionState.connected);
    });

    test('6. Uninitialized RSSI of 0 is filtered out of NodeStatus', () {
      final statusJson = {
        'nodeId': 1,
        'nodeName': 'Node A',
        'ssid': 'LoRa_CHAT_A',
        'loraReady': true,
        'lastRssi': 0, // Uninitialized firmware default before receiving any packet
      };

      final status = NodeStatus.fromJson(statusJson);
      expect(status.lastRssi, isNull, reason: '0 dBm sentinel must be parsed as null');
    });

    test('7. Real negative RSSI is properly retained', () {
      final statusJson = {
        'nodeId': 1,
        'nodeName': 'Node A',
        'ssid': 'LoRa_CHAT_A',
        'loraReady': true,
        'lastRssi': -38,
      };

      final status = NodeStatus.fromJson(statusJson);
      expect(status.lastRssi, -38);
    });
  });
}
