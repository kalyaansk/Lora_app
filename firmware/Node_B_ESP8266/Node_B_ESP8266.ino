#include <ESP8266WiFi.h>
#include <ESP8266WebServer.h>
#include <SPI.h>
#include <LoRa.h>
#include "wifi_config.h"

#if !defined(NODE_B_WIFI_SSID) || !defined(NODE_B_WIFI_PASSWORD)
#error "Missing NODE_B_WIFI_SSID or NODE_B_WIFI_PASSWORD. Copy wifi_config.example.h to wifi_config.h."
#endif

// ===== SAFE-Z NODE B CONFIGURATION =====
#define NODE_ID 2
#define NODE_NAME "Node B"
#define MY_SENDER "B"
#define PEER_SENDER "A"

const char* ssid = NODE_B_WIFI_SSID;
const char* password = NODE_B_WIFI_PASSWORD;

// ESP-12 / ESP8266 development-board pins
// D5 = GPIO14 (SCK)
// D6 = GPIO12 (MISO)
// D7 = GPIO13 (MOSI)
// D1 = GPIO5  (LoRa NSS / CS)
// D0 = GPIO16 (LoRa RESET)
// D2 = GPIO4  (LoRa DIO0)
#define LORA_SS   D1
#define LORA_RST  D0
#define LORA_DIO0 D2

// ===== MEMORY-SAFE RING BUFFER SPECIFICATION =====
#define MAX_RING_MESSAGES 25
#define MAX_TEXT_LEN 160

struct MessageRecord {
  uint32_t id;
  char sender[4];         // "A" or "B"
  char text[MAX_TEXT_LEN];
  char type[12];          // "chat", "sos", "location", "ack"
  uint32_t timestampMs;   // relative millis()
  int16_t rssi;
  float snr;
  bool isFromMe;
  bool delivered;         // Confirmed via remote ACK
};

MessageRecord messageRing[MAX_RING_MESSAGES];
int ringCount = 0;
int ringHead = 0;
uint32_t nextMessageId = 200; // Node B IDs start at 200 to prevent collisions

// Retransmission & ACK tracking
uint32_t pendingAckId = 0;
uint32_t pendingAckTime = 0;
uint8_t retryCount = 0;
const uint8_t MAX_RETRIES = 2;
const uint32_t RETRY_INTERVAL_MS = 2800;
char pendingAckPacket[MAX_TEXT_LEN + 32] = "";

// Recent received IDs for duplicate rejection (last 16 IDs)
uint32_t receivedIds[16];
uint8_t receivedIdIndex = 0;

ESP8266WebServer server(80);
bool lora_ok = false;
int16_t lastReceivedRssi = 0;
float lastReceivedSnr = 0.0;

// ===== HELPER: JSON ESCAPING =====
String escapeJson(const char* input) {
  String out = "";
  while (*input) {
    if (*input == '"') out += "\\\"";
    else if (*input == '\\') out += "\\\\";
    else if (*input == '\n') out += "\\n";
    else if (*input == '\r') out += "\\r";
    else if (*input >= 32 && *input <= 126) out += *input;
    input++;
  }
  return out;
}

// ===== RING BUFFER FUNCTIONS =====
void addToRingBuffer(uint32_t id, const char* sender, const char* text, const char* type, bool isFromMe, int16_t rssi, float snr, bool delivered) {
  int targetIndex;
  if (ringCount < MAX_RING_MESSAGES) {
    targetIndex = ringCount;
    ringCount++;
  } else {
    targetIndex = ringHead;
    ringHead = (ringHead + 1) % MAX_RING_MESSAGES;
  }

  messageRing[targetIndex].id = id;
  strncpy(messageRing[targetIndex].sender, sender, sizeof(messageRing[targetIndex].sender) - 1);
  messageRing[targetIndex].sender[sizeof(messageRing[targetIndex].sender) - 1] = '\0';

  strncpy(messageRing[targetIndex].text, text, sizeof(messageRing[targetIndex].text) - 1);
  messageRing[targetIndex].text[sizeof(messageRing[targetIndex].text) - 1] = '\0';

  strncpy(messageRing[targetIndex].type, type, sizeof(messageRing[targetIndex].type) - 1);
  messageRing[targetIndex].type[sizeof(messageRing[targetIndex].type) - 1] = '\0';

  messageRing[targetIndex].timestampMs = millis();
  messageRing[targetIndex].rssi = rssi;
  messageRing[targetIndex].snr = snr;
  messageRing[targetIndex].isFromMe = isFromMe;
  messageRing[targetIndex].delivered = delivered;
}

bool isDuplicate(uint32_t id) {
  for (uint8_t i = 0; i < 16; i++) {
    if (receivedIds[i] == id) return true;
  }
  return false;
}

void recordReceivedId(uint32_t id) {
  receivedIds[receivedIdIndex] = id;
  receivedIdIndex = (receivedIdIndex + 1) % 16;
}

void markMessageDelivered(uint32_t ackId) {
  for (int i = 0; i < ringCount; i++) {
    if (messageRing[i].id == ackId && messageRing[i].isFromMe) {
      messageRing[i].delivered = true;
      Serial.print("[ACK RECEIVED] Message ID ");
      Serial.print(ackId);
      Serial.println(" confirmed delivered to remote node.");
      return;
    }
  }
}

// ===== RADIO TRANSMISSION HELPER =====
bool transmitLoRaPacket(const char* packet) {
  if (!lora_ok) {
    Serial.println("LoRa TX aborted: hardware not initialized");
    return false;
  }
  LoRa.beginPacket();
  LoRa.print(packet);
  int res = LoRa.endPacket();
  return (res == 1);
}

void sendAck(uint32_t targetId) {
  // Format: SAFEZ|0|<SENDER>|ACK|<TARGET_ID>
  char ackPkt[36];
  snprintf(ackPkt, sizeof(ackPkt), "SAFEZ|0|%s|ACK|%u", MY_SENDER, targetId);
  delay(120); // Brief radio turnaround delay
  transmitLoRaPacket(ackPkt);
  Serial.print("[ACK SENT] Acknowledged packet ID ");
  Serial.println(targetId);
}

// ===== JSON API ENDPOINTS =====

// 1. GET /api/status
void handleApiStatus() {
  String json = "{";
  json += "\"nodeId\":" + String(NODE_ID) + ",";
  json += "\"nodeName\":\"" + String(NODE_NAME) + "\",";
  json += "\"ssid\":\"" + String(ssid) + "\",";
  json += "\"loraReady\":" + String(lora_ok ? "true" : "false") + ",";
  json += "\"frequency\":433000000,";
  json += "\"freeHeap\":" + String(ESP.getFreeHeap()) + ",";
  json += "\"lastRssi\":" + String(lastReceivedRssi) + ",";
  json += "\"lastSnr\":" + String(lastReceivedSnr, 1) + ",";
  json += "\"uptimeMs\":" + String(millis());
  json += "}";

  server.send(200, "application/json", json);
}

// 2. GET /api/messages?since={id}
void handleApiMessages() {
  uint32_t sinceId = 0;
  if (server.hasArg("since")) {
    sinceId = server.arg("since").toInt();
  }

  String json = "[";
  bool first = true;

  for (int i = 0; i < ringCount; i++) {
    int idx = (ringHead + i) % MAX_RING_MESSAGES;
    if (idx >= ringCount && ringCount < MAX_RING_MESSAGES) continue;

    if (messageRing[idx].id > sinceId) {
      if (!first) json += ",";
      first = false;

      json += "{";
      json += "\"id\":" + String(messageRing[idx].id) + ",";
      json += "\"sender\":\"" + String(messageRing[idx].sender) + "\",";
      json += "\"text\":\"" + escapeJson(messageRing[idx].text) + "\",";
      json += "\"type\":\"" + String(messageRing[idx].type) + "\",";
      json += "\"timestamp\":" + String(messageRing[idx].timestampMs) + ",";
      json += "\"status\":\"" + String(messageRing[idx].delivered ? "delivered" : "sent") + "\",";
      json += "\"delivered\":" + String(messageRing[idx].delivered ? "true" : "false") + ",";
      if (!messageRing[idx].isFromMe) {
        json += "\"rssi\":" + String(messageRing[idx].rssi) + ",";
        json += "\"snr\":" + String(messageRing[idx].snr, 1) + ",";
      }
      json += "\"isFromMe\":" + String(messageRing[idx].isFromMe ? "true" : "false");
      json += "}";
    }
  }
  json += "]";

  server.send(200, "application/json", json);
}

// 3. POST /api/send
void handleApiSend() {
  String text = "";
  String type = "chat";

  if (server.hasArg("plain")) {
    String body = server.arg("plain");
    // Lightweight JSON field extraction
    int textIdx = body.indexOf("\"text\"");
    if (textIdx != -1) {
      int start = body.indexOf("\"", textIdx + 6) + 1;
      int end = body.indexOf("\"", start);
      if (start > 0 && end > start) {
        text = body.substring(start, end);
      }
    }
    int typeIdx = body.indexOf("\"type\"");
    if (typeIdx != -1) {
      int start = body.indexOf("\"", typeIdx + 6) + 1;
      int end = body.indexOf("\"", start);
      if (start > 0 && end > start) {
        type = body.substring(start, end);
      }
    }
  }

  // Fallback to form/query parameters
  if (text.length() == 0 && server.hasArg("text")) {
    text = server.arg("text");
  }
  if (server.hasArg("type")) {
    type = server.arg("type");
  }

  text.trim();
  if (text.length() == 0) {
    server.send(400, "application/json", "{\"success\":false,\"error\":\"Empty message\"}");
    return;
  }
  if (text.length() > MAX_TEXT_LEN - 1) {
    text = text.substring(0, MAX_TEXT_LEN - 1);
  }

  uint32_t assignedId = nextMessageId++;

  // Add to local ring buffer as unconfirmed (delivered = false)
  addToRingBuffer(assignedId, MY_SENDER, text.c_str(), type.c_str(), true, 0, 0.0, false);

  // Construct radio packet: SAFEZ|<ID>|<SENDER>|<TYPE>|<PAYLOAD>
  char pkt[MAX_TEXT_LEN + 32];
  snprintf(pkt, sizeof(pkt), "SAFEZ|%u|%s|%s|%s", assignedId, MY_SENDER, type.c_str(), text.c_str());

  bool txOk = transmitLoRaPacket(pkt);

  if (txOk) {
    // Setup ACK tracking for retransmission
    pendingAckId = assignedId;
    pendingAckTime = millis();
    retryCount = 0;
    strncpy(pendingAckPacket, pkt, sizeof(pendingAckPacket) - 1);
    pendingAckPacket[sizeof(pendingAckPacket) - 1] = '\0';

    Serial.print("[TX OK] Dispatched ID ");
    Serial.print(assignedId);
    Serial.print(": ");
    Serial.println(text);

    String resp = "{\"success\":true,\"msgId\":" + String(assignedId) + ",\"status\":\"QUEUED_TX\"}";
    server.send(200, "application/json", resp);
  } else {
    Serial.println("[TX FAILED] Could not send LoRa packet");
    server.send(500, "application/json", "{\"success\":false,\"error\":\"LoRa TX failed\"}");
  }
}

// ===== BROWSER UI & BACKWARDS COMPATIBILITY =====
void handleRoot() {
  String html = R"rawliteral(
  <!DOCTYPE html>
  <html>
  <head>
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>SafeZ LoRa Chat - Node B</title>
    <style>
      body { font-family: -apple-system, sans-serif; background:#121212; color:#fff; margin:16px; }
      .header { display:flex; justify-content:space-between; align-items:center; }
      .badge { background:#1e1e1e; border:1px solid #333; padding:4px 10px; border-radius:12px; font-size:12px; }
      .chat { max-height:360px; overflow-y:auto; border:1px solid #333; border-radius:12px; padding:12px; margin:12px 0; background:#1a1a1a; }
      .msgA { color:#00E676; margin:8px 0; font-size:14px; }
      .msgB { color:#00B0FF; margin:8px 0; font-size:14px; }
      .meta { font-size:10px; color:#888; }
      .ack { color:#00B0FF; font-weight:bold; }
      input { width:70%; max-width:400px; padding:12px; border-radius:20px; border:1px solid #444; background:#222; color:#fff; box-sizing:border-box; }
      button { padding:12px 20px; border-radius:20px; border:none; background:#00B0FF; color:#000; font-weight:bold; cursor:pointer; }
    </style>
  </head>
  <body>
    <div class="header">
      <h2>SafeZ — Node B</h2>
      <div class="badge" id="rfBadge">433 MHz</div>
    </div>
    <div class="chat" id="chat"></div>
    <input id="msg" placeholder="Type message over LoRa..." maxlength="140">
    <button onclick="sendMsg()">Send</button>
    <script>
      function loadChat() {
        fetch('/get').then(r => r.text()).then(data => {
          const box = document.getElementById('chat');
          box.innerHTML = data;
          box.scrollTop = box.scrollHeight;
        }).catch(() => {});
      }
      function sendMsg() {
        const input = document.getElementById('msg');
        const m = input.value.trim();
        if (!m) return;
        fetch('/send?msg=' + encodeURIComponent(m))
          .then(() => loadChat())
          .catch(() => {});
        input.value = '';
      }
      setInterval(loadChat, 1500);
      loadChat();
    </script>
  </body>
  </html>
  )rawliteral";

  server.send(200, "text/html", html);
}

void handleLegacySend() {
  String msg = server.arg("msg");
  msg.trim();
  if (msg.length() == 0) {
    server.send(400, "text/plain", "Empty message");
    return;
  }

  uint32_t assignedId = nextMessageId++;
  addToRingBuffer(assignedId, MY_SENDER, msg.c_str(), "chat", true, 0, 0.0, false);

  char pkt[MAX_TEXT_LEN + 32];
  snprintf(pkt, sizeof(pkt), "SAFEZ|%u|%s|CHAT|%s", assignedId, MY_SENDER, msg.c_str());

  bool ok = transmitLoRaPacket(pkt);
  if (ok) {
    pendingAckId = assignedId;
    pendingAckTime = millis();
    retryCount = 0;
    strncpy(pendingAckPacket, pkt, sizeof(pendingAckPacket) - 1);
  }

  server.send(200, "text/plain", "OK");
}

void handleLegacyGet() {
  String html = "";
  for (int i = 0; i < ringCount; i++) {
    int idx = (ringHead + i) % MAX_RING_MESSAGES;
    if (idx >= ringCount && ringCount < MAX_RING_MESSAGES) continue;

    if (strcmp(messageRing[idx].sender, "B") == 0) {
      html += "<div class='msgB'>B: " + String(messageRing[idx].text);
      if (messageRing[idx].delivered) html += " <span class='ack'>&#10003;&#10003;</span>";
      html += "</div>";
    } else {
      html += "<div class='msgA'>A: " + String(messageRing[idx].text) + "</div>";
    }
  }
  server.send(200, "text/html", html);
}

// ===== SETUP & INITIALIZATION =====
void setup() {
  Serial.begin(115200);
  delay(1000);

  Serial.println();
  Serial.println("=========================================");
  Serial.println("   SAFEZ NODE B — LORA MESH FIRMWARE   ");
  Serial.println("=========================================");
  Serial.print("Reset reason: ");
  Serial.println(ESP.getResetReason());

  WiFi.mode(WIFI_AP);
  bool apStarted = WiFi.softAP(ssid, password);
  Serial.println(apStarted ? "[WIFI] Access point started" : "[WIFI] AP start failed");
  Serial.print("[WIFI] SSID: ");
  Serial.println(ssid);
  Serial.print("[WIFI] IP: http://");
  Serial.println(WiFi.softAPIP());

  // Hardware SPI & LoRa setup
  SPI.begin();
  LoRa.setPins(LORA_SS, LORA_RST, LORA_DIO0);

  if (LoRa.begin(433E6)) {
    lora_ok = true;
    LoRa.setTxPower(20);          // Max legal transmit power for emergency mesh
    LoRa.setSpreadingFactor(7);   // SF7 balanced range and throughput
    LoRa.setSignalBandwidth(125E3);
    LoRa.setCodingRate4(5);
    Serial.println("[LORA] Semtech SX1278 initialized @ 433 MHz OK");
  } else {
    lora_ok = false;
    Serial.println("[LORA] Initialization failed! Check 3.3V power and SPI wiring.");
  }

  // Register Web & JSON API endpoints
  server.on("/", handleRoot);
  server.on("/send", handleLegacySend);
  server.on("/get", handleLegacyGet);

  server.on("/api/status", HTTP_GET, handleApiStatus);
  server.on("/api/messages", HTTP_GET, handleApiMessages);
  server.on("/api/send", HTTP_POST, handleApiSend);

  server.begin();
  Serial.println("[HTTP] REST API and Web server ready on port 80");
}

// ===== MAIN RUNTIME LOOP =====
void loop() {
  server.handleClient();

  // 1. Process Incoming LoRa Packets
  if (lora_ok) {
    int packetSize = LoRa.parsePacket();
    if (packetSize) {
      String rawPacket = "";
      while (LoRa.available()) {
        rawPacket += (char)LoRa.read();
      }

      int16_t rssi = LoRa.packetRssi();
      float snr = LoRa.packetSnr();
      lastReceivedRssi = rssi;
      lastReceivedSnr = snr;

      // Protocol Parse: SAFEZ|<ID>|<SENDER>|<TYPE>|<PAYLOAD>
      if (rawPacket.startsWith("SAFEZ|")) {
        int firstPipe = rawPacket.indexOf('|');
        int secondPipe = rawPacket.indexOf('|', firstPipe + 1);
        int thirdPipe = rawPacket.indexOf('|', secondPipe + 1);
        int fourthPipe = rawPacket.indexOf('|', thirdPipe + 1);

        if (secondPipe != -1 && thirdPipe != -1 && fourthPipe != -1) {
          uint32_t pktId = rawPacket.substring(firstPipe + 1, secondPipe).toInt();
          String sender = rawPacket.substring(secondPipe + 1, thirdPipe);
          String pktType = rawPacket.substring(thirdPipe + 1, fourthPipe);
          String payload = rawPacket.substring(fourthPipe + 1);

          // Case A: Received an ACK packet
          if (pktType.equalsIgnoreCase("ACK")) {
            uint32_t ackedId = payload.toInt();
            markMessageDelivered(ackedId);
            if (pendingAckId == ackedId) {
              pendingAckId = 0; // Clear retry queue
            }
          }
          // Case B: Received an Incoming Data Packet (from Peer A)
          else if (!sender.equalsIgnoreCase(MY_SENDER)) {
            Serial.print("[RX PACKET] From ");
            Serial.print(sender);
            Serial.print(" | ID: ");
            Serial.print(pktId);
            Serial.print(" | RSSI: ");
            Serial.print(rssi);
            Serial.print(" dBm | SNR: ");
            Serial.print(snr);
            Serial.print(" dB | Content: ");
            Serial.println(payload);

            // Send immediate radio ACK back to Node A
            sendAck(pktId);

            // Deduplication: Only store if not previously recorded
            if (!isDuplicate(pktId)) {
              recordReceivedId(pktId);
              addToRingBuffer(pktId, sender.c_str(), payload.c_str(), pktType.c_str(), false, rssi, snr, true);
            } else {
              Serial.println("[DEDUP] Duplicate packet discarded from buffer; ACK resent.");
            }
          }
        }
      }
    }
  }

  // 2. Bounded Retransmission for Pending Unacknowledged Packets
  if (pendingAckId != 0 && (millis() - pendingAckTime > RETRY_INTERVAL_MS)) {
    if (retryCount < MAX_RETRIES) {
      retryCount++;
      pendingAckTime = millis();
      Serial.print("[RETRY ");
      Serial.print(retryCount);
      Serial.print("/");
      Serial.print(MAX_RETRIES);
      Serial.print("] Re-transmitting packet ID ");
      Serial.println(pendingAckId);
      transmitLoRaPacket(pendingAckPacket);
    } else {
      Serial.print("[DELIVERY TIMEOUT] Packet ID ");
      Serial.print(pendingAckId);
      Serial.println(" failed to receive remote ACK after max retries.");
      pendingAckId = 0; // Abandon retries to prevent blocking
    }
  }

  yield();
}
