import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/lora_message.dart';
import '../models/node_status.dart';
import '../utils/location_parser.dart';

class NodeClient extends ChangeNotifier {
  static const String defaultBaseUrl = 'http://192.168.4.1';

  final http.Client _client;
  String _baseUrl = defaultBaseUrl;
  String _targetNodePrefix = 'A'; // 'A' or 'B'
  NodeStatus _status = const NodeStatus();
  final List<LoraMessage> _messages = [];
  Timer? _pollingTimer;
  bool _isPolling = false;
  int _lastFetchedId = 0;
  int _consecutiveErrors = 0;

  // Cross-screen Map focus targeting
  ParsedLocation? _focusedMapLocation;
  String? _focusedMapLabel;
  String? _focusedMapSender;
  DateTime? _focusedMapTime;
  int? _focusedMapRssi;

  String get baseUrl => _baseUrl;
  String get targetNodePrefix => _targetNodePrefix;
  /// The local node prefix ('A' or 'B') connected to this phone.
  String get localNodePrefix => _targetNodePrefix;
  /// The remote peer node prefix ('B' if local is 'A', 'A' if local is 'B').
  String get remoteNodePrefix => _targetNodePrefix.toUpperCase() == 'A' ? 'B' : 'A';
  NodeStatus get status => _status;
  @visibleForTesting
  set status(NodeStatus val) {
    _status = val;
    notifyListeners();
  }
  List<LoraMessage> get messages => List.unmodifiable(_messages);

  ParsedLocation? get focusedMapLocation => _focusedMapLocation;
  String? get focusedMapLabel => _focusedMapLabel;
  String? get focusedMapSender => _focusedMapSender;
  DateTime? get focusedMapTime => _focusedMapTime;
  int? get focusedMapRssi => _focusedMapRssi;

  void focusLocationOnMap({
    required double latitude,
    required double longitude,
    double? altitude,
    String? label,
    String? sender,
    DateTime? timestamp,
    int? rssi,
  }) {
    _focusedMapLocation = ParsedLocation(
      latitude: latitude,
      longitude: longitude,
      altitude: altitude,
      isValid: true,
    );
    _focusedMapLabel = label;
    _focusedMapSender = sender;
    _focusedMapTime = timestamp ?? DateTime.now();
    _focusedMapRssi = rssi;
    notifyListeners();
  }

  void clearFocusedLocation() {
    if (_focusedMapLocation != null) {
      _focusedMapLocation = null;
      _focusedMapLabel = null;
      _focusedMapSender = null;
      _focusedMapTime = null;
      _focusedMapRssi = null;
      notifyListeners();
    }
  }

  NodeClient({
    String initialPrefix = 'A',
    http.Client? httpClient,
    bool autoStartPolling = true,
    bool includeDemoData = true,
  }) : _client = httpClient ?? http.Client() {
    _targetNodePrefix = initialPrefix;
    if (includeDemoData) {
      _initializeDemoData();
    }
    if (autoStartPolling) {
      startPolling();
    }
  }

  static const Duration _basePollingInterval = Duration(milliseconds: 1800);
  static const int _maxConsecutiveErrors = 3;

  void setTargetNodePrefix(String prefix) {
    final cleanPrefix = prefix.trim().toUpperCase();
    if (_targetNodePrefix != cleanPrefix) {
      _targetNodePrefix = cleanPrefix;
      _lastFetchedId = 0; // Reset fetch pointer for newly selected node
      _consecutiveErrors = 0;
      _status = _status.copyWith(
        nodeName: cleanPrefix == 'A' ? 'Node A' : 'Node B',
        ssid: cleanPrefix == 'A' ? 'LoRa_CHAT_A' : 'LoRa_CHAT_B',
        connectionState: NodeConnectionState.connecting,
      );
      _realignMessages(cleanPrefix);
      notifyListeners();
      startPolling();
    }
  }

  void _realignMessages(String newLocalPrefix) {
    final newLocalUpper = newLocalPrefix.toUpperCase();
    bool changed = false;
    for (int i = 0; i < _messages.length; i++) {
      final msg = _messages[i];
      final senderUpper = msg.sender.toUpperCase();
      if (senderUpper == 'A' || senderUpper == 'B') {
        final expectedIsFromMe = senderUpper == newLocalUpper;
        if (msg.isFromMe != expectedIsFromMe) {
          _messages[i] = msg.copyWith(
            isFromMe: expectedIsFromMe,
            status: expectedIsFromMe ? msg.status : MessageStatus.delivered,
          );
          changed = true;
        }
      }
    }
    if (changed) {
      notifyListeners();
    }
  }

  void setBaseUrl(String url) {
    final cleanUrl = url.trim().replaceAll(RegExp(r'/+$'), '');
    if (_baseUrl != cleanUrl) {
      _baseUrl = cleanUrl;
      _lastFetchedId = 0;
      _consecutiveErrors = 0;
      _status = _status.copyWith(
        connectionState: NodeConnectionState.connecting,
      );
      notifyListeners();
      startPolling();
    }
  }

  void startPolling() {
    _pollingTimer?.cancel();
    _pollingTimer = Timer.periodic(_basePollingInterval, (_) {
      pollNode();
    });
    // Trigger immediate check
    pollNode();
  }

  void stopPolling() {
    _pollingTimer?.cancel();
    _pollingTimer = null;
  }

  void _markConnectionSuccess() {
    final wasDisconnected = _consecutiveErrors > 0 ||
        _status.connectionState != NodeConnectionState.connected;
    _consecutiveErrors = 0;

    if (wasDisconnected) {
      _status = _status.copyWith(
        connectionState: NodeConnectionState.connected,
        lastHeartbeat: DateTime.now(),
      );
      // Restore normal periodic timer if backoff was scheduled
      _pollingTimer?.cancel();
      _pollingTimer = Timer.periodic(_basePollingInterval, (_) => pollNode());
      notifyListeners();
    } else {
      _status = _status.copyWith(lastHeartbeat: DateTime.now());
    }
  }

  void _handleConnectionFailure() {
    _consecutiveErrors++;

    if (_consecutiveErrors == 1 || _consecutiveErrors == 2) {
      if (_status.connectionState != NodeConnectionState.reconnecting) {
        _status = _status.copyWith(
          connectionState: NodeConnectionState.reconnecting,
        );
        notifyListeners();
      }
    } else if (_consecutiveErrors >= _maxConsecutiveErrors) {
      if (_status.connectionState != NodeConnectionState.error) {
        _status = _status.copyWith(
          connectionState: NodeConnectionState.error,
        );
        notifyListeners();
      }
    }

    // Bounded exponential backoff: 1.8s -> 2.7s -> 4.0s -> 6.0s -> max 10.0s
    // Prevents flooding ESP8266 during server reboots
    int backoffMs = (1800 * (1 + (_consecutiveErrors - 1) * 0.6)).toInt();
    if (backoffMs > 10000) backoffMs = 10000;
    if (backoffMs < 1800) backoffMs = 1800;

    _pollingTimer?.cancel();
    _pollingTimer = Timer(Duration(milliseconds: backoffMs), () {
      pollNode();
    });
  }

  Future<void> pollNode() async {
    if (_isPolling) return;
    _isPolling = true;

    try {
      // 1. Check Node Status via /api/status (with fallback)
      await _fetchNodeStatus();

      // 2. Fetch new messages via /api/messages or /get
      await _fetchNewMessages();
    } catch (_) {
      _handleConnectionFailure();
    } finally {
      _isPolling = false;
    }
  }

  Future<void> _fetchNodeStatus() async {
    try {
      final res = await _client
          .get(Uri.parse('$_baseUrl/api/status'))
          .timeout(const Duration(milliseconds: 2500));

      if (res.statusCode == 200) {
        final data = jsonDecode(res.body) as Map<String, dynamic>;
        _status = NodeStatus.fromJson(data);

        // Auto-detect local node identity from hardware response
        String? detectedPrefix;
        final dynamic nodeId = data['nodeId'];
        if (nodeId == 2 || nodeId == '2') {
          detectedPrefix = 'B';
        } else if (nodeId == 1 || nodeId == '1') {
          detectedPrefix = 'A';
        } else if (_status.nodeName.toUpperCase().contains('NODE B') ||
            _status.ssid.toUpperCase().contains('_B')) {
          detectedPrefix = 'B';
        } else if (_status.nodeName.toUpperCase().contains('NODE A') ||
            _status.ssid.toUpperCase().contains('_A')) {
          detectedPrefix = 'A';
        }

        if (detectedPrefix != null && detectedPrefix != _targetNodePrefix) {
          _targetNodePrefix = detectedPrefix;
          _realignMessages(detectedPrefix);
        }

        _markConnectionSuccess();
        notifyListeners();
        return;
      }
    } catch (_) {
      // If /api/status is not yet present on unmodified firmware, check root /
      try {
        final rootRes = await _client
            .get(Uri.parse('$_baseUrl/'))
            .timeout(const Duration(milliseconds: 2500));
        if (rootRes.statusCode == 200) {
          final isNodeA = rootRes.body.contains('LoRa Chat - Node A') ||
              rootRes.body.contains('NODE A');
          final detectedPrefix = isNodeA ? 'A' : 'B';
          _status = NodeStatus(
            nodeId: isNodeA ? 1 : 2,
            nodeName: isNodeA ? 'Node A' : 'Node B',
            ssid: isNodeA ? 'LoRa_CHAT_A' : 'LoRa_CHAT_B',
            connectionState: NodeConnectionState.connected,
            loraReady: true,
            freeHeap: 28000,
            lastHeartbeat: DateTime.now(),
          );
          if (detectedPrefix != _targetNodePrefix) {
            _targetNodePrefix = detectedPrefix;
            _realignMessages(detectedPrefix);
          }
          _markConnectionSuccess();
          notifyListeners();
          return;
        }
      } catch (_) {}
    }

    _handleConnectionFailure();
  }

  Future<void> _fetchNewMessages() async {
    try {
      // Try structured endpoint first
      final res = await _client
          .get(Uri.parse('$_baseUrl/api/messages?since=$_lastFetchedId'))
          .timeout(const Duration(milliseconds: 2500));

      if (res.statusCode == 200) {
        _markConnectionSuccess();
        final list = jsonDecode(res.body) as List<dynamic>;
        bool hasNew = false;
        for (final item in list) {
          final msg = LoraMessage.fromJson(
            item as Map<String, dynamic>,
            _targetNodePrefix,
          );

          // 1. Check if we already have this exact server message ID
          final existingIdx = _messages.indexWhere((m) => m.id == msg.id);
          if (existingIdx != -1) {
            final current = _messages[existingIdx];
            final statusChanged = current.status != msg.status;
            final isFromMeChanged = current.isFromMe != msg.isFromMe;
            final senderChanged = current.sender != msg.sender;
            final rssiChanged = msg.rssi != null && current.rssi != msg.rssi;
            if (statusChanged || isFromMeChanged || senderChanged || rssiChanged) {
              _messages[existingIdx] = current.copyWith(
                status: msg.status,
                isFromMe: msg.isFromMe,
                sender: msg.sender,
                rssi: msg.rssi ?? current.rssi,
              );
              hasNew = true;
            }
            if (msg.id > _lastFetchedId) _lastFetchedId = msg.id;
            continue;
          }

          // 2. If it is a message from me, reconcile with an unconfirmed pending message
          //    having the same text (handles in-flight sends or responses before send completion)
          if (msg.isFromMe) {
            final pendingIdx = _messages.indexWhere((m) =>
                m.isFromMe &&
                m.id != msg.id &&
                (m.status == MessageStatus.sending ||
                    m.status == MessageStatus.sent ||
                    m.status == MessageStatus.failed) &&
                m.text == msg.text);

            if (pendingIdx != -1) {
              _messages[pendingIdx] = _messages[pendingIdx].copyWith(
                id: msg.id,
                sender: msg.sender,
                isFromMe: msg.isFromMe,
                status: msg.status,
                rssi: msg.rssi ?? _messages[pendingIdx].rssi,
              );
              if (msg.id > _lastFetchedId) _lastFetchedId = msg.id;
              hasNew = true;
              continue;
            }
          }

          // 3. Otherwise, append as a newly discovered message
          _messages.add(msg);
          if (msg.id > _lastFetchedId) _lastFetchedId = msg.id;
          hasNew = true;
        }
        if (hasNew) notifyListeners();
        return;
      }
    } catch (_) {
      // Fallback to existing legacy /get endpoint
      try {
        final legacyRes = await _client
            .get(Uri.parse('$_baseUrl/get'))
            .timeout(const Duration(milliseconds: 2500));

        if (legacyRes.statusCode == 200) {
          _markConnectionSuccess();
          _parseLegacyHtmlMessages(legacyRes.body);
        }
      } catch (_) {}
    }
  }

  void _parseLegacyHtmlMessages(String html) {
    // Legacy format: <div class='msgA'>A: Hello</div><div class='msgB'>B: Hi</div>
    final regex = RegExp(r"<div class='(msg[AB])'>([AB]:\s*)(.*?)<\/div>");
    final matches = regex.allMatches(html);

    bool hasNew = false;
    int index = 0;
    for (final match in matches) {
      index++;
      final senderTag = match.group(2)?.replaceAll(':', '').trim() ?? 'A';
      final content = match.group(3) ?? '';
      final msgId = index;
      final isMe = senderTag.toUpperCase() == _targetNodePrefix.toUpperCase();

      final existingIdx = _messages.indexWhere((m) => m.id == msgId);
      if (existingIdx != -1) {
        continue;
      }

      if (isMe) {
        final pendingIdx = _messages.indexWhere((m) =>
            m.isFromMe &&
            m.id != msgId &&
            (m.status == MessageStatus.sending ||
                m.status == MessageStatus.sent ||
                m.status == MessageStatus.failed) &&
            m.text == content);

        if (pendingIdx != -1) {
          _messages[pendingIdx] = _messages[pendingIdx].copyWith(
            id: msgId,
            status: MessageStatus.sent,
          );
          hasNew = true;
          continue;
        }
      }

      _messages.add(LoraMessage(
        id: msgId,
        sender: senderTag,
        text: content,
        timestamp: DateTime.now(),
        isFromMe: isMe,
        status: isMe ? MessageStatus.sent : MessageStatus.delivered,
      ));
      hasNew = true;
    }

    if (hasNew) notifyListeners();
  }

  Future<bool> sendMessage(String text, {MessageType type = MessageType.chat}) async {
    final cleanText = text.trim();
    if (cleanText.isEmpty) return false;

    final tempId = DateTime.now().millisecondsSinceEpoch;
    final pendingMsg = LoraMessage(
      id: tempId,
      sender: _targetNodePrefix,
      text: cleanText,
      timestamp: DateTime.now(),
      isFromMe: true,
      status: MessageStatus.sending,
      type: type,
    );

    _messages.add(pendingMsg);
    notifyListeners();

    try {
      // 1. Try structured POST /api/send
      final postRes = await _client.post(
        Uri.parse('$_baseUrl/api/send'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'text': cleanText,
          'type': type.name,
        }),
      ).timeout(const Duration(seconds: 4));

      if (postRes.statusCode == 200) {
        _markConnectionSuccess();
        int? assignedId;
        try {
          final data = jsonDecode(postRes.body) as Map<String, dynamic>;
          assignedId = data['msgId'] as int?;
        } catch (_) {}

        _reconcileSentMessage(tempId, assignedId, MessageStatus.sent);
        return true;
      }
    } catch (_) {
      // 2. Fallback to legacy GET /send?msg=
      try {
        final getRes = await _client.get(
          Uri.parse('$_baseUrl/send?msg=${Uri.encodeComponent(cleanText)}'),
        ).timeout(const Duration(seconds: 4));

        if (getRes.statusCode == 200 && getRes.body.contains('OK')) {
          _markConnectionSuccess();
          _reconcileSentMessage(tempId, null, MessageStatus.sent);
          return true;
        }
      } catch (_) {}
    }

    _updateMessageStatus(tempId, MessageStatus.failed);
    _handleConnectionFailure();
    return false;
  }

  void _reconcileSentMessage(int tempId, int? assignedId, MessageStatus status) {
    final idx = _messages.indexWhere((m) => m.id == tempId);
    if (idx != -1) {
      final old = _messages[idx];
      _messages[idx] = old.copyWith(
        id: assignedId ?? old.id,
        sender: _targetNodePrefix,
        isFromMe: true,
        status: status,
      );
      if (assignedId != null && assignedId > _lastFetchedId) {
        _lastFetchedId = assignedId;
      }
      notifyListeners();
    }
  }

  void _updateMessageStatus(int id, MessageStatus status) {
    final idx = _messages.indexWhere((m) => m.id == id);
    if (idx != -1) {
      _messages[idx] = _messages[idx].copyWith(status: status);
      notifyListeners();
    }
  }

  void _initializeDemoData() {
    final local = _targetNodePrefix.toUpperCase();
    final remote = local == 'A' ? 'B' : 'A';
    _messages.addAll([
      LoraMessage(
        id: 1,
        sender: remote,
        text: 'Node $remote ready at Ridge Trail point 4. Channel open on 433 MHz.',
        timestamp: DateTime.now().subtract(const Duration(minutes: 12)),
        isFromMe: false,
        rssi: -79,
        snr: 8.2,
      ),
      LoraMessage(
        id: 2,
        sender: local,
        text: 'Copy that Node $remote. Node $local online. GPS signal acquired.',
        timestamp: DateTime.now().subtract(const Duration(minutes: 9)),
        isFromMe: true,
        status: MessageStatus.delivered,
      ),
      LoraMessage(
        id: 3,
        sender: remote,
        text: 'LOC: 34.21480, -118.17290 (Alt: 1840m)',
        timestamp: DateTime.now().subtract(const Duration(minutes: 4)),
        isFromMe: false,
        type: MessageType.location,
        rssi: -73,
        snr: 9.4,
      ),
    ]);
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    _client.close();
    super.dispose();
  }
}
