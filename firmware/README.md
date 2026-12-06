# SafeZ ESP8266 LoRa Firmware

This directory contains the Arduino C++ firmware sketches for the **ESP8266 + Semtech SX1278 (Ra-02, 433 MHz)** LoRa nodes used by the SafeZ mobile application.

---

## Firmware Variants Overview

| Variant | Directory | Node A | Node B | Key Features |
| --- | --- | --- | --- | --- |
| **Production (ACK + Ring Buffer)** | `firmware/Node_A_ESP8266/` & `firmware/Node_B_ESP8266/` | `Node_A_ESP8266.ino` | `Node_B_ESP8266.ino` | 25-message memory-safe ring buffer, structured packet framing (`chat`, `sos`, `location`, `ack`), automatic ACK confirmation & retry (up to 2 retries), duplicate-ID rejection, JSON API (`/api/status`, `/api/messages`, `/api/send`) + legacy browser UI. |
| **Intermediate (Fall Detection)** | `firmware/intermediate/Node_A_Intermediate/` & `Node_B_Intermediate/` | `Node_A_Intermediate.ino` | `Node_B_Intermediate.ino` | Preserves original simple LoRa packet framing (`A: ...` / `B: ...`) with bounded 20-message storage, JSON API (`/api/status`, `/api/messages`, `/api/send`), and **MPU-6050 I2C fall detection (`0x68`, `>= 2.5g`) with `/api/fall` on Node A**. |
| **Original (Baseline Web UI)** | `firmware/original/` | `LoRa_Chat_Node_A_ESP8266.ino` | `LoRa_Chat_Node_B_ESP8266.ino` | Minimal browser-only LoRa chat prototype (`/`, `/send`, `/get`). Kept as a clean hardware bring-up and regression baseline. |

> **Compatibility Tip:** Pair **Node A** and **Node B** from the **same** variant (e.g., `Node_A_ESP8266` with `Node_B_ESP8266`, or `Node_A_Intermediate` with `Node_B_Intermediate`) so both radios use matching packet formats.

---

## Wi-Fi SoftAP Credential Setup (Required Before Flashing)

Hardcoded Wi-Fi credentials have been removed from all firmware sketches. Each sketch includes `"wifi_config.h"` at compile time, which is ignored by Git so your private SoftAP credentials are never committed.

1. Copy `wifi_config.example.h` to `wifi_config.h` inside the sketch directory you are flashing:
   ```bash
   # Production
   cp firmware/Node_A_ESP8266/wifi_config.example.h firmware/Node_A_ESP8266/wifi_config.h
   cp firmware/Node_B_ESP8266/wifi_config.example.h firmware/Node_B_ESP8266/wifi_config.h

   # Intermediate (Fall Detection)
   cp firmware/intermediate/Node_A_Intermediate/wifi_config.example.h firmware/intermediate/Node_A_Intermediate/wifi_config.h
   cp firmware/intermediate/Node_B_Intermediate/wifi_config.example.h firmware/intermediate/Node_B_Intermediate/wifi_config.h

   # Original
   cp firmware/original/wifi_config.example.h firmware/original/wifi_config.h
   ```
2. Open the newly created `wifi_config.h` and set your own SSID and strong WPA2 passphrase (at least 8 characters):
   ```cpp
   #define NODE_A_WIFI_SSID     "LoRa_CHAT_A"
   #define NODE_A_WIFI_PASSWORD "your-strong-passphrase"
   ```
   > Keeping an `_A` or `_B` suffix in the SSID allows the SafeZ Flutter app to automatically detect whether your phone is connected to Node A or Node B.

---

## Arduino IDE / CLI Requirements

- **Board Package:** `esp8266` by ESP8266 Community (e.g., `NodeMCU 1.0 (ESP-12E Module)`, FQBN `esp8266:esp8266:nodemcuv2`)
- **Libraries:**
  - `ESP8266WiFi`, `ESP8266WebServer`, `SPI`, `Wire` (bundled with ESP8266 board package)
  - `LoRa` by Sandeep Mistry (install via Arduino Library Manager)
- **Serial Monitor Baud Rate:** `115200`

---

## HTTP Endpoints Summary

| Endpoint | Method | Variants | Description |
| --- | --- | --- | --- |
| `/` | `GET` | All | Built-in lightweight HTML chat UI for browser testing |
| `/send?msg=...` | `GET` | All | Legacy message transmit endpoint |
| `/get` | `GET` | All | Legacy HTML chat history |
| `/api/status` | `GET` | Production, Intermediate | Node metadata (`nodeId`, `nodeName`, `ssid`, `loraReady`, `lastRssi`, `lastSnr`, plus fall fields on Node A Intermediate) |
| `/api/messages` | `GET` | Production, Intermediate | JSON array of buffered chat/SOS/location messages |
| `/api/send` | `POST` | Production, Intermediate | Transmit a message over 433 MHz LoRa |
| `/api/fall` | `GET` | Node A Intermediate | Fall sensor readiness, latched fall alert state, event count, peak G-force, and optional `?clear=1` latch reset |
