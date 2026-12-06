#include <ESP8266WiFi.h>
#include <ESP8266WebServer.h>
#include <SPI.h>
#include <LoRa.h>
#include <Wire.h>
#include <math.h>
#include "wifi_config.h"

#if !defined(NODE_A_WIFI_SSID) || !defined(NODE_A_WIFI_PASSWORD)
#error "Missing NODE_A_WIFI_SSID or NODE_A_WIFI_PASSWORD. Copy wifi_config.example.h to wifi_config.h."
#endif

// ===== SAFE-Z NODE A (ORIGINAL SIMPLE CHAT + FALL DETECTION) =====
#define NODE_ID 1
#define NODE_NAME "Node A"
#define MY_SENDER "A"
#define PEER_SENDER "B"

const char* ssid = NODE_A_WIFI_SSID;
const char* password = NODE_A_WIFI_PASSWORD;

// ESP-12 / ESP8266 development-board pins (Original LoRa wiring)
// D5 = GPIO14 (SCK), D6 = GPIO12 (MISO), D7 = GPIO13 (MOSI)
// D1 = GPIO5 (LoRa NSS/CS), D0 = GPIO16 (LoRa RESET), D2 = GPIO4 (LoRa DIO0)
#define LORA_SS   D1
#define LORA_RST  D0
#define LORA_DIO0 D2

// MPU-compatible sensor wiring: SDA -> D4, SCL -> D3, VCC -> 3.3V, GND -> GND
#define FALL_SENSOR_ADDR 0x68
#define FALL_THRESHOLD_G 2.5f
#define FALL_ACCEL_LSB_PER_G 4096.0f  // +/-8g range

ESP8266WebServer server(80);
bool lora_ok = false;
int16_t lastRssi = 0;
float lastSnr = 0.0;

// Bounded message storage (original simple format)
#define MAX_MSGS 20
struct SimpleMsg {
  uint32_t id;
  char sender[4];
  char text[140];
  int16_t rssi;
  uint32_t timestamp;
};

SimpleMsg msgBuffer[MAX_MSGS];
int msgCount = 0;
uint32_t nextId = 100;

// Global HTML history for original browser UI
String chatHistory = "";

// Fall detection state: print once per event, then re-arm after 3 seconds below threshold.
bool fallSensorReady = false;
bool fallAlertLatched = false;
uint32_t fallEventCount = 0;
unsigned long lastFallTimeMs = 0;
float lastFallG = 0.0f;
unsigned long fallLastSampleMs = 0;
unsigned long belowThresholdSinceMs = 0;
const unsigned long FALL_SAMPLE_INTERVAL_MS = 50;
const unsigned long FALL_RESET_STABLE_MS = 3000;

// ===== HELPER: ADD MESSAGE =====
void recordMessage(uint32_t id, const char* sender, const char* text, int16_t rssi) {
  int idx;
  if (msgCount < MAX_MSGS) {
    idx = msgCount++;
  } else {
    for (int i = 0; i < MAX_MSGS - 1; i++) {
      msgBuffer[i] = msgBuffer[i + 1];
    }
    idx = MAX_MSGS - 1;
  }

  msgBuffer[idx].id = id;
  strncpy(msgBuffer[idx].sender, sender, sizeof(msgBuffer[idx].sender) - 1);
  msgBuffer[idx].sender[sizeof(msgBuffer[idx].sender) - 1] = '\0';
  strncpy(msgBuffer[idx].text, text, sizeof(msgBuffer[idx].text) - 1);
  msgBuffer[idx].text[sizeof(msgBuffer[idx].text) - 1] = '\0';
  msgBuffer[idx].rssi = rssi;
  msgBuffer[idx].timestamp = millis();

  if (strcmp(sender, "B") == 0) {
    chatHistory += "<div class='msgB'>B: " + String(text) + "</div>";
  } else {
    chatHistory += "<div class='msgA'>A: " + String(text) + "</div>";
  }

  if (chatHistory.length() > 2500) {
    int cut = chatHistory.indexOf("</div>", 500);
    if (cut != -1) chatHistory = chatHistory.substring(cut + 6);
  }
}

// ===== HELPER: JSON ESCAPE =====
String escapeJson(const char* input) {
  String out = "";
  while (*input) {
    if (*input == '"') out += "\\\"";
    else if (*input == '\\') out += "\\\\";
    else if (*input >= 32 && *input <= 126) out += *input;
    input++;
  }
  return out;
}

// ===== FALL SENSOR HELPERS =====
bool fallWriteRegister(uint8_t reg, uint8_t value) {
  Wire.beginTransmission(FALL_SENSOR_ADDR);
  Wire.write(reg);
  Wire.write(value);
  return Wire.endTransmission() == 0;
}

bool fallReadRegisters(uint8_t reg, uint8_t count, uint8_t *data) {
  Wire.beginTransmission(FALL_SENSOR_ADDR);
  Wire.write(reg);
  if (Wire.endTransmission(false) != 0) return false;

  uint8_t received = Wire.requestFrom((uint8_t)FALL_SENSOR_ADDR, (uint8_t)count);
  if (received != count) return false;

  for (uint8_t i = 0; i < count; i++) data[i] = Wire.read();
  return true;
}

void initFallSensor() {
  Wire.begin(D4, D3);

  uint8_t id = 0;
  if (!fallReadRegisters(0x75, 1, &id) || (id != 0x68 && id != 0x70)) {
    Serial.println("[FALL SENSOR] Not detected or unsupported identity.");
    fallSensorReady = false;
    return;
  }

  // Wake sensor and set accelerometer range to +/-8g.
  if (!fallWriteRegister(0x6B, 0x00) || !fallWriteRegister(0x1C, 0x10)) {
    Serial.println("[FALL SENSOR] Initialization/configuration failed.");
    fallSensorReady = false;
    return;
  }

  delay(50);
  fallSensorReady = true;
  Serial.print("[FALL SENSOR] Ready; WHO_AM_I=0x");
  Serial.println(id, HEX);
}


void checkFallSensor() {
  unsigned long now = millis();

  if (now - fallLastSampleMs < FALL_SAMPLE_INTERVAL_MS) return;
  fallLastSampleMs = now;

  uint8_t raw[6];
  if (!fallReadRegisters(0x3B, 6, raw)) return;

  int16_t rawX = (int16_t)(((uint16_t)raw[0] << 8) | raw[1]);
  int16_t rawY = (int16_t)(((uint16_t)raw[2] << 8) | raw[3]);
  int16_t rawZ = (int16_t)(((uint16_t)raw[4] << 8) | raw[5]);

  float ax = rawX / FALL_ACCEL_LSB_PER_G;
  float ay = rawY / FALL_ACCEL_LSB_PER_G;
  float az = rawZ / FALL_ACCEL_LSB_PER_G;

  float totalG = sqrtf(ax * ax + ay * ay + az * az);

  if (totalG >= FALL_THRESHOLD_G) {
    belowThresholdSinceMs = 0;

    if (!fallAlertLatched) {
      // Register this fall only once.
      fallAlertLatched = true;
      fallEventCount++;
      lastFallTimeMs = now;
      lastFallG = totalG;

      Serial.printf(
        "POSSIBLE FALL DETECTED! Count: %u, G: %.2f\n",
        fallEventCount,
        totalG
      );

      // NEW: Send the fall event through the actual LoRa radio.
      if (lora_ok) {
        LoRa.beginPacket();
        LoRa.print("A: POSSIBLE FALL DETECTED!");
        int txResult = LoRa.endPacket();

        if (txResult == 1) {
          Serial.println(
            "FALL ALERT LoRa TX SUCCESS: A: POSSIBLE FALL DETECTED!"
          );
        } else {
          Serial.println("FALL ALERT LoRa TX FAILED!");
        }
      } else {
        Serial.println("FALL ALERT NOT SENT: LoRa is not initialized.");
      }
    }

  } else if (fallAlertLatched) {
    if (belowThresholdSinceMs == 0) {
      belowThresholdSinceMs = now;
    } else if (now - belowThresholdSinceMs >= FALL_RESET_STABLE_MS) {
      fallAlertLatched = false;
      belowThresholdSinceMs = 0;

      Serial.println("Fall sensor re-armed.");
    }
  }
}


// ===== 1. ORIGINAL BROWSER WEB UI =====
void handleRoot() {
  String html = R"rawliteral(
  <!DOCTYPE html>
  <html>
  <head>
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>LoRa Chat - Node A</title>
    <style>
      body { font-family: Arial, sans-serif; background:#111; color:#fff; margin:20px; }
      .chat { max-height:300px; overflow-y:auto; border:1px solid #444; padding:10px; margin-bottom:10px; }
      .msgA { color:#0f0; margin:6px 0; }
      .msgB { color:#0ff; margin:6px 0; }
      input { width:70%; max-width:500px; padding:10px; box-sizing:border-box; }
      button { padding:10px; }
      #status { color:#bbb; }
    </style>
  </head>
  <body>
    <h2>LoRa Chat - NODE A</h2>
    <p id="status">Starting...</p>
    <div class="chat" id="chat"></div>
    <input id="msg" placeholder="Type message" maxlength="140">
    <button onclick="sendMsg()">Send</button>
    <script>
      function loadChat() {
        fetch('/get').then(r => r.text()).then(data => {
          document.getElementById('chat').innerHTML = data;
          const box = document.getElementById('chat');
          box.scrollTop = box.scrollHeight;
        }).catch(() => {});
      }
      function sendMsg() {
        const input = document.getElementById('msg');
        const m = input.value.trim();
        if (!m) return;
        fetch('/send?msg=' + encodeURIComponent(m))
          .then(r => r.text())
          .then(() => loadChat())
          .catch(() => {});
        input.value = '';
      }
      document.getElementById('status').textContent = 'Connect to Wi-Fi: __SSID__';
      setInterval(loadChat, 1000);
      loadChat();
    </script>
  </body>
  </html>
  )rawliteral";

  html.replace("__SSID__", ssid);
  server.send(200, "text/html", html);
}

// ===== 2. ORIGINAL SEND MESSAGE =====
void handleSend() {
  String msg = server.arg("msg");
  msg.trim();

  if (msg.length() == 0) {
    server.send(400, "text/plain", "Empty message");
    return;
  }

  if (lora_ok) {
    // Preserve original simple packet format; no retry/ACK protocol added.
    LoRa.beginPacket();
    LoRa.print("A: ");
    LoRa.print(msg);
    int result = LoRa.endPacket();
    Serial.println(result == 1 ? "LoRa TX: A: " + msg : "LoRa TX failed");
  } else {
    Serial.println("Cannot send: LoRa is not initialized");
  }

  recordMessage(nextId++, "A", msg.c_str(), 0);
  server.send(200, "text/plain", "OK");
}

// ===== 3. ORIGINAL RETURN CHAT HISTORY =====
void handleGet() {
  server.send(200, "text/html", chatHistory);
}

// ===== 4. SAFE NON-BLOCKING JSON API =====
void handleApiStatus() {
  String json = "{";
  json += "\"nodeId\":1,";
  json += "\"nodeName\":\"Node A\",";
  json += "\"ssid\":\"" + String(ssid) + "\",";
  json += "\"loraReady\":" + String(lora_ok ? "true" : "false") + ",";
  json += "\"frequency\":433000000,";
  json += "\"freeHeap\":" + String(ESP.getFreeHeap()) + ",";
  json += "\"lastRssi\":" + String(lastRssi) + ",";
  json += "\"lastSnr\":" + String(lastSnr, 1) + ",";
  json += "\"fallDetected\":" + String(fallAlertLatched ? "true" : "false") + ",";
  json += "\"fallCount\":" + String(fallEventCount) + ",";
  json += "\"fallG\":" + String(lastFallG, 2) + ",";
  json += "\"fallTimeMs\":" + String(lastFallTimeMs);
  json += "}";
  server.send(200, "application/json", json);
}

void handleApiFall() {
  // If clear parameter provided, clear visual latch only (never decrement fallEventCount)
  if (server.hasArg("clear")) {
    fallAlertLatched = false;
  }
  String json = "{";
  json += "\"fallDetected\":" + String(fallAlertLatched ? "true" : "false") + ",";
  json += "\"fallCount\":" + String(fallEventCount) + ",";
  json += "\"fallG\":" + String(lastFallG, 2) + ",";
  json += "\"fallTimeMs\":" + String(lastFallTimeMs);
  json += "}";
  server.send(200, "application/json", json);
}

void handleApiMessages() {
  String json = "[";
  for (int i = 0; i < msgCount; i++) {
    if (i > 0) json += ",";
    json += "{";
    json += "\"id\":" + String(msgBuffer[i].id) + ",";
    json += "\"sender\":\"" + String(msgBuffer[i].sender) + "\",";
    json += "\"text\":\"" + escapeJson(msgBuffer[i].text) + "\",";
    json += "\"type\":\"chat\",";
    json += "\"timestamp\":" + String(msgBuffer[i].timestamp) + ",";
    json += "\"status\":\"delivered\",";
    json += "\"delivered\":true,";
    json += "\"rssi\":" + String(msgBuffer[i].rssi);
    json += "}";
  }
  json += "]";
  server.send(200, "application/json", json);
}

void handleApiSend() {
  String msg = "";
  if (server.hasArg("plain")) {
    String body = server.arg("plain");
    int textIdx = body.indexOf("\"text\"");
    if (textIdx != -1) {
      int start = body.indexOf("\"", textIdx + 6) + 1;
      int end = body.indexOf("\"", start);
      if (start > 0 && end > start) msg = body.substring(start, end);
    }
  }
  if (msg.length() == 0 && server.hasArg("text")) msg = server.arg("text");

  msg.trim();
  if (msg.length() == 0) {
    server.send(400, "application/json", "{\"success\":false,\"error\":\"Empty message\"}");
    return;
  }

  if (lora_ok) {
    LoRa.beginPacket();
    LoRa.print("A: ");
    LoRa.print(msg);
    int result = LoRa.endPacket();
    Serial.println(result == 1 ? "LoRa TX: A: " + msg : "LoRa TX failed");
  } else {
    Serial.println("Cannot send: LoRa is not initialized");
  }

  uint32_t assignedId = nextId++;
  recordMessage(assignedId, "A", msg.c_str(), 0);
  String resp = "{\"success\":true,\"msgId\":" + String(assignedId) + ",\"status\":\"SENT\"}";
  server.send(200, "application/json", resp);
}

// ===== SETUP =====
void setup() {
  Serial.begin(115200);
  delay(1000);

  Serial.println();
  Serial.println("========== ESP8266 STARTED ==========");
  Serial.print("Reset reason: ");
  Serial.println(ESP.getResetReason());
  Serial.println("Initializing Wi-Fi, LoRa, and fall sensor...");

  initFallSensor();

  WiFi.mode(WIFI_AP);
  bool apStarted = WiFi.softAP(ssid, password);
  Serial.println();
  Serial.println(apStarted ? "Wi-Fi access point started" : "Wi-Fi access point failed");
  Serial.print("Connect to Wi-Fi: ");
  Serial.println(ssid);
  Serial.print("Open this address: http://");
  Serial.println(WiFi.softAPIP());

  SPI.begin();
  LoRa.setPins(LORA_SS, LORA_RST, LORA_DIO0);

  if (LoRa.begin(433E6)) {
    lora_ok = true;
    Serial.println("LoRa OK at 433 MHz");
  } else {
    lora_ok = false;
    Serial.println("LoRa initialization failed. Check wiring and 3.3 V power.");
  }

  server.on("/", handleRoot);
  server.on("/send", handleSend);
  server.on("/get", handleGet);
  server.on("/api/status", HTTP_GET, handleApiStatus);
  server.on("/api/messages", HTTP_GET, handleApiMessages);
  server.on("/api/send", HTTP_POST, handleApiSend);
  server.on("/api/fall", HTTP_GET, handleApiFall);

  server.begin();
  Serial.println("Web server started");
}

// ===== LOOP =====
void loop() {
  server.handleClient();

  if (fallSensorReady) {
    checkFallSensor();  // Prints only "POSSIBLE FALL DETECTED!" when threshold crossed.
  }

  if (lora_ok) {
    int packetSize = LoRa.parsePacket();
    if (packetSize) {
      String msg = "";
      while (LoRa.available()) msg += (char)LoRa.read();

      lastRssi = LoRa.packetRssi();
      lastSnr = LoRa.packetSnr();

      // Ignore this node's own packets if they are received back.
      if (!msg.startsWith("A: ")) {
        String cleanText = msg;
        if (cleanText.startsWith("B: ")) cleanText = cleanText.substring(3);
        recordMessage(nextId++, "B", cleanText.c_str(), lastRssi);
      }

      Serial.print("RX: ");
      Serial.print(msg);
      Serial.print(" | RSSI: ");
      Serial.println(lastRssi);
    }
  }

  yield();
}
