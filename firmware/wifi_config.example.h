#ifndef WIFI_CONFIG_H
#define WIFI_CONFIG_H

// Copy this file to `wifi_config.h` in the sketch directory before compiling/flashing.
// `wifi_config.h` is excluded by .gitignore so private credentials are never committed.
//
// Notes:
// - WPA2 SoftAP passwords on ESP8266 must be at least 8 characters.
// - Keeping an "_A" / "_B" suffix on the SSIDs (e.g., "LoRa_CHAT_A" / "LoRa_CHAT_B")
//   preserves automatic node detection in the SafeZ Flutter app.

#define NODE_A_WIFI_SSID     "YOUR_NODE_A_SSID"
#define NODE_A_WIFI_PASSWORD "CHANGE_ME_STRONG_PASSWORD_A"

#define NODE_B_WIFI_SSID     "YOUR_NODE_B_SSID"
#define NODE_B_WIFI_PASSWORD "CHANGE_ME_STRONG_PASSWORD_B"

#endif // WIFI_CONFIG_H
