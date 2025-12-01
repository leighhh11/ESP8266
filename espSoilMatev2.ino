#include <ESP8266WiFi.h>

// ====== Wi-Fi credentials ======
const char* ssid = "Mama Nelle";
const char* password = "allyouneedisdebayninlife";

// ====== TCP Server ======
const uint8_t MAX_CLIENTS = 5;
WiFiServer server(80); // Port 80 for B4A
WiFiClient clients[MAX_CLIENTS];

// ====== Soil Moisture Sensor ======
#define MOIST_PIN A0   // Soil moisture sensor connected to A0

// Calibration for soil moisture sensor (adjust to your sensor)
const int MOIST_RAW_WET = 300;   // example raw value when wet (adjust)
const int MOIST_RAW_DRY = 1023;  // example raw value when dry

// helper function prototypes
String readSerialLineNonBlocking();
String processTemperatureField(const String &input);
int computeSoilMoisturePercent(int raw);

void setup() {
  Serial.begin(9600);
  delay(200); // small delay for Serial to startup

  Serial.println();
  Serial.println("Starting ESP8266 TCP Server (fixed) ...");
  Serial.print("Connecting to WiFi '");
  Serial.print(ssid);
  Serial.println("' ...");

  WiFi.mode(WIFI_STA);
  WiFi.begin(ssid, password);

  unsigned long wifiStart = millis();
  while (WiFi.status() != WL_CONNECTED) {
    delay(200);
    Serial.print(".");
    // after some time, try to restart connection attempt (non-blocking)
    if (millis() - wifiStart > 15000UL) { // 15s timeout for initial connect
      Serial.println();
      Serial.println("Still not connected. Will keep trying in background...");
      wifiStart = millis();
    }
    yield();
  }

  Serial.println();
  Serial.println("WiFi connected");
  Serial.print("IP Address: ");
  Serial.println(WiFi.localIP());

  server.begin();
  server.setNoDelay(true); // reduce buffering latency
  Serial.println("TCP server started");
}

void loop() {
  // 1) Cleanup disconnected clients
  for (uint8_t i = 0; i < MAX_CLIENTS; i++) {
    if (clients[i] && !clients[i].connected()) {
      clients[i].stop();
      // Serial.println(String("Client slot ") + i + " cleared.");
    }
  }

  // 2) Accept new clients if available
  WiFiClient newClient = server.available();
  if (newClient) {
    bool added = false;
    for (uint8_t i = 0; i < MAX_CLIENTS; i++) {
      if (!clients[i] || !clients[i].connected()) {
        if (clients[i]) clients[i].stop(); // ensure closed
        clients[i] = newClient;
        Serial.println("New client connected.");
        added = true;
        break;
      }
    }
    if (!added) {
      Serial.println("Max clients reached, rejecting.");
      newClient.stop();
    }
  }

  // 3) Read non-blocking serial line (line arrives from Arduino MCU)
  String incomingData = readSerialLineNonBlocking();
  incomingData.trim();

  if (incomingData.length() > 0) {
    // 3a) Process / round temperature fields if present
    incomingData = processTemperatureField(incomingData);

    // 3b) Read soil moisture (raw)
    int moistRaw = analogRead(MOIST_PIN); // 0..1023
    int soilMoisture = computeSoilMoisturePercent(moistRaw);

    // 3c) Build final message (preserve original fields + add MOIST)
    String fullData = incomingData;
    // Make sure we separate fields by semicolon if not already present
    if (fullData.length() > 0 && fullData.charAt(fullData.length()-1) != ';') {
      fullData += ";";
    }
    fullData += " MOIST:" + String(soilMoisture) + "%";

    // 3d) Forward to all connected clients safely
    for (uint8_t i = 0; i < MAX_CLIENTS; i++) {
      if (clients[i] && clients[i].connected()) {
        // send line and yield to avoid watchdog or crashes
        clients[i].println(fullData);
        yield();
        delay(2); // tiny spacing to avoid flooding the network stack
      }
    }

    // Debugging to Serial (not too chatty)
    Serial.println("Forwarded to clients: " + fullData);
  }

  // Optional tiny pause to reduce CPU hogging but keep responsive
  delay(5);
  yield();

  // reconnect WiFi if needed (background)
  if (WiFi.status() != WL_CONNECTED) {
    Serial.println("WiFi disconnected. Attempting reconnect...");
    WiFi.reconnect();
    delay(2000);
  }
}

String readSerialLineNonBlocking() {
  String line = "";
  bool sawAny = false;
  unsigned long start = millis();
  // Read available characters currently in the buffer
  while (Serial.available()) {
    sawAny = true;
    char c = (char)Serial.read();
    // ignore carriage returns
    if (c == '\r') continue;
    if (c == '\n') {
      break; // stop at newline if provided
    }
    line += c;
    // Protect against extremely long lines
    if (line.length() > 1024) break;
  }

  // If nothing was available, return empty string
  if (!sawAny) return "";

  // Trim and return the line (non-blocking)
  line.trim();
  return line;
}


String processTemperatureField(const String &input) {
  if (input.length() == 0) return input;

  String lower = input;
  lower.toLowerCase();

  int idx = lower.indexOf("temp");
  if (idx < 0) {
    // no "temp" substring found, nothing to do
    return input;
  }

  // Find start index of numeric data after the label
  int scanStart = idx;
  // move forward to after the label (skip characters until digit or '-' found)
  int len = input.length();
  int numStart = -1;
  for (int i = scanStart; i < len; i++) {
    char c = input.charAt(i);
    // stop at first digit or minus sign (handle negative temps) or decimal point
    if ((c >= '0' && c <= '9') || c == '-' || c == '.') {
      numStart = i;
      break;
    }
    // also skip a couple chars after 'temp' to find colon/space etc
    if (i - scanStart > 20) break; // safety
  }

  if (numStart < 0) {
    // maybe label exists but no numeric token immediately after - abort
    return input;
  }

  // Extract contiguous numeric token (digits, optional '.', optional '-')
  int numEnd = numStart;
  for (int i = numStart; i < len; i++) {
    char c = input.charAt(i);
    if ((c >= '0' && c <= '9') || c == '.' || c == '-') {
      numEnd = i;
    } else {
      // stop at first non-numeric char after token
      break;
    }
  }
  numEnd++; // make end exclusive

  String numStr = input.substring(numStart, numEnd);
  // Remove stray characters (like degree symbol) that may be attached before or after
  numStr.replace("°", "");
  numStr.replace("C", "");
  numStr.replace("c", "");

  // Convert to float and round
  float t = numStr.toFloat();
  int tC = round(t);

  // Build replacement text (we'll replace the original token with rounded integer + "C")
  String replacement = String(tC) + "C";

  // Construct final string:
  String result = input.substring(0, numStart) + replacement + input.substring(numEnd);
  return result;
}


int computeSoilMoisturePercent(int raw) {
  // Use calibration min/max, avoid reversed mapping issues
  int rawMin = MOIST_RAW_WET;   // e.g., wet ~300
  int rawMax = MOIST_RAW_DRY;   // e.g., dry ~1023

  // Prevent divide-by-zero or inverted range
  if (rawMax == rawMin) rawMax = rawMin + 1;

  // If raw decreases with wetness (typical), map so that:
  // rawMax -> 0% (dry), rawMin -> 100% (wet)
  long percent = map(constrain(raw, 0, 1023), rawMax, rawMin, 0, 100);
  percent = constrain(percent, 0, 100);
  return (int)percent;
}
