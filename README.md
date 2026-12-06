# SafeZ — Off-Grid LoRa Emergency & Trekker Safety System

**SafeZ** is an off-grid mobile safety, emergency SOS, fall-detection, and peer-to-peer messaging platform combining a **Flutter (Android)** application with **ESP8266 + SX1278 (433 MHz) LoRa** hardware nodes.

Designed for trekking, remote expeditions, and disaster-response scenarios where cellular and internet infrastructure are unavailable, SafeZ turns a smartphone and a low-power ESP8266 LoRa transceiver into an autonomous local communication and emergency beacon system.

> **Safety Disclaimer:** SafeZ is an **experimental research and engineering prototype**. It is **not** a certified emergency communication, search-and-rescue, or life-safety system, and must **not** be relied upon as a substitute for certified satellite messengers, personal locator beacons (PLBs), or official emergency services in life-critical situations.

---

## Problem Statement

Hikers, trekkers, field researchers, and rescue teams frequently operate in wilderness or disaster zones with zero cellular coverage. Conventional messaging apps and emergency calls fail completely without mobile data or SMS reception, while commercial satellite messengers require expensive hardware and recurring subscriptions.

SafeZ addresses this gap by pairing an affordable, open-hardware **433 MHz LoRa radio link** with a modern **smartphone interface** over a local Wi-Fi SoftAP bridge—enabling long-range off-grid text chat, GPS coordinate sharing, SOS distress alerts, and automated IMU-based fall detection without any cellular network or cloud server.

---

## Features

- **Off-Grid LoRa Peer-to-Peer Chat:** Bidirectional text messaging between Node A and Node B over 433 MHz LoRa with live RSSI and SNR signal telemetry.
- **Emergency SOS Broadcasts:** One-touch/hold distress beacon dispatch with selectable emergency categories (Medical, Severe Injury, Lost, Extreme Weather, Wildlife, Equipment Failure) and an incoming peer SOS alert banner.
- **Automated Fall Detection & Countdown Alarm (Node A):** Hardware MPU-6050 accelerometer monitoring on Node A (`>= 2.5g` impact threshold) triggers an audible/haptic native Android alarm (`safez/alarm` MethodChannel) and a configurable cancellation countdown before auto-dispatching an emergency SOS with live GPS coordinates.
- **Live GPS & Map Tracking:** Captures smartphone GPS fixes (`geolocator`), parses incoming coordinates (`LocationParser`), calculates Haversine distance and compass bearing, and plots locations on an interactive OpenStreetMap view (`flutter_map`) with external map deep-linking.
- **Local Node Auto-Detection & Settings:** Connects to the local ESP8266 SoftAP (`http://192.168.4.1` by default), auto-detects Node A vs. Node B, supports custom base URLs, and lets users configure fall-detection countdown duration, alarm tone, and vibration.
- **Secure Wi-Fi Credential Separation:** Firmware SoftAP SSIDs and passwords are externalized into a gitignored `wifi_config.h` header (with committed `wifi_config.example.h` templates) so private credentials are never committed to Git.

---

## System Architecture

```text
┌────────────────────────┐      Local Wi-Fi SoftAP       ┌──────────────────────────────┐
│   Android Smartphone   │  ◄──── HTTP / JSON API ────►  │   ESP8266 Node A (+ MPU6050) │
│   SafeZ Flutter App    │         192.168.4.1           │   + SX1278 Ra-02 (433 MHz)   │
└────────────────────────┘                               └──────────────┬───────────────┘
                                                                        │
                                                           433 MHz LoRa Radio Link
                                                             (Off-Grid, No Cell)
                                                                        │
┌────────────────────────┐      Local Wi-Fi SoftAP       ┌──────────────┴───────────────┐
│   Android Smartphone   │  ◄──── HTTP / JSON API ────►  │   ESP8266 Node B             │
│   SafeZ Flutter App    │         192.168.4.1           │   + SX1278 Ra-02 (433 MHz)   │
└────────────────────────┘                               └──────────────────────────────┘
```

### How the Components Communicate
1. **Phone ↔ Local ESP8266 Node (Wi-Fi SoftAP):** Each ESP8266 hosts a local WPA2 Wi-Fi access point at `192.168.4.1` with an HTTP server on port `80`. The Flutter app polls `/api/status` and `/api/messages` and sends outgoing chat, location, or SOS packets via `POST /api/send`.
2. **ESP8266 ↔ SX1278 LoRa Radio (SPI):** The microcontroller drives the Semtech SX1278 (Ra-02) transceiver over hardware SPI at `433 MHz`.
3. **Node A ↔ Node B (433 MHz LoRa RF):** Radio packets travel directly peer-to-peer with no cell towers, routers, or internet required. Receiving nodes capture RSSI/SNR and buffer incoming messages for the peer's smartphone.
4. **MPU-6050 ↔ Node A (I2C, Intermediate Firmware):** Node A samples acceleration at `20 Hz` (`50 ms`), latches impacts `>= 2.5g`, and exposes fall status over `/api/status` and `/api/fall` so the Flutter app can launch the countdown alarm and auto-SOS flow.

For detailed protocol specs and Flutter service architecture, see [`docs/architecture.md`](docs/architecture.md).

---

## Hardware Components

| Component | Qty | Notes |
| --- | --- | --- |
| ESP8266 Development Board (NodeMCU / ESP-12E) | 2 | Hosts local Wi-Fi SoftAP + HTTP server |
| Ai-Thinker Ra-02 / Semtech SX1278 LoRa Module (433 MHz) | 2 | SPI radio transceiver (**3.3 V power and logic only**) |
| 433 MHz Antenna (Helical Spring or SMA + Pigtail) | 2 | **Must be attached before powering TX** |
| MPU-6050 / MPU-compatible 6-axis IMU (`0x68`) | 1 | Required on Node A for hardware fall detection |
| 3.3 V Regulated Power Supply / USB Power Bank | 2 | Stable 3.3 V rail recommended for SX1278 TX peaks |
| Jumper Wires & Breadboard / Enclosure | 1 set | — |

---

## Hardware Wiring and Pinout

### ESP8266 ↔ SX1278 / Ra-02 LoRa Module (SPI)

| SX1278 Pin | ESP8266 NodeMCU Pin | GPIO | Function |
| --- | --- | --- | --- |
| `VCC` | `3V3` | — | **3.3 V Power (Do NOT connect to 5 V)** |
| `GND` | `GND` | — | Common Ground |
| `SCK` | `D5` | `GPIO14` | Hardware SPI Clock |
| `MISO` | `D6` | `GPIO12` | Hardware SPI MISO |
| `MOSI` | `D7` | `GPIO13` | Hardware SPI MOSI |
| `NSS` / `CS` | `D1` | `GPIO5` | LoRa Chip Select (`LORA_SS`) |
| `RST` | `D0` | `GPIO16` | LoRa Reset (`LORA_RST`) |
| `DIO0` | `D2` | `GPIO4` | LoRa Interrupt (`LORA_DIO0`) |

### ESP8266 Node A ↔ MPU-6050 Fall Sensor (I2C — Intermediate Firmware)

| MPU-6050 Pin | ESP8266 NodeMCU Pin | GPIO | Function |
| --- | --- | --- | --- |
| `VCC` | `3V3` | — | 3.3 V Power |
| `GND` | `GND` | — | Common Ground |
| `SDA` | `D4` | `GPIO2` | I2C Data |
| `SCL` | `D3` | `GPIO0` | I2C Clock |

> **RF & Electrical Warnings:** Never transmit on an SX1278/Ra-02 without a 433 MHz antenna connected, and never apply 5 V to the SX1278. See [`docs/hardware-wiring.md`](docs/hardware-wiring.md) for the full bring-up checklist.

---

## Software Technology Stack & Requirements

### Mobile Application (Android)
- **Framework:** Flutter (Dart SDK `^3.11.0`)
- **Build Tools:** Android SDK & Java 17
- **Key Packages:** `provider`, `http`, `geolocator`, `flutter_map`, `latlong2`, `url_launcher`, `google_fonts`, `intl`
- **Native Android Layer:** Kotlin `MainActivity` implementing `MethodChannel("safez/alarm")` with Android `RingtoneManager`, `ToneGenerator`, and `Vibrator`/`VibratorManager`

### Embedded Firmware (ESP8266)
- **Toolchain:** Arduino IDE 2.x (or `arduino-cli`)
- **Board Package:** `esp8266` by ESP8266 Community (e.g., `NodeMCU 1.0 (ESP-12E Module)`)
- **Libraries:** `ESP8266WiFi`, `ESP8266WebServer`, `SPI`, `Wire` (bundled) + **`LoRa`** by Sandeep Mistry (via Library Manager)

---

## Firmware Versions & Compatibility

SafeZ includes three firmware variants under `firmware/`. **Always flash Node A and Node B from the same variant** so both radios use matching LoRa packet formats.

| Variant | Sketches | HTTP JSON API | ACK & Retries | MPU-6050 Fall Detection (`/api/fall`) | Best For |
| --- | --- | :---: | :---: | :---: | --- |
| **Production** | `firmware/Node_A_ESP8266/` & `firmware/Node_B_ESP8266/` | Yes | Yes (25-msg ring buffer, up to 2 retries) | No | Reliable off-grid chat & SOS delivery with ACK tracking |
| **Intermediate (Fall Detection)** | `firmware/intermediate/Node_A_Intermediate/` & `firmware/intermediate/Node_B_Intermediate/` | Yes | No (20-msg buffer, simple framing) | **Yes (Node A)** | Full SafeZ app demos including hardware MPU-6050 fall detection |
| **Original (Baseline)** | `firmware/original/LoRa_Chat_Node_A_ESP8266.ino` & `LoRa_Chat_Node_B_ESP8266.ino` | No (HTML only) | No | No | Minimal browser-only hardware bring-up & RF range testing |

For detailed endpoint documentation, see [`firmware/README.md`](firmware/README.md).

---

## ESP8266 Firmware Configuration & Upload Instructions

Hardcoded Wi-Fi credentials are **not** stored in the firmware source files. Every sketch includes a local `wifi_config.h` header (ignored by Git).

### 1. Create Your Local `wifi_config.h`
Copy `wifi_config.example.h` to `wifi_config.h` inside the sketch directory you intend to flash:

```bash
# Production variant
cp firmware/Node_A_ESP8266/wifi_config.example.h firmware/Node_A_ESP8266/wifi_config.h
cp firmware/Node_B_ESP8266/wifi_config.example.h firmware/Node_B_ESP8266/wifi_config.h

# Intermediate variant (with Node A fall detection)
cp firmware/intermediate/Node_A_Intermediate/wifi_config.example.h firmware/intermediate/Node_A_Intermediate/wifi_config.h
cp firmware/intermediate/Node_B_Intermediate/wifi_config.example.h firmware/intermediate/Node_B_Intermediate/wifi_config.h

# Original baseline variant
cp firmware/original/wifi_config.example.h firmware/original/wifi_config.h
```

### 2. Set Your SoftAP Credentials
Edit the newly created `wifi_config.h` and replace the placeholders with your own SSID and a strong WPA2 password (minimum 8 characters):

```cpp
#define NODE_A_WIFI_SSID     "YOUR_NODE_A_SSID"
#define NODE_A_WIFI_PASSWORD "YOUR_STRONG_PASSWORD"
```

> **Tip:** Including `_A` or `_B` at the end of your SoftAP SSIDs (for example, `LoRa_CHAT_A` and `LoRa_CHAT_B`) enables automatic Node A / Node B detection in the SafeZ Flutter app.

### 3. Compile & Upload
1. Open the chosen `.ino` sketch in **Arduino IDE**.
2. Select **Tools → Board → ESP8266 Boards → NodeMCU 1.0 (ESP-12E Module)** and choose the connected USB serial port.
3. Click **Upload**.
4. Open the **Serial Monitor** at `115200` baud to verify SoftAP startup (`192.168.4.1`), SX1278 initialization at `433 MHz`, and (on Node A Intermediate) MPU-6050 readiness at `0x68`.

---

## Flutter Android App Installation & Run Instructions

### 1. Clone & Fetch Dependencies
```bash
git clone https://github.com/kalyaansk/Lora_app.git
cd Lora_app
flutter pub get
```

### 2. Verify Static Analysis & Tests
```bash
dart analyze
flutter test
```

### 3. Run on a Connected Android Device
1. Connect your Android smartphone via USB with **USB Debugging** enabled (or connect wirelessly).
2. Join your ESP8266 node's Wi-Fi SoftAP on the phone (default gateway `http://192.168.4.1`).
3. Launch the app:
   ```bash
   flutter run
   ```

### 4. Build the Android APK
To build a standalone APK:
```bash
flutter build apk --release
```
The output APK is written to:
```text
build/app/outputs/flutter-apk/app-release.apk
```

> **Distribution Note:** Do not commit `.apk` binaries to Git. Distribute compiled APKs via **GitHub Releases**. By default, `android/app/build.gradle.kts` signs release builds with debug keys until you configure a private local keystore via gitignored `android/key.properties`.

---

## Application Screenshots

> Screenshots can be placed in `docs/screenshots/` and linked below.

| Home & Telemetry | Off-Grid LoRa Chat | Emergency SOS & Fall Alert | GPS Map View |
| :---: | :---: | :---: | :---: |
| *(Add `docs/screenshots/home.png`)* | *(Add `docs/screenshots/chat.png`)* | *(Add `docs/screenshots/sos.png`)* | *(Add `docs/screenshots/map.png`)* |

---

## Known Limitations

- **Android-Only Target:** Platform setup and native alarm/vibration handling (`MainActivity.kt`) currently target Android only.
- **Unencrypted Local HTTP & RF Payload:** Phone-to-node traffic (`http://192.168.4.1`) uses cleartext HTTP (`android:usesCleartextTraffic="true"`), relying on WPA2 SoftAP encryption; LoRa RF payloads are currently transmitted unencrypted.
- **Firmware Feature Split:** Ring-buffer ACK/retransmission lives in `firmware/Node_A_ESP8266/` & `Node_B_ESP8266/`, while MPU-6050 hardware fall detection (`/api/fall`) lives in `firmware/intermediate/Node_A_Intermediate/`.
- **Manual SOS Screen Coordinates:** `SosScreen` currently dispatches a static coordinate template when triggered from the manual SOS screen (whereas Home quick-SOS and Fall-Detection auto-SOS pull live GPS from `LocationService`).
- **Online Map Tiles:** `flutter_map` fetches OpenStreetMap tiles when internet is available; offline map tile packs are not bundled.
- **Debug Release Signing:** Release builds use Android debug signing until a private local keystore is configured.

---

## Safety Disclaimer

SafeZ is provided strictly as an **experimental educational and engineering prototype**. Radio propagation, battery levels, Wi-Fi connectivity, GPS lock availability, smartphone OS power management, and sensor thresholds can all cause missed, delayed, or false alerts. **Do not use SafeZ as a replacement for certified emergency communication equipment, personal locator beacons (PLBs), satellite communicators, or official emergency response systems.** Check and follow local RF regulations regarding 433 MHz ISM band power and duty-cycle limits in your region.

---

## Future Improvements

- Unify MPU-6050 fall detection (`/api/fall`) and the ring-buffer ACK/retransmission engine into a single production firmware.
- Add end-to-end payload encryption (AES-128/256) over the 433 MHz LoRa link.
- Wire live `LocationService` coordinates into `SosScreen` manual broadcasts.
- Support multi-hop LoRa mesh routing (3+ nodes) and store-and-forward base-station relaying.
- Bundle offline MBTiles / cached vector maps for zero-connectivity terrain navigation.
- Add iOS support and Android foreground-service background polling.

---

## License

This project is licensed under the **MIT License** — see the [`LICENSE`](LICENSE) file for details.
