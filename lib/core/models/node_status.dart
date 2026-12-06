enum NodeConnectionState { disconnected, connecting, connected, reconnecting, error }

class NodeStatus {
  final int nodeId;
  final String nodeName;
  final String ssid;
  final NodeConnectionState connectionState;
  final bool loraReady;
  final double frequencyMhz;
  final int freeHeap;
  final int? lastRssi;
  final double? lastSnr;
  final DateTime? lastHeartbeat;
  final bool fallDetected;
  final int fallCount;
  final double? fallG;
  final int? fallTimeMs;

  const NodeStatus({
    this.nodeId = 0,
    this.nodeName = 'Unknown Node',
    this.ssid = 'Disconnected',
    this.connectionState = NodeConnectionState.disconnected,
    this.loraReady = false,
    this.frequencyMhz = 433.0,
    this.freeHeap = 0,
    this.lastRssi,
    this.lastSnr,
    this.lastHeartbeat,
    this.fallDetected = false,
    this.fallCount = 0,
    this.fallG,
    this.fallTimeMs,
  });

  bool get isConnected => connectionState == NodeConnectionState.connected;
  bool get isReconnecting => connectionState == NodeConnectionState.reconnecting;

  NodeStatus copyWith({
    int? nodeId,
    String? nodeName,
    String? ssid,
    NodeConnectionState? connectionState,
    bool? loraReady,
    double? frequencyMhz,
    int? freeHeap,
    int? lastRssi,
    double? lastSnr,
    DateTime? lastHeartbeat,
    bool? fallDetected,
    int? fallCount,
    double? fallG,
    int? fallTimeMs,
  }) {
    return NodeStatus(
      nodeId: nodeId ?? this.nodeId,
      nodeName: nodeName ?? this.nodeName,
      ssid: ssid ?? this.ssid,
      connectionState: connectionState ?? this.connectionState,
      loraReady: loraReady ?? this.loraReady,
      frequencyMhz: frequencyMhz ?? this.frequencyMhz,
      freeHeap: freeHeap ?? this.freeHeap,
      lastRssi: lastRssi ?? this.lastRssi,
      lastSnr: lastSnr ?? this.lastSnr,
      lastHeartbeat: lastHeartbeat ?? this.lastHeartbeat,
      fallDetected: fallDetected ?? this.fallDetected,
      fallCount: fallCount ?? this.fallCount,
      fallG: fallG ?? this.fallG,
      fallTimeMs: fallTimeMs ?? this.fallTimeMs,
    );
  }

  factory NodeStatus.fromJson(Map<String, dynamic> json) {
    final rawRssi = json['lastRssi'] as int?;
    // 0 is uninitialized sentinel in firmware; valid LoRa RSSI is always negative (e.g. -30 to -120 dBm)
    final validRssi = (rawRssi != null && rawRssi < 0) ? rawRssi : null;

    return NodeStatus(
      nodeId: json['nodeId'] as int? ?? 0,
      nodeName: json['nodeName'] as String? ?? 'ESP8266 Node',
      ssid: json['ssid'] as String? ?? 'LoRa_CHAT',
      connectionState: NodeConnectionState.connected,
      loraReady: json['loraReady'] as bool? ?? true,
      frequencyMhz: (json['frequency'] as num? ?? 433000000) / 1E6,
      freeHeap: json['freeHeap'] as int? ?? 0,
      lastRssi: validRssi,
      lastSnr: (json['lastSnr'] as num?)?.toDouble(),
      lastHeartbeat: DateTime.now(),
      fallDetected: json['fallDetected'] as bool? ?? false,
      fallCount: (json['fallCount'] as num?)?.toInt() ?? 0,
      fallG: (json['fallG'] as num?)?.toDouble(),
      fallTimeMs: (json['fallTimeMs'] as num?)?.toInt(),
    );
  }
}
