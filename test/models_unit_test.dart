// ignore_for_file: avoid_print
import 'package:safez_app/core/models/lora_message.dart';
import 'package:safez_app/core/models/node_status.dart';

void main() {
  print('=== RUNNING MODEL UNIT TESTS ===');

  // Test 1: NodeStatus.fromJson
  final statusJson = {
    'nodeId': 1,
    'nodeName': 'Node A',
    'ssid': 'LoRa_CHAT_A',
    'loraReady': true,
    'frequency': 433000000,
    'freeHeap': 28416,
    'lastRssi': -84,
    'lastSnr': 6.5,
  };
  final status = NodeStatus.fromJson(statusJson);
  assert(status.nodeId == 1, 'Node ID should be 1');
  assert(status.nodeName == 'Node A', 'Node Name should be Node A');
  assert(status.ssid == 'LoRa_CHAT_A', 'SSID should match');
  assert(status.frequencyMhz == 433.0, 'Frequency should be 433.0 MHz');
  assert(status.lastRssi == -84, 'RSSI should match');
  assert(status.lastSnr == 6.5, 'SNR should match');
  print('✓ Test 1 Passed: NodeStatus.fromJson parses all fields correctly');

  // Test 2: LoraMessage outgoing (unconfirmed)
  final outgoingJson = {
    'id': 101,
    'sender': 'A',
    'text': 'Approaching ridge 4',
    'type': 'chat',
    'timestamp': 48100,
    'status': 'sent',
    'delivered': false,
  };
  final msgOutgoing = LoraMessage.fromJson(outgoingJson, 'A');
  assert(msgOutgoing.isFromMe == true, 'isFromMe should be true for sender A');
  assert(msgOutgoing.status == MessageStatus.sent, 'Status should be sent');
  print('✓ Test 2 Passed: LoraMessage parses outgoing unconfirmed message');

  // Test 3: LoraMessage outgoing (ACK delivered confirmed)
  final ackedJson = {
    'id': 101,
    'sender': 'A',
    'text': 'Approaching ridge 4',
    'type': 'chat',
    'timestamp': 48100,
    'status': 'delivered',
    'delivered': true,
  };
  final msgAcked = LoraMessage.fromJson(ackedJson, 'A');
  assert(msgAcked.isFromMe == true, 'isFromMe should be true');
  assert(msgAcked.status == MessageStatus.delivered, 'Status should be delivered on ACK');
  print('✓ Test 3 Passed: LoraMessage parses delivered status on remote ACK');

  // Test 4: LoraMessage incoming from remote Node B with RSSI
  final incomingJson = {
    'id': 201,
    'sender': 'B',
    'text': 'Weather clear at camp',
    'type': 'chat',
    'timestamp': 51200,
    'status': 'delivered',
    'delivered': true,
    'rssi': -78,
    'snr': 8.1,
  };
  final msgIncoming = LoraMessage.fromJson(incomingJson, 'A');
  assert(msgIncoming.isFromMe == false, 'isFromMe should be false for sender B on Node A');
  assert(msgIncoming.status == MessageStatus.delivered, 'Incoming should be delivered');
  assert(msgIncoming.rssi == -78, 'RSSI should match -78 dBm');
  assert(msgIncoming.snr == 8.1, 'SNR should match 8.1 dB');
  print('✓ Test 4 Passed: LoraMessage parses incoming packet with RF signal telemetry');

  print('=== ALL MODEL UNIT TESTS PASSED ===');
}
