// ============================================================
//  WATER TANK IoT — Full ESP32 Firmware
//  Hardware: ESP32 + ACS712 + HC-SR04 + Relay + Voltage divider
//  Backend : Supabase REST API
// ============================================================

#include <WiFi.h>
#include <HTTPClient.h>
#include <ArduinoJson.h>
#include <EEPROM.h>

// ── WiFi credentials ─────────────────────────────────────────
const char* WIFI_SSID     = "YOUR_WIFI_SSID";
const char* WIFI_PASSWORD = "YOUR_WIFI_PASSWORD";

// ── Supabase credentials ──────────────────────────────────────
const char* SUPABASE_URL    = "https://drohskjgaakvfbiippib.supabase.co";
const char* SUPABASE_ANON   = "sb_publishable_IxzJX-sWXQintEWVbdN1Rg_CftjiT4b";

// ── Firebase credentials (for GSVBilling sync) ───────────────
const char* FIREBASE_URL    = "https://smart-billing-system-5c276-default-rtdb.firebaseio.com";
const char* HOUSE_ID        = "watertank";


// ── GPIO Pin map ──────────────────────────────────────────────
#define PIN_RELAY         5    // Relay IN (motor ON/OFF)
#define PIN_ACS712        34   // ACS712 analog out (current)
#define PIN_VOLTAGE_DIV   35   // Voltage divider analog out
#define PIN_TRIG          26   // HC-SR04 trigger
#define PIN_ECHO          27   // HC-SR04 echo
#define PIN_LED_STATUS    2    // Onboard LED status blink

// ── Protection thresholds ─────────────────────────────────────
#define CURRENT_DRY_RUN_MIN   1.0   // A — below this = dry run
#define CURRENT_OVERCURRENT   15.0  // A — above this = fault
#define VOLTAGE_LOW           180.0 // V — below this = undervolt
#define VOLTAGE_HIGH          260.0 // V — above this = overvolt
#define TANK_FULL_CM          10.0  // cm from sensor = full
#define TANK_EMPTY_CM         80.0  // cm from sensor = empty
#define TANK_HEIGHT_CM        100.0 // total tank height in cm

// ── ACS712 calibration (30A module) ──────────────────────────
#define ACS712_SENSITIVITY    0.066  // V/A for 30A module
#define ACS712_VREF           1.65   // midpoint voltage at 0A
#define ADC_VREF              3.3
#define ADC_RESOLUTION        4096.0

// ── Timing ───────────────────────────────────────────────────
#define SENSOR_READ_INTERVAL  5000   // ms — read every 5s
#define POST_INTERVAL         10000  // ms — post to Supabase every 10s
#define CMD_CHECK_INTERVAL    3000   // ms — check remote commands every 3s
#define DRY_RUN_CONFIRM_MS    5000   // ms — confirm dry run for 5s before trip

// ── State variables ───────────────────────────────────────────
bool  motorRunning     = false;
bool  autoMode         = true;   // true = auto by tank level, false = manual
float currentAmps      = 0.0;
float voltageAC        = 0.0;
float waterLevelCm     = 0.0;
float waterLevelPct    = 0.0;
unsigned long motorStartTime   = 0;
unsigned long lastSensorRead   = 0;
unsigned long lastPost         = 0;
unsigned long lastCmdCheck     = 0;
unsigned long dryRunStartTime  = 0;
bool  dryRunSuspected  = false;
String stopReason      = "";

// ─────────────────────────────────────────────────────────────
void setup() {
  Serial.begin(115200);
  EEPROM.begin(64);

  pinMode(PIN_RELAY, OUTPUT);
  pinMode(PIN_LED_STATUS, OUTPUT);
  pinMode(PIN_TRIG, OUTPUT);
  pinMode(PIN_ECHO, INPUT);
  digitalWrite(PIN_RELAY, LOW); // motor OFF on boot

  connectWiFi();
  Serial.println("Boot complete — Water Tank IoT ready.");
}

// ─────────────────────────────────────────────────────────────
void loop() {
  unsigned long now = millis();

  // 1) Read sensors
  if (now - lastSensorRead >= SENSOR_READ_INTERVAL) {
    lastSensorRead = now;
    readSensors();
    checkProtection();
    if (autoMode) autoControl();
  }

  // 2) Post data to Supabase
  if (now - lastPost >= POST_INTERVAL) {
    lastPost = now;
    postSensorData();
  }

  // 3) Check remote commands from Supabase
  if (now - lastCmdCheck >= CMD_CHECK_INTERVAL) {
    lastCmdCheck = now;
    checkRemoteCommand();
  }

  // Status LED blink when motor running
  digitalWrite(PIN_LED_STATUS, motorRunning ? (now / 500 % 2) : LOW);
}

// ══════════════════════════════════════════════════════════════
//  SENSOR READING
// ══════════════════════════════════════════════════════════════

void readSensors() {
  currentAmps  = readCurrent();
  voltageAC    = readVoltage();
  waterLevelCm = readUltrasonic();
  waterLevelPct = constrain(
    (TANK_HEIGHT_CM - waterLevelCm) / TANK_HEIGHT_CM * 100.0, 0, 100);

  Serial.printf("[Sensor] Current: %.2fA | Voltage: %.1fV | Level: %.1fcm (%.0f%%)\n",
    currentAmps, voltageAC, waterLevelCm, waterLevelPct);
}

float readCurrent() {
  // Take 50 samples and average for RMS
  long sum = 0;
  for (int i = 0; i < 50; i++) {
    sum += analogRead(PIN_ACS712);
    delayMicroseconds(200);
  }
  float adcAvg  = sum / 50.0;
  float voltage = (adcAvg / ADC_RESOLUTION) * ADC_VREF;
  float amps    = (voltage - ACS712_VREF) / ACS712_SENSITIVITY;
  return abs(amps);
}

float readVoltage() {
  // Voltage divider: 220k + 10k, scale factor = 23
  // AC peak → RMS conversion approximated
  int raw = analogRead(PIN_VOLTAGE_DIV);
  float adcV = (raw / ADC_RESOLUTION) * ADC_VREF;
  float acVoltage = adcV * 23.0 * 0.707; // peak to RMS approx
  return acVoltage;
}

float readUltrasonic() {
  digitalWrite(PIN_TRIG, LOW);
  delayMicroseconds(2);
  digitalWrite(PIN_TRIG, HIGH);
  delayMicroseconds(10);
  digitalWrite(PIN_TRIG, LOW);
  long duration = pulseIn(PIN_ECHO, HIGH, 30000); // timeout 30ms
  float cm = duration * 0.034 / 2.0;
  if (cm <= 0 || cm > 400) cm = waterLevelCm; // use last good reading
  return cm;
}

// ══════════════════════════════════════════════════════════════
//  PROTECTION LOGIC
// ══════════════════════════════════════════════════════════════

void checkProtection() {
  if (!motorRunning) { dryRunSuspected = false; return; }

  // Overcurrent trip — immediate
  if (currentAmps > CURRENT_OVERCURRENT) {
    stopMotor("overcurrent");
    postAlert("FAULT", "Overcurrent detected: " + String(currentAmps, 1) + "A — Motor stopped");
    return;
  }

  // Overvoltage trip — immediate
  if (voltageAC > VOLTAGE_HIGH) {
    stopMotor("overvoltage");
    postAlert("FAULT", "Overvoltage: " + String(voltageAC, 0) + "V — Motor stopped");
    return;
  }

  // Undervoltage trip — immediate
  if (voltageAC < VOLTAGE_LOW && voltageAC > 50.0) { // >50V to ignore 0 reads
    stopMotor("undervoltage");
    postAlert("FAULT", "Undervoltage: " + String(voltageAC, 0) + "V — Motor stopped");
    return;
  }

  // Dry run detection — confirm for 5 seconds before trip
  if (currentAmps < CURRENT_DRY_RUN_MIN) {
    if (!dryRunSuspected) {
      dryRunSuspected  = true;
      dryRunStartTime  = millis();
    } else if (millis() - dryRunStartTime >= DRY_RUN_CONFIRM_MS) {
      stopMotor("dry_run");
      postAlert("FAULT", "Dry run detected — Motor stopped to prevent damage");
      dryRunSuspected = false;
    }
  } else {
    dryRunSuspected = false; // reset if current returns to normal
  }
}

// ══════════════════════════════════════════════════════════════
//  AUTO CONTROL (by tank level)
// ══════════════════════════════════════════════════════════════

void autoControl() {
  if (!motorRunning && waterLevelPct < 20.0) {
    startMotor("auto_low_level");
  } else if (motorRunning && waterLevelPct >= 95.0) {
    stopMotor("auto_tank_full");
    postAlert("INFO", "Tank full (100%) — Motor auto-stopped");
  }
}

// ══════════════════════════════════════════════════════════════
//  MOTOR CONTROL
// ══════════════════════════════════════════════════════════════

void startMotor(String reason) {
  if (motorRunning) return;
  motorRunning  = true;
  motorStartTime = millis();
  stopReason    = "";
  digitalWrite(PIN_RELAY, HIGH);
  Serial.println("[Motor] STARTED — reason: " + reason);
  postMotorEvent("ON", reason, 0);
  postAlert("INFO", "Motor started (" + reason + ")");
}

void stopMotor(String reason) {
  if (!motorRunning) return;
  unsigned long runtime = (millis() - motorStartTime) / 1000;
  motorRunning = false;
  stopReason   = reason;
  digitalWrite(PIN_RELAY, LOW);
  Serial.printf("[Motor] STOPPED — reason: %s | runtime: %lus\n", reason.c_str(), runtime);
  postMotorEvent("OFF", reason, runtime);
}

// ══════════════════════════════════════════════════════════════
//  REMOTE COMMAND (Flutter app → Supabase → ESP32)
// ══════════════════════════════════════════════════════════════

void checkRemoteCommand() {
  if (WiFi.status() != WL_CONNECTED) return;
  HTTPClient http;
  // Fetch latest unprocessed command
  String url = String(SUPABASE_URL)
    + "/rest/v1/commands?processed=eq.false&order=created_at.desc&limit=1";
  http.begin(url);
  http.addHeader("apikey", SUPABASE_ANON);
  http.addHeader("Authorization", "Bearer " + String(SUPABASE_ANON));

  int code = http.GET();
  if (code == 200) {
    String body = http.getString();
    DynamicJsonDocument doc(512);
    deserializeJson(doc, body);
    if (doc.size() > 0) {
      String cmdId     = doc[0]["id"].as<String>();
      String action    = doc[0]["action"].as<String>();
      String modeVal   = doc[0]["mode"].as<String>();

      if (action == "MOTOR_ON")  startMotor("remote_app");
      if (action == "MOTOR_OFF") stopMotor("remote_app");
      if (modeVal == "AUTO")     autoMode = true;
      if (modeVal == "MANUAL")   autoMode = false;

      // Mark command as processed
      markCommandProcessed(cmdId);
    }
  }
  http.end();
}

void markCommandProcessed(String id) {
  HTTPClient http;
  String url = String(SUPABASE_URL) + "/rest/v1/commands?id=eq." + id;
  http.begin(url);
  http.addHeader("apikey", SUPABASE_ANON);
  http.addHeader("Authorization", "Bearer " + String(SUPABASE_ANON));
  http.addHeader("Content-Type", "application/json");
  http.PATCH("{\"processed\":true}");
  http.end();
}

// ══════════════════════════════════════════════════════════════
//  SUPABASE DATA POST
// ══════════════════════════════════════════════════════════════

void postSensorData() {
  if (WiFi.status() != WL_CONNECTED) return;

  // Calculate power (W) and cumulative cost
  float powerW = voltageAC * currentAmps * 0.85; // PF ~0.85

  DynamicJsonDocument doc(512);
  doc["voltage"]       = round(voltageAC * 10) / 10.0;
  doc["current_amps"]  = round(currentAmps * 100) / 100.0;
  doc["power_w"]       = round(powerW * 10) / 10.0;
  doc["water_level_cm"]  = round(waterLevelCm * 10) / 10.0;
  doc["water_level_pct"] = (int)waterLevelPct;
  doc["motor_state"]   = motorRunning ? "ON" : "OFF";
  doc["auto_mode"]     = autoMode;

  String payload;
  serializeJson(doc, payload);
  postToSupabase("/rest/v1/sensor_data", payload);
  
  // -- Sync to Firebase for GSVBilling --
  postToFirebase(payload);
}

void postMotorEvent(String state, String reason, unsigned long runtimeSec) {
  DynamicJsonDocument doc(256);
  doc["motor_state"] = state;
  doc["stop_reason"] = reason;
  doc["runtime_seconds"] = (int)runtimeSec;

  String payload;
  serializeJson(doc, payload);
  postToSupabase("/rest/v1/motor_logs", payload);
}

void postAlert(String type, String message) {
  DynamicJsonDocument doc(256);
  doc["type"]    = type;
  doc["message"] = message;

  String payload;
  serializeJson(doc, payload);
  postToSupabase("/rest/v1/alerts", payload);
  Serial.println("[Alert] " + type + ": " + message);
}

void postToSupabase(String path, String payload) {
  HTTPClient http;
  http.begin(String(SUPABASE_URL) + path);
  http.addHeader("apikey", SUPABASE_ANON);
  http.addHeader("Authorization", "Bearer " + String(SUPABASE_ANON));
  http.addHeader("Content-Type", "application/json");
  http.addHeader("Prefer", "return=minimal");
  int code = http.POST(payload);
  if (code != 201) {
    Serial.printf("[Supabase] POST failed: %d — %s\n", code, path.c_str());
  }
  http.end();
}

void postToFirebase(String payload) {
  HTTPClient http;
  String path = String(FIREBASE_URL) + "/houses/" + HOUSE_ID + "/system_status.json";
  http.begin(path);
  http.addHeader("Content-Type", "application/json");
  
  // Use PUT or PATCH to overwrite the system_status object
  int code = http.PUT(payload);
  if (code != 200) {
    Serial.printf("[Firebase] PUT failed: %d\n", code);
  }
  http.end();
}

// ══════════════════════════════════════════════════════════════
//  WIFI
// ══════════════════════════════════════════════════════════════

void connectWiFi() {
  Serial.print("[WiFi] Connecting to ");
  Serial.println(WIFI_SSID);
  WiFi.begin(WIFI_SSID, WIFI_PASSWORD);
  int tries = 0;
  while (WiFi.status() != WL_CONNECTED && tries < 30) {
    delay(1000);
    Serial.print(".");
    tries++;
  }
  if (WiFi.status() == WL_CONNECTED) {
    Serial.println("\n[WiFi] Connected: " + WiFi.localIP().toString());
  } else {
    Serial.println("\n[WiFi] Failed — running offline mode");
  }
}
