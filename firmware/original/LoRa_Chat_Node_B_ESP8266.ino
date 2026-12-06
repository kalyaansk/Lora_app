#include <ESP8266WiFi.h>
#include <ESP8266WebServer.h>
#include <SPI.h>
#include <LoRa.h>
#include "wifi_config.h"

#if !defined(NODE_B_WIFI_SSID) || !defined(NODE_B_WIFI_PASSWORD)
#error "Missing NODE_B_WIFI_SSID or NODE_B_WIFI_PASSWORD. Copy wifi_config.example.h to wifi_config.h."
#endif

// ===== NODE CONFIGURATION =====
#define NODE_ID 2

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

ESP8266WebServer server(80);
String chatHistory = "";
bool lora_ok = false;

// ===== WEB UI =====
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
    <input id="msg" placeholder="Type message" maxlength="180">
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

// ===== SEND MESSAGE =====
void handleSend() {
  String msg = server.arg("msg");
  msg.trim();

  if (msg.length() == 0) {
    server.send(400, "text/plain", "Empty message");
    return;
  }

  if (lora_ok) {
    LoRa.beginPacket();
    LoRa.print("B: ");
    LoRa.print(msg);
    int result = LoRa.endPacket();
    Serial.println(result == 1 ? "LoRa TX: B: " + msg : "LoRa TX failed");
  } else {
    Serial.println("Cannot send: LoRa is not initialized");
  }

  // Display the locally sent message in Node B's chat
  chatHistory += "<div class='msgB'>B: " + msg + "</div>";
  server.send(200, "text/plain", "OK");
}

// ===== RETURN CHAT HISTORY =====
void handleGet() {
  server.send(200, "text/html", chatHistory);
}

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

  // ESP8266 hardware SPI defaults: SCK=D5, MISO=D6, MOSI=D7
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
  server.begin();
  Serial.println("Web server started");
}

void loop() {
  server.handleClient();

  if (lora_ok) {
    int packetSize = LoRa.parsePacket();
    if (packetSize) {
      String msg = "";
      while (LoRa.available()) {
        msg += (char)LoRa.read();
      }

      // Ignore this node's own packets if received
      if (!msg.startsWith("B: ")) {
        chatHistory += "<div class='msgA'>" + msg + "</div>";
      }

      Serial.print("RX: ");
      Serial.print(msg);
      Serial.print(" | RSSI: ");
      Serial.println(LoRa.packetRssi());
    }
  }

  yield();
}
