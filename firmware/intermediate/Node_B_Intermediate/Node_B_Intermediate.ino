#include <ESP8266WiFi.h>
#include <ESP8266WebServer.h>
#include <SPI.h>
#include <LoRa.h>
#include "wifi_config.h"

#if !defined(NODE_B_WIFI_SSID) || !defined(NODE_B_WIFI_PASSWORD)
#error "Missing NODE_B_WIFI_SSID or NODE_B_WIFI_PASSWORD. Copy wifi_config.example.h to wifi_config.h."
#endif

// ===== SAFE-Z NODE B (INTERMEDIATE STAGE) =====
#define NODE_ID 2
#define NODE_NAME "Node B"

const char* ssid = NODE_B_WIFI_SSID;
const char* password = NODE_B_WIFI_PASSWORD;

// ESP-12 / ESP8266 development-board pins (Original wiring)
// D5 = GPIO14 (SCK)
// D6 = GPIO12 (MISO)
// D7 = GPIO13 (MOSI)
// D1 = GPIO5  (LoRa NSS / CS)
// D0 = GPIO16 (LoRa RESET)
// D2 = GPIO4  (LoRa DIO0)
#define LORA_SS   D1
#define LORA_RST  D0
#define LORA_DIO0 D2

ESP8266WebServer server(80);
bool lora_ok = false;
int16_t lastRssi = 0;
float lastSnr = 0.0;

// Bounded message storage (prevents heap exhaustion while preserving original format)
#define MAX_MSGS 20
struct SimpleMsg {
  uint32_t id;
  char sender[4];   // "A" or "B"
  char text[140];
  int16_t rssi;
  uint32_t timestamp;
};

SimpleMsg msgBuffer[MAX_MSGS];
int msgCount = 0;
uint32_t nextId = 200;

// Global HTML history for original browser UI
String chatHistory = "";

// ===== HELPER: ADD MESSAGE =====
void recordMessage(uint32_t id, const char* sender, const char* text, int16_t rssi) {
  int idx;
  if (msgCount < MAX_MSGS) {
    idx = msgCount++;
  } else {
    // Shift oldest out to keep memory strictly bounded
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

  // Keep original HTML chatHistory clean and bounded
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

// ===== 1. ORIGINAL BROWSER WEB UI =====
void handleRoot() {
  String html = R"rawliteral(
  <!DOCTYPE html>
  <html>
  <head>
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>LoRa Chat - Node B</title>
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
    <h2>LoRa Chat - NODE B</h2>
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
    // PROVEN ORIGINAL TRANSMISSION: "B: " + msg
    LoRa.beginPacket();
    LoRa.print("B: ");
    LoRa.print(msg);
    int result = LoRa.endPacket();

    Serial.println(result == 1 ? "LoRa TX: B: " + msg : "LoRa TX failed");
  } else {
    Serial.println("Cannot send: LoRa is not initialized");
  }

  recordMessage(nextId++, "B", msg.c_str(), 0);
  server.send(200, "text/plain", "OK");
}

// ===== 3. ORIGINAL RETURN CHAT HISTORY =====
void handleGet() {
  server.send(200, "text/html", chatHistory);
}

// ===== 4. SAFE NON-BLOCKING JSON API =====
void handleApiStatus() {
  String json = "{";
  json += "\"nodeId\":2,";
  json += "\"nodeName\":\"Node B\",";
  json += "\"ssid\":\"" + String(ssid) + "\",";
  json += "\"loraReady\":" + String(lora_ok ? "true" : "false") + ",";
  json += "\"frequency\":433000000,";
  json += "\"freeHeap\":" + String(ESP.getFreeHeap()) + ",";
  json += "\"lastRssi\":" + String(lastRssi) + ",";
  json += "\"lastSnr\":" + String(lastSnr, 1);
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
    bool isSosMsg = (strstr(msgBuffer[i].text, "SOS") != NULL);
    json += "\"type\":\"" + String(isSosMsg ? "sos" : "chat") + "\",";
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
      if (start > 0 && end > start) {
        msg = body.substring(start, end);
      }
    }
  }
  if (msg.length() == 0 && server.hasArg("text")) {
    msg = server.arg("text");
  }

  msg.trim();
  if (msg.length() == 0) {
    server.send(400, "application/json", "{\"success\":false,\"error\":\"Empty message\"}");
    return;
  }

  if (lora_ok) {
    LoRa.beginPacket();
    LoRa.print("B: ");
    LoRa.print(msg);
    int res = LoRa.endPacket();
    Serial.println(res == 1 ? "LoRa TX: B: " + msg : "LoRa TX failed");
  }

  uint32_t assignedId = nextId++;
  recordMessage(assignedId, "B", msg.c_str(), 0);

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
  Serial.println("Initializing Wi-Fi and LoRa...");

  WiFi.mode(WIFI_AP);
  bool apStarted = WiFi.softAP(ssid, password);
  Serial.println();
  Serial.println(apStarted ? "Wi-Fi access point started" : "Wi-Fi access point failed");
  Serial.print("Connect to Wi-Fi: ");
  Serial.println(ssid);
  Serial.print("Open this address: http://");
  Serial.println(WiFi.softAPIP());

  // Hardware SPI defaults: SCK=D5, MISO=D6, MOSI=D7
  SPI.begin();
  LoRa.setPins(LORA_SS, LORA_RST, LORA_DIO0);

  // ORIGINAL LORA INITIALIZATION @ 433 MHz (Default library modem settings)
  if (LoRa.begin(433E6)) {
    lora_ok = true;
    Serial.println("LoRa OK at 433 MHz");
  } else {
    lora_ok = false;
    Serial.println("LoRa initialization failed. Check wiring and 3.3 V power.");
  }

  // Endpoints
  server.on("/", handleRoot);
  server.on("/send", handleSend);
  server.on("/get", handleGet);

  server.on("/api/status", HTTP_GET, handleApiStatus);
  server.on("/api/messages", HTTP_GET, handleApiMessages);
  server.on("/api/send", HTTP_POST, handleApiSend);

  server.begin();
  Serial.println("Web server started");
}

// ===== LOOP =====
void loop() {
  server.handleClient();

  if (lora_ok) {
    int packetSize = LoRa.parsePacket();
    if (packetSize) {
      String msg = "";
      while (LoRa.available()) {
        msg += (char)LoRa.read();
      }

      lastRssi = LoRa.packetRssi();
      lastSnr = LoRa.packetSnr();

      // PROVEN ORIGINAL RECEIVE LOGIC: Ignore this node's own packets if received
      if (!msg.startsWith("B: ")) {
        String cleanText = msg;
        if (cleanText.startsWith("A: ")) {
          cleanText = cleanText.substring(3);
        }
        recordMessage(nextId++, "A", cleanText.c_str(), lastRssi);
      }

      Serial.print("RX: ");
      Serial.print(msg);
      Serial.print(" | RSSI: ");
      Serial.println(lastRssi);
    }
  }

  yield();
}
