# Water Tank IoT — Complete Setup Guide
## Stack: ESP32 + Supabase + Flutter + Vercel + FCM + Telegram

---

## STEP 1 — Hardware Wiring

```
230V AC Line ──────────────────────────────────────────────────
│                                                              │
├── SMPS (HLK-5M05)                                          Motor
│   └── 5V DC ── AMS1117 ── 3.3V ── ESP32 3V3 pin           │
│                                                             │
├── MOV (275V) ────────── across L and N (surge protection)  │
│                                                             │
├── Relay COM+NO ─────────────────────────────────────────────┘
│   Relay IN ── GPIO5 (ESP32)
│   Relay VCC ── 5V
│   Relay GND ── GND
│
├── ACS712 (30A module)
│   ACS712 IP+ IP- ── in series with Motor Line (L)
│   ACS712 OUT ── GPIO34 (ESP32 ADC)
│   ACS712 VCC ── 3.3V, GND ── GND
│
├── Voltage Divider (220kΩ + 10kΩ)
│   220kΩ ── AC Line (via rectifier/bridge)
│   Junction ── GPIO35 (ESP32 ADC)
│   10kΩ ── GND
│
└── HC-SR04
    VCC ── 5V
    GND ── GND
    TRIG ── GPIO26
    ECHO ── GPIO27 (via voltage divider 1kΩ+2kΩ — 5V to 3.3V)
```

### Safety notes:
- Always use optocoupler (PC817) between relay and ESP32
- Double insulate all 230V connections
- Use 3A fuse on mains side
- Test with 12V DC first before connecting to mains

---

## STEP 2 — Supabase Setup

1. Go to https://supabase.com → Create new project
2. Note your Project URL and anon key (Settings → API)
3. Go to SQL Editor → paste `supabase/schema.sql` → Run
4. Go to Database → Replication → Enable `commands` table for Realtime
5. Go to Edge Functions → Create `send_notification` → paste the function code
6. Add secrets in Edge Functions dashboard:
   - `FCM_SERVER_KEY` = Firebase server key
   - `TELEGRAM_BOT_TOKEN` = your bot token
   - `TELEGRAM_CHAT_ID` = your chat ID
7. Set up Database Webhook:
   - Table: `alerts`, Event: INSERT
   - URL: your edge function URL

---

## STEP 3 — ESP32 Firmware Upload

1. Install Arduino IDE (https://arduino.cc)
2. Add ESP32 board: Preferences → Additional URLs →
   `https://raw.githubusercontent.com/espressif/arduino-esp32/gh-pages/package_esp32_index.json`
3. Install libraries from Library Manager:
   - ArduinoJson by Benoit Blanchon
   - (WiFi, HTTPClient are built-in)
4. Open `esp32/water_tank_firmware.ino`
5. Fill in:
   - `WIFI_SSID` and `WIFI_PASSWORD`
   - `SUPABASE_URL` (from Supabase settings)
   - `SUPABASE_ANON` (from Supabase settings)
6. Select Board: ESP32 Dev Module, Port: your COM port
7. Upload → Open Serial Monitor at 115200 baud to verify

---

## STEP 4 — Firebase Setup (for push notifications)

1. Go to https://console.firebase.google.com
2. Create new project → Add Android/iOS app
3. Download `google-services.json` → place in `flutter_app/android/app/`
4. Get Server Key: Project Settings → Cloud Messaging → Server key
5. Add server key to Supabase Edge Function secrets as `FCM_SERVER_KEY`

---

## STEP 5 — Telegram Bot Setup

1. Open Telegram → search @BotFather → `/newbot`
2. Name your bot → get the token
3. Add token to Supabase secrets as `TELEGRAM_BOT_TOKEN`
4. Get chat ID:
   - Send a message to your bot
   - Open: `https://api.telegram.org/bot<TOKEN>/getUpdates`
   - Find `chat.id` in the response
5. Add chat ID to Supabase secrets as `TELEGRAM_CHAT_ID`

---

## STEP 6 — Flutter App Setup

```bash
# Install Flutter: https://flutter.dev/docs/get-started/install

cd flutter_app
flutter pub get

# Update lib/main.dart with your Supabase URL and anon key
# Place google-services.json in android/app/

flutter run   # for development
flutter build apk --release   # for production APK
```

---

## STEP 7 — Vercel Web Dashboard (optional)

```bash
npm install -g vercel
cd vercel_api
vercel login
vercel deploy
```

Set environment variables in Vercel dashboard:
- `SUPABASE_URL`
- `SUPABASE_SERVICE_KEY` (use service_role key, NOT anon)

---

## PIN SUMMARY TABLE

| Component          | ESP32 Pin | Notes                        |
|--------------------|-----------|------------------------------|
| Relay IN           | GPIO 5    | via optocoupler recommended  |
| ACS712 OUT         | GPIO 34   | ADC1 channel 6               |
| Voltage divider    | GPIO 35   | ADC1 channel 7               |
| HC-SR04 TRIG       | GPIO 26   |                              |
| HC-SR04 ECHO       | GPIO 27   | via 1k+2k divider (5V→3.3V) |
| Status LED         | GPIO 2    | built-in LED                 |

---

## PROTECTION THRESHOLDS (adjust in firmware)

| Protection         | Threshold         | Action           |
|--------------------|-------------------|------------------|
| Dry run            | Current < 1.0 A   | Stop motor       |
| Overcurrent        | Current > 15.0 A  | Stop motor       |
| Undervoltage       | Voltage < 180 V   | Stop motor       |
| Overvoltage        | Voltage > 260 V   | Stop motor       |
| Tank full (auto)   | Level > 95%       | Stop motor       |
| Tank empty (auto)  | Level < 20%       | Start motor      |

---

## ESTIMATED COST

| Item                    | Approx Cost |
|-------------------------|-------------|
| ESP32 DevKit            | ₹450        |
| ACS712 30A module       | ₹120        |
| HC-SR04 ultrasonic      | ₹80         |
| 5V relay module         | ₹60         |
| HLK-5M05 SMPS           | ₹200        |
| MOV, fuses, resistors   | ₹100        |
| PCB / enclosure         | ₹300        |
| **Total hardware**      | **~₹1310**  |
| Supabase (free tier)    | ₹0          |
| Vercel (free tier)      | ₹0          |
| Firebase (free tier)    | ₹0          |
| **Total software**      | **₹0**      |
