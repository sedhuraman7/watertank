-- ============================================================
--  WATER TANK IoT — Supabase Database Schema
--  Run this in Supabase SQL Editor (Dashboard → SQL Editor)
-- ============================================================

-- Enable UUID extension
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";

-- ── 1. SENSOR DATA ───────────────────────────────────────────
CREATE TABLE sensor_data (
  id                UUID        DEFAULT uuid_generate_v4() PRIMARY KEY,
  created_at        TIMESTAMPTZ DEFAULT NOW(),
  voltage           NUMERIC(6,1),
  current_amps      NUMERIC(6,2),
  power_w           NUMERIC(8,1),
  water_level_cm    NUMERIC(5,1),
  water_level_pct   INT,
  motor_state       TEXT        CHECK (motor_state IN ('ON','OFF')),
  auto_mode         BOOLEAN     DEFAULT TRUE
);

-- ── 2. MOTOR LOGS ─────────────────────────────────────────────
CREATE TABLE motor_logs (
  id              UUID        DEFAULT uuid_generate_v4() PRIMARY KEY,
  created_at      TIMESTAMPTZ DEFAULT NOW(),
  motor_state     TEXT        CHECK (motor_state IN ('ON','OFF')),
  stop_reason     TEXT,       -- dry_run | overcurrent | auto_tank_full | remote_app | etc.
  runtime_seconds INT         DEFAULT 0
);

-- ── 3. ALERTS ────────────────────────────────────────────────
CREATE TABLE alerts (
  id           UUID        DEFAULT uuid_generate_v4() PRIMARY KEY,
  created_at   TIMESTAMPTZ DEFAULT NOW(),
  type         TEXT        CHECK (type IN ('INFO','FAULT','WARNING')),
  message      TEXT,
  acknowledged BOOLEAN     DEFAULT FALSE
);

-- ── 4. COMMANDS (Flutter → ESP32) ────────────────────────────
CREATE TABLE commands (
  id          UUID        DEFAULT uuid_generate_v4() PRIMARY KEY,
  created_at  TIMESTAMPTZ DEFAULT NOW(),
  action      TEXT,       -- MOTOR_ON | MOTOR_OFF
  mode        TEXT,       -- AUTO | MANUAL
  processed   BOOLEAN     DEFAULT FALSE
);

-- ── 5. ENERGY BILLS (monthly summary) ────────────────────────
CREATE TABLE energy_bills (
  id          UUID    DEFAULT uuid_generate_v4() PRIMARY KEY,
  month       DATE,   -- First day of month e.g. 2025-05-01
  total_kwh   NUMERIC(10,3),
  cost_inr    NUMERIC(10,2),
  unit_rate   NUMERIC(5,2) DEFAULT 6.50, -- ₹/unit — update as needed
  motor_runs  INT     DEFAULT 0,
  total_runtime_sec INT DEFAULT 0
);

-- ── INDEXES for fast queries ──────────────────────────────────
CREATE INDEX idx_sensor_created  ON sensor_data (created_at DESC);
CREATE INDEX idx_motor_created   ON motor_logs  (created_at DESC);
CREATE INDEX idx_alerts_created  ON alerts      (created_at DESC);
CREATE INDEX idx_commands_proc   ON commands    (processed, created_at DESC);

-- ── ROW LEVEL SECURITY ───────────────────────────────────────
ALTER TABLE sensor_data  ENABLE ROW LEVEL SECURITY;
ALTER TABLE motor_logs   ENABLE ROW LEVEL SECURITY;
ALTER TABLE alerts       ENABLE ROW LEVEL SECURITY;
ALTER TABLE commands     ENABLE ROW LEVEL SECURITY;
ALTER TABLE energy_bills ENABLE ROW LEVEL SECURITY;

-- Allow anon key full access (ESP32 uses anon key)
-- In production: restrict to service_role for ESP32 writes
CREATE POLICY "allow_all_sensor"  ON sensor_data  FOR ALL USING (true) WITH CHECK (true);
CREATE POLICY "allow_all_motor"   ON motor_logs   FOR ALL USING (true) WITH CHECK (true);
CREATE POLICY "allow_all_alerts"  ON alerts       FOR ALL USING (true) WITH CHECK (true);
CREATE POLICY "allow_all_cmds"    ON commands     FOR ALL USING (true) WITH CHECK (true);
CREATE POLICY "allow_all_bills"   ON energy_bills FOR ALL USING (true) WITH CHECK (true);

-- ── FUNCTION: calculate monthly energy bill ──────────────────
CREATE OR REPLACE FUNCTION calculate_monthly_bill(target_month DATE)
RETURNS VOID AS $$
DECLARE
  v_kwh       NUMERIC;
  v_runs      INT;
  v_runtime   BIGINT;
  v_rate      NUMERIC := 6.50;
BEGIN
  -- Sum energy from sensor_data for that month
  SELECT
    COALESCE(SUM(power_w * 10.0 / 3600000.0), 0), -- power_w sampled every 10s → Wh
    COUNT(*) FILTER (WHERE motor_state = 'ON')
  INTO v_kwh, v_runs
  FROM sensor_data
  WHERE DATE_TRUNC('month', created_at) = DATE_TRUNC('month', target_month);

  -- Sum motor runtime
  SELECT COALESCE(SUM(runtime_seconds), 0)
  INTO v_runtime
  FROM motor_logs
  WHERE motor_state = 'OFF'
    AND DATE_TRUNC('month', created_at) = DATE_TRUNC('month', target_month);

  INSERT INTO energy_bills (month, total_kwh, cost_inr, unit_rate, motor_runs, total_runtime_sec)
  VALUES (DATE_TRUNC('month', target_month), v_kwh, v_kwh * v_rate, v_rate, v_runs, v_runtime)
  ON CONFLICT (month) DO UPDATE
    SET total_kwh = EXCLUDED.total_kwh,
        cost_inr  = EXCLUDED.cost_inr,
        motor_runs = EXCLUDED.motor_runs,
        total_runtime_sec = EXCLUDED.total_runtime_sec;
END;
$$ LANGUAGE plpgsql;

-- Unique month constraint for billing
ALTER TABLE energy_bills ADD CONSTRAINT unique_month UNIQUE (month);

-- ── REALTIME: enable for commands table ──────────────────────
-- Go to Supabase Dashboard → Database → Replication → enable "commands" table
-- (Cannot be done via SQL, do it in the dashboard UI)

-- ── SAMPLE DATA (optional test) ──────────────────────────────
-- INSERT INTO sensor_data (voltage, current_amps, power_w, water_level_cm, water_level_pct, motor_state)
-- VALUES (230.0, 5.2, 1014.0, 45.0, 55, 'ON');
