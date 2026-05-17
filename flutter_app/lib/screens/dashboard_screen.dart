// ============================================================
//  Dashboard Screen — live status, tank level gauge, sensor cards
// ============================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:percent_indicator/percent_indicator.dart';
import 'package:timeago/timeago.dart' as timeago;
import '../services/tank_service.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final svc = context.watch<TankService>();
    final sensor = svc.latestSensor;
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Water Tank'),
        centerTitle: false,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: svc.refresh,
          ),
        ],
      ),
      body: svc.loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: svc.refresh,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // ── Motor status banner ─────────────────────
                  _MotorStatusBanner(
                    isOn: sensor?.motorState == 'ON',
                    autoMode: sensor?.autoMode ?? true,
                  ),
                  const SizedBox(height: 16),

                  // ── Tank level gauge ────────────────────────
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          Text('Tank Level',
                              style: Theme.of(context).textTheme.titleMedium),
                          const SizedBox(height: 16),
                          CircularPercentIndicator(
                            radius: 90,
                            lineWidth: 14,
                            percent: (sensor?.waterLevelPct ?? 0) / 100,
                            center: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${sensor?.waterLevelPct.toStringAsFixed(0) ?? '0'}%',
                                  style: Theme.of(context).textTheme.headlineMedium
                                      ?.copyWith(fontWeight: FontWeight.bold),
                                ),
                                Text(
                                  _levelLabel(sensor?.waterLevelPct ?? 0),
                                  style: TextStyle(
                                    color: _levelColor(sensor?.waterLevelPct ?? 0, cs),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                            progressColor: _levelColor(sensor?.waterLevelPct ?? 0, cs),
                            backgroundColor: cs.surfaceVariant,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // ── Sensor cards row ────────────────────────
                  Row(
                    children: [
                      Expanded(
                        child: _SensorCard(
                          label: 'Voltage',
                          value: '${sensor?.voltage.toStringAsFixed(0) ?? '--'} V',
                          icon: Icons.bolt,
                          color: cs.primary,
                          status: _voltageStatus(sensor?.voltage ?? 0),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _SensorCard(
                          label: 'Current',
                          value: '${sensor?.currentAmps.toStringAsFixed(2) ?? '--'} A',
                          icon: Icons.electrical_services,
                          color: cs.tertiary,
                          status: sensor?.motorState == 'ON' ? 'Running' : 'Idle',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  Row(
                    children: [
                      Expanded(
                        child: _SensorCard(
                          label: 'Power',
                          value: '${sensor?.powerW.toStringAsFixed(0) ?? '--'} W',
                          icon: Icons.power,
                          color: Colors.orange,
                          status: sensor?.motorState == 'ON' ? 'Active' : 'Standby',
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _SensorCard(
                          label: 'Last update',
                          value: sensor != null
                              ? timeago.format(sensor.createdAt)
                              : '--',
                          icon: Icons.access_time,
                          color: cs.secondary,
                          status: 'Live',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // ── Recent motor logs ───────────────────────
                  Text('Recent Activity',
                      style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 8),
                  ...svc.motorLogs.take(5).map((log) => _MotorLogTile(log: log)),
                ],
              ),
            ),
    );
  }

  String _levelLabel(double pct) {
    if (pct >= 90) return 'Full';
    if (pct >= 50) return 'Good';
    if (pct >= 20) return 'Low';
    return 'Critical';
  }

  Color _levelColor(double pct, ColorScheme cs) {
    if (pct >= 70) return Colors.green;
    if (pct >= 30) return Colors.orange;
    return Colors.red;
  }

  String _voltageStatus(double v) {
    if (v < 180) return 'Low!';
    if (v > 260) return 'High!';
    if (v == 0) return '--';
    return 'Normal';
  }
}

// ── Motor status banner ───────────────────────────────────────
class _MotorStatusBanner extends StatelessWidget {
  final bool isOn;
  final bool autoMode;
  const _MotorStatusBanner({required this.isOn, required this.autoMode});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        color: isOn ? Colors.green.shade50 : Colors.grey.shade100,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isOn ? Colors.green : Colors.grey.shade300,
          width: 1.5,
        ),
      ),
      child: Row(
        children: [
          Icon(Icons.circle,
              color: isOn ? Colors.green : Colors.grey,
              size: 14),
          const SizedBox(width: 10),
          Text(
            isOn ? 'Motor Running' : 'Motor Stopped',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: isOn ? Colors.green.shade800 : Colors.grey.shade700,
              fontSize: 16,
            ),
          ),
          const Spacer(),
          Chip(
            label: Text(autoMode ? 'Auto' : 'Manual',
                style: const TextStyle(fontSize: 12)),
            backgroundColor: autoMode
                ? Colors.blue.shade50
                : Colors.purple.shade50,
          ),
        ],
      ),
    );
  }
}

// ── Sensor card ───────────────────────────────────────────────
class _SensorCard extends StatelessWidget {
  final String label, value, status;
  final IconData icon;
  final Color color;

  const _SensorCard({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    required this.status,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: color, size: 18),
                const SizedBox(width: 6),
                Text(label,
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: Colors.grey)),
              ],
            ),
            const SizedBox(height: 8),
            Text(value,
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 2),
            Text(status,
                style: TextStyle(fontSize: 11, color: color)),
          ],
        ),
      ),
    );
  }
}

// ── Motor log tile ────────────────────────────────────────────
class _MotorLogTile extends StatelessWidget {
  final MotorLog log;
  const _MotorLogTile({required this.log});

  @override
  Widget build(BuildContext context) {
    final isOn = log.motorState == 'ON';
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        backgroundColor: isOn ? Colors.green.shade100 : Colors.grey.shade200,
        child: Icon(
          isOn ? Icons.play_arrow : Icons.stop,
          color: isOn ? Colors.green : Colors.grey,
          size: 18,
        ),
      ),
      title: Text(isOn ? 'Motor started' : 'Motor stopped'),
      subtitle: Text(log.stopReason.isNotEmpty
          ? '${log.stopReason} • ${log.runtimeFormatted}'
          : timeago.format(log.createdAt)),
      trailing: Text(
        timeago.format(log.createdAt),
        style: const TextStyle(fontSize: 11, color: Colors.grey),
      ),
    );
  }
}
