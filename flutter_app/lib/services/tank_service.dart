// ============================================================
//  TankService — central state, Supabase Realtime listener
// ============================================================

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SensorData {
  final double voltage;
  final double currentAmps;
  final double powerW;
  final double waterLevelPct;
  final String motorState;
  final bool autoMode;
  final DateTime createdAt;

  SensorData({
    required this.voltage,
    required this.currentAmps,
    required this.powerW,
    required this.waterLevelPct,
    required this.motorState,
    required this.autoMode,
    required this.createdAt,
  });

  factory SensorData.fromMap(Map<String, dynamic> m) => SensorData(
        voltage:       (m['voltage'] ?? 0).toDouble(),
        currentAmps:   (m['current_amps'] ?? 0).toDouble(),
        powerW:        (m['power_w'] ?? 0).toDouble(),
        waterLevelPct: (m['water_level_pct'] ?? 0).toDouble(),
        motorState:    m['motor_state'] ?? 'OFF',
        autoMode:      m['auto_mode'] ?? true,
        createdAt:     DateTime.parse(m['created_at']),
      );
}

class MotorLog {
  final String motorState;
  final String stopReason;
  final int runtimeSeconds;
  final DateTime createdAt;

  MotorLog({
    required this.motorState,
    required this.stopReason,
    required this.runtimeSeconds,
    required this.createdAt,
  });

  factory MotorLog.fromMap(Map<String, dynamic> m) => MotorLog(
        motorState:     m['motor_state'] ?? '',
        stopReason:     m['stop_reason'] ?? '',
        runtimeSeconds: m['runtime_seconds'] ?? 0,
        createdAt:      DateTime.parse(m['created_at']),
      );

  String get runtimeFormatted {
    final m = runtimeSeconds ~/ 60;
    final s = runtimeSeconds % 60;
    return m > 0 ? '${m}m ${s}s' : '${s}s';
  }
}

class AlertItem {
  final String id;
  final String type;
  final String message;
  final bool acknowledged;
  final DateTime createdAt;

  AlertItem({
    required this.id,
    required this.type,
    required this.message,
    required this.acknowledged,
    required this.createdAt,
  });

  factory AlertItem.fromMap(Map<String, dynamic> m) => AlertItem(
        id:           m['id'] ?? '',
        type:         m['type'] ?? 'INFO',
        message:      m['message'] ?? '',
        acknowledged: m['acknowledged'] ?? false,
        createdAt:    DateTime.parse(m['created_at']),
      );
}

// ─────────────────────────────────────────────────────────────

class TankService extends ChangeNotifier {
  final _sb = Supabase.instance.client;

  SensorData? latestSensor;
  List<SensorData> sensorHistory = [];
  List<MotorLog> motorLogs       = [];
  List<AlertItem> alerts         = [];
  Map<String, dynamic>? energyBill;

  bool loading = true;
  String? error;

  RealtimeChannel? _channel;

  // ── Start listening to Supabase Realtime ─────────────────
  void startListening() {
    _loadInitialData();

    _channel = _sb.channel('db-changes')
      .onPostgresChanges(
        event: PostgresChangeEvent.insert,
        schema: 'public',
        table: 'sensor_data',
        callback: (payload) {
          final data = SensorData.fromMap(payload.newRecord);
          latestSensor = data;
          sensorHistory.insert(0, data);
          if (sensorHistory.length > 200) sensorHistory.removeLast();
          notifyListeners();
        },
      )
      .onPostgresChanges(
        event: PostgresChangeEvent.insert,
        schema: 'public',
        table: 'alerts',
        callback: (payload) {
          alerts.insert(0, AlertItem.fromMap(payload.newRecord));
          notifyListeners();
        },
      )
      .onPostgresChanges(
        event: PostgresChangeEvent.insert,
        schema: 'public',
        table: 'motor_logs',
        callback: (payload) {
          motorLogs.insert(0, MotorLog.fromMap(payload.newRecord));
          notifyListeners();
        },
      )
      .subscribe();
  }

  Future<void> _loadInitialData() async {
    try {
      loading = true;
      notifyListeners();

      // Latest sensor
      final s = await _sb.from('sensor_data')
          .select().order('created_at', ascending: false).limit(1);
      if (s.isNotEmpty) latestSensor = SensorData.fromMap(s.first);

      // Sensor history for charts (last 50 readings)
      final hist = await _sb.from('sensor_data')
          .select().order('created_at', ascending: false).limit(50);
      sensorHistory = hist.map((r) => SensorData.fromMap(r)).toList();

      // Motor logs
      final ml = await _sb.from('motor_logs')
          .select().order('created_at', ascending: false).limit(30);
      motorLogs = ml.map((r) => MotorLog.fromMap(r)).toList();

      // Alerts
      final al = await _sb.from('alerts')
          .select().order('created_at', ascending: false).limit(50);
      alerts = al.map((r) => AlertItem.fromMap(r)).toList();

      // Current month energy bill
      final now = DateTime.now();
      final billMonth = '${now.year}-${now.month.toString().padLeft(2,'0')}-01';
      final bill = await _sb.from('energy_bills')
          .select().eq('month', billMonth).maybeSingle();
      energyBill = bill;

      loading = false;
      error = null;
    } catch (e) {
      error = e.toString();
      loading = false;
    }
    notifyListeners();
  }

  // ── Send command to ESP32 via Supabase ───────────────────
  Future<void> sendMotorCommand(String action) async {
    await _sb.from('commands').insert({
      'action': action,   // MOTOR_ON | MOTOR_OFF
      'processed': false,
    });
  }

  Future<void> setMode(String mode) async {
    await _sb.from('commands').insert({
      'mode': mode,       // AUTO | MANUAL
      'processed': false,
    });
  }

  Future<void> acknowledgeAlert(String id) async {
    await _sb.from('alerts').update({'acknowledged': true}).eq('id', id);
    final idx = alerts.indexWhere((a) => a.id == id);
    if (idx != -1) {
      alerts[idx] = AlertItem(
        id: alerts[idx].id, type: alerts[idx].type,
        message: alerts[idx].message, acknowledged: true,
        createdAt: alerts[idx].createdAt,
      );
      notifyListeners();
    }
  }

  Future<void> refresh() => _loadInitialData();

  @override
  void dispose() {
    _channel?.unsubscribe();
    super.dispose();
  }
}
