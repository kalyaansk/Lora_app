# SafeZ System Architecture

## 1. End-to-End Communication Flow

SafeZ separates the user interface (smartphone) from the long-range radio hardware (ESP8266 + SX1278) using a local Wi-Fi SoftAP bridge:

1. **ESP8266 SoftAP:** Each node creates a local WPA2 Wi-Fi access point (default IP `192.168.4.1`) and serves an HTTP API on port `80`.
2. **Flutter Client (`NodeClient`):** Polls `/api/status` and `/api/messages` on the connected node, detects whether the local node is **Node A** or **Node B**, and dispatches outgoing chat, location, or SOS packets via `POST /api/send`.
3. **433 MHz LoRa Link:** The ESP8266 transmits packets via SPI to the Semtech SX1278 (Ra-02) transceiver at `433 MHz` (`LoRa.begin(433E6)`). The remote node receives packets in `loop()`, records RSSI/SNR, and exposes them to the peer's smartphone.

---

## 2. Flutter Application Layers (`lib/`)

```text
lib/
├── main.dart                     # App bootstrap, MultiProvider wiring, MainNavigationShell, incoming SOS banner
├── core/
│   ├── models/
│   │   ├── lora_message.dart     # Message entity (id, sender, text, type, rssi, snr, delivered)
│   │   ├── node_status.dart      # Node connection, RSSI/SNR, LoRa readiness, fall telemetry
│   │   └── fall_settings_model.dart
│   ├── network/
│   │   └── node_client.dart      # HTTP polling, node A/B reconciliation, map focus state
│   ├── services/
│   │   ├── location_service.dart # Geolocator wrapper for GPS coordinates & altitude
│   │   ├── fall_detection_service.dart # Monitors Node A fallCount -> countdown -> auto-SOS
│   │   └── fall_alarm_service.dart     # Platform channel bridge to Android alarm & vibrator
│   ├── utils/
│   │   └── location_parser.dart  # Parses lat/lng strings, Haversine distance, bearing, Google Maps URI
│   ├── theme/                    # Liquid Glass design tokens, colors, typography
│   └── widgets/                  # Reusable glass cards, segmented control, SOS button, nav bar
└── features/
    ├── home/                     # Dashboard, telemetry summary, quick SOS & GPS actions
    ├── chat/                     # Peer-to-peer LoRa messaging UI
    ├── map/                      # OpenStreetMap (flutter_map) peer/local coordinate viewer
    ├── contacts/                 # Reachable LoRa nodes & SAR contact directory
    ├── settings/                 # Base URL, node selection, fall-detection preferences
    └── sos/                      # Manual SOS screen & FallAlertOverlay countdown modal
```

---

## 3. Fall Detection & Native Android Alarm Pipeline

When using **Node A Intermediate** firmware with an MPU-6050 sensor:

1. **Hardware Sampling (ESP8266):** Samples accelerometer axes every `50 ms` over I2C (`0x68`, `±8g` range). If total acceleration magnitude exceeds `2.5g`, the node latches `fallAlertLatched = true`, increments `fallEventCount`, and records peak G-force. It re-arms after `3000 ms` of stable readings below threshold.
2. **Polling Detection (`FallDetectionService`):** On initial connection to Node A, syncs `_lastHandledFallCount` to avoid firing on historical events. When `status.fallCount` increments, it enters `FallDetectionState.countdown`.
3. **Audible & Haptic Alert (`MainActivity.kt`):** Invokes `MethodChannel("safez/alarm")` (`startAlarm` / `stopAlarm`), triggering Android `USAGE_ALARM` audio (`RingtoneManager` or `ToneGenerator` patterns: `siren`, `staccato`, `pulse`) and repeating `VibrationEffect`.
4. **Resolution:**
   - **User Cancels ("I'm OK"):** Stops the alarm, resets state, and optionally clears the firmware visual latch.
   - **Countdown Reaches Zero:** Automatically fetches current GPS coordinates from `LocationService` and dispatches an emergency SOS packet over LoRa via `NodeClient`.

---

## 4. Firmware HTTP API Contract

### `GET /api/status`
Returns node identity, radio health, signal metrics, and (on Node A Intermediate) fall-sensor telemetry:
```json
{
  "nodeId": 1,
  "nodeName": "Node A",
  "ssid": "LoRa_CHAT_A",
  "loraReady": true,
  "lastRssi": -78,
  "lastSnr": 8.5,
  "fallSensorReady": true,
  "fallDetected": false,
  "fallCount": 0,
  "fallG": 0.0
}
```

### `GET /api/messages`
Returns buffered messages (with `id`, `sender`, `text`, `type`, `rssi`, `snr`, `delivered`, `timestamp`).

### `POST /api/send`
Accepts message payload and optional message type (`chat`, `sos`, `location`), queues LoRa TX, and appends the message to the local buffer.

### `GET /api/fall` *(Node A Intermediate)*
Returns fall sensor state; supports `?clear=1` to clear `fallAlertLatched` without resetting the monotonic `fallEventCount`.
