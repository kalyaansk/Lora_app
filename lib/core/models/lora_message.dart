import '../utils/location_parser.dart';

enum MessageStatus { queued, sending, sent, delivered, failed }

enum MessageType { chat, location, sos, ack }

class LoraMessage {
  final int id;
  final String sender; // e.g., "A" or "B"
  final String text;
  final DateTime timestamp;
  final bool isFromMe;
  final MessageStatus status;
  final MessageType type;
  final int? rssi;
  final double? snr;
  final double? latitude;
  final double? longitude;

  LoraMessage({
    required this.id,
    required this.sender,
    required this.text,
    required this.timestamp,
    required this.isFromMe,
    this.status = MessageStatus.delivered,
    this.type = MessageType.chat,
    this.rssi,
    this.snr,
    double? latitude,
    double? longitude,
  })  : latitude = latitude ?? LocationParser.extractLocation(text)?.latitude,
        longitude = longitude ?? LocationParser.extractLocation(text)?.longitude;

  ParsedLocation? get parsedLocation {
    if (latitude != null && longitude != null) {
      return ParsedLocation(
        latitude: latitude!,
        longitude: longitude!,
        rawText: text,
      );
    }
    return LocationParser.extractLocation(text);
  }

  bool get isSos =>
      type == MessageType.sos ||
      text.toUpperCase().contains('SOS BROADCAST:') ||
      text.toUpperCase().startsWith('SOS:') ||
      text.toUpperCase().contains('SOS:');

  bool get isFallSos =>
      isSos &&
      (text.toLowerCase().contains('fall') ||
          text.toLowerCase().contains('unconsciousness'));

  String? get emergencyType {
    if (!isSos) return null;
    final match = RegExp(r'\[(.*?)\]').firstMatch(text);
    if (match != null && match.group(1) != null) {
      return match.group(1)!.trim();
    }
    if (text.toUpperCase().contains('FALL') ||
        text.toUpperCase().contains('UNCONSCIOUSNESS')) {
      return 'Fall / Possible Unconsciousness';
    }
    return 'Emergency SOS';
  }

  LoraMessage copyWith({
    int? id,
    String? sender,
    String? text,
    DateTime? timestamp,
    bool? isFromMe,
    MessageStatus? status,
    MessageType? type,
    int? rssi,
    double? snr,
    double? latitude,
    double? longitude,
  }) {
    return LoraMessage(
      id: id ?? this.id,
      sender: sender ?? this.sender,
      text: text ?? this.text,
      timestamp: timestamp ?? this.timestamp,
      isFromMe: isFromMe ?? this.isFromMe,
      status: status ?? this.status,
      type: type ?? this.type,
      rssi: rssi ?? this.rssi,
      snr: snr ?? this.snr,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
    );
  }

  factory LoraMessage.fromJson(Map<String, dynamic> json, String myNodePrefix) {
    final senderStr = json['sender'] as String? ?? 'Unknown';

    // Prioritize explicit isFromMe from firmware if present.
    // Otherwise determine based on sender tag matching current local node prefix.
    bool isMe;
    if (json['isFromMe'] is bool) {
      isMe = json['isFromMe'] as bool;
    } else if (senderStr.isNotEmpty && senderStr.toUpperCase() != 'UNKNOWN') {
      isMe = senderStr.toUpperCase() == myNodePrefix.toUpperCase();
    } else {
      isMe = false;
    }

    final rawText = json['text'] as String? ?? '';
    
    MessageType msgType = MessageType.chat;
    final upperText = rawText.toUpperCase();
    if (json['type'] == 'sos' ||
        upperText.contains('SOS BROADCAST:') ||
        upperText.startsWith('SOS:') ||
        upperText.contains('SOS:')) {
      msgType = MessageType.sos;
    } else if (json['type'] == 'location' || rawText.startsWith('LOC:')) {
      msgType = MessageType.location;
    } else if (json['type'] == 'ack') {
      msgType = MessageType.ack;
    }

    double? lat = (json['lat'] as num?)?.toDouble();
    double? lng = (json['lng'] as num?)?.toDouble();

    if (lat == null || lng == null) {
      final parsed = LocationParser.extractLocation(rawText);
      if (parsed != null && parsed.isValid) {
        lat = parsed.latitude;
        lng = parsed.longitude;
      }
    }

    // Resolve sender cleanly if unknown
    final effectiveSender = (senderStr.isNotEmpty && senderStr.toUpperCase() != 'UNKNOWN')
        ? senderStr
        : (isMe ? myNodePrefix : (myNodePrefix.toUpperCase() == 'A' ? 'B' : 'A'));

    return LoraMessage(
      id: json['id'] as int? ?? DateTime.now().millisecondsSinceEpoch,
      sender: effectiveSender,
      text: rawText,
      timestamp: json['timestamp'] != null
          ? ((json['timestamp'] as int) > 1577836800000
              ? DateTime.fromMillisecondsSinceEpoch(json['timestamp'] as int)
              : DateTime.now())
          : DateTime.now(),
      isFromMe: isMe,
      status: isMe
          ? ((json['status'] == 'delivered' || json['delivered'] == true)
              ? MessageStatus.delivered
              : MessageStatus.sent)
          : MessageStatus.delivered,
      type: msgType,
      rssi: json['rssi'] as int?,
      snr: (json['snr'] as num?)?.toDouble(),
      latitude: lat,
      longitude: lng,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'sender': sender,
      'text': text,
      'timestamp': timestamp.millisecondsSinceEpoch,
      'type': type.name,
      if (latitude != null) 'lat': latitude,
      if (longitude != null) 'lng': longitude,
    };
  }
}
