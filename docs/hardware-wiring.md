# SafeZ Hardware Wiring & Pinout Guide

## 1. Bill of Materials (Per Two-Node Kit)

| Part | Quantity | Specifications |
| --- | --- | --- |
| ESP8266 NodeMCU (ESP-12E) | 2 | 3.3 V logic, Wi-Fi SoftAP capable |
| Semtech SX1278 / Ai-Thinker Ra-02 | 2 | 433 MHz LoRa transceiver, SPI interface |
| 433 MHz Antenna | 2 | Matched 433 MHz helical spring or SMA antenna |
| MPU-6050 Breakout Module | 1 | I2C address `0x68` (Node A only, for fall detection) |
| 3.3 V Power / USB Power Bank | 2 | Minimum 500 mA recommended for Wi-Fi + LoRa TX peaks |

> **RF Safety Warning:** Never transmit on an SX1278/Ra-02 module without a 433 MHz antenna properly attached—transmitting into an open circuit can permanently damage the RF power amplifier.
>
> **Voltage Warning:** The SX1278/Ra-02 is strictly a **3.3 V** device. Do **not** connect `VCC` or SPI pins to 5 V.

---

## 2. ESP8266 ↔ SX1278 (Ra-02) SPI Wiring (Both Nodes)

All 6 firmware sketches use the same hardware SPI and control pin mapping:

```cpp
#define LORA_SS   D1  // GPIO5
#define LORA_RST  D0  // GPIO16
#define LORA_DIO0 D2  // GPIO4
```

| SX1278 / Ra-02 Pin | NodeMCU Label | ESP8266 GPIO | Notes |
| --- | --- | --- | --- |
| `3.3V` / `VCC` | `3V3` | — | Use clean 3.3 V supply; add 10 µF–100 µF decoupling cap if brownouts occur |
| `GND` | `GND` | — | Common ground |
| `SCK` | `D5` | `GPIO14` | Hardware SPI SCK |
| `MISO` | `D6` | `GPIO12` | Hardware SPI MISO |
| `MOSI` | `D7` | `GPIO13` | Hardware SPI MOSI |
| `NSS` | `D1` | `GPIO5` | SPI Chip Select |
| `RST` | `D0` | `GPIO16` | Module Reset |
| `DIO0` | `D2` | `GPIO4` | TX/RX Done Interrupt |

---

## 3. ESP8266 Node A ↔ MPU-6050 Wiring (Fall Detection)

Used by `firmware/intermediate/Node_A_Intermediate/Node_A_Intermediate.ino`:

| MPU-6050 Pin | NodeMCU Label | ESP8266 GPIO | Notes |
| --- | --- | --- | --- |
| `VCC` | `3V3` | — | 3.3 V supply |
| `GND` | `GND` | — | Common ground |
| `SDA` | `D4` | `GPIO2` | `Wire.begin(D4, D3)` |
| `SCL` | `D3` | `GPIO0` | `Wire.begin(D4, D3)` |
| `AD0` | `GND` (or unconnected) | — | Keeps I2C address at `0x68` |

---

## 4. Bring-Up Checklist

1. Connect the 433 MHz antenna to both Ra-02 modules before applying power.
2. Double-check `3V3` and `GND` continuity with a multimeter.
3. Flash Node A and Node B firmware (after creating `wifi_config.h` from `wifi_config.example.h`).
4. Open Serial Monitor at `115200` baud and confirm:
   - Wi-Fi SoftAP starts and prints `192.168.4.1`.
   - LoRa initializes at `433 MHz`.
   - On Node A Intermediate, MPU-6050 initializes at I2C address `0x68`.
