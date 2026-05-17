// ============================================================
//  Energy Bill Screen
// ============================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import '../services/tank_service.dart';

class EnergyBillScreen extends StatelessWidget {
  const EnergyBillScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final svc  = context.watch<TankService>();
    final bill = svc.energyBill;
    final cs   = Theme.of(context).colorScheme;
    final fmt  = NumberFormat('#,##0.00');

    return Scaffold(
      appBar: AppBar(title: const Text('Energy & Billing')),
      body: svc.loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // ── Current month bill ──────────────────────
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.electric_bolt, color: Colors.amber),
                            const SizedBox(width: 8),
                            Text(
                              DateFormat('MMMM yyyy').format(DateTime.now()),
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            _BillStat(
                              label: 'Total kWh',
                              value: bill != null
                                  ? fmt.format(bill['total_kwh'])
                                  : '0.00',
                              unit: 'kWh',
                              color: Colors.blue,
                            ),
                            _BillStat(
                              label: 'Cost',
                              value: bill != null
                                  ? '₹${fmt.format(bill['cost_inr'])}'
                                  : '₹0.00',
                              unit: 'INR',
                              color: Colors.green,
                            ),
                            _BillStat(
                              label: 'Motor runs',
                              value: bill != null
                                  ? '${bill['motor_runs']}'
                                  : '0',
                              unit: 'times',
                              color: Colors.purple,
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        // Total runtime
                        if (bill != null) ...[
                          const Divider(),
                          const SizedBox(height: 8),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Total motor runtime:',
                                  style: TextStyle(color: Colors.grey)),
                              Text(
                                _formatRuntime(bill['total_runtime_sec'] ?? 0),
                                style: const TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('Unit rate:',
                                  style: TextStyle(color: Colors.grey)),
                              Text(
                                '₹${bill['unit_rate']}/kWh',
                                style: const TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // ── How cost is calculated ──────────────────
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('How billing works',
                            style: Theme.of(context).textTheme.titleSmall),
                        const SizedBox(height: 12),
                        _Formula('Power (W)', '= Voltage × Current × 0.85 (PF)'),
                        _Formula('Energy (kWh)', '= Power × Runtime / 1000'),
                        _Formula('Cost (₹)', '= Energy × ₹/unit rate'),
                        const SizedBox(height: 8),
                        const Text(
                          'Data sampled every 10 seconds from ESP32',
                          style: TextStyle(color: Colors.grey, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),

                // ── Live reading ────────────────────────────
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Live readings',
                            style: Theme.of(context).textTheme.titleSmall),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Current power:'),
                            Text(
                              '${svc.latestSensor?.powerW.toStringAsFixed(1) ?? '--'} W',
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Voltage:'),
                            Text(
                              '${svc.latestSensor?.voltage.toStringAsFixed(0) ?? '--'} V',
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Current:'),
                            Text(
                              '${svc.latestSensor?.currentAmps.toStringAsFixed(2) ?? '--'} A',
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  String _formatRuntime(int seconds) {
    final h = seconds ~/ 3600;
    final m = (seconds % 3600) ~/ 60;
    if (h > 0) return '${h}h ${m}m';
    return '${m}m';
  }
}

class _BillStat extends StatelessWidget {
  final String label, value, unit;
  final Color color;
  const _BillStat(
      {required this.label,
      required this.value,
      required this.unit,
      required this.color});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(label, style: const TextStyle(color: Colors.grey, fontSize: 12)),
        const SizedBox(height: 4),
        Text(value,
            style: TextStyle(
                fontSize: 22, fontWeight: FontWeight.bold, color: color)),
        Text(unit, style: const TextStyle(fontSize: 11, color: Colors.grey)),
      ],
    );
  }
}

class _Formula extends StatelessWidget {
  final String left, right;
  const _Formula(this.left, this.right);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          SizedBox(
            width: 120,
            child: Text(left,
                style: const TextStyle(
                    fontWeight: FontWeight.bold, fontSize: 13)),
          ),
          Expanded(
            child: Text(right,
                style: const TextStyle(color: Colors.grey, fontSize: 13)),
          ),
        ],
      ),
    );
  }
}

// ============================================================
//  Alerts Screen
// ============================================================

class AlertsScreen extends StatelessWidget {
  const AlertsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final svc = context.watch<TankService>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Alerts'),
        actions: [
          if (svc.alerts.any((a) => !a.acknowledged))
            TextButton(
              onPressed: () async {
                for (final a in svc.alerts.where((a) => !a.acknowledged)) {
                  await svc.acknowledgeAlert(a.id);
                }
              },
              child: const Text('Clear all'),
            ),
        ],
      ),
      body: svc.loading
          ? const Center(child: CircularProgressIndicator())
          : svc.alerts.isEmpty
              ? const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check_circle_outline,
                          size: 64, color: Colors.green),
                      SizedBox(height: 12),
                      Text('No alerts — all good!',
                          style: TextStyle(color: Colors.grey)),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(12),
                  itemCount: svc.alerts.length,
                  itemBuilder: (_, i) => _AlertTile(
                    alert: svc.alerts[i],
                    onAck: () => svc.acknowledgeAlert(svc.alerts[i].id),
                  ),
                ),
    );
  }
}

class _AlertTile extends StatelessWidget {
  final AlertItem alert;
  final VoidCallback onAck;
  const _AlertTile({required this.alert, required this.onAck});

  @override
  Widget build(BuildContext context) {
    Color color;
    IconData icon;
    switch (alert.type) {
      case 'FAULT':
        color = Colors.red;
        icon  = Icons.error_outline;
        break;
      case 'WARNING':
        color = Colors.orange;
        icon  = Icons.warning_amber_outlined;
        break;
      default:
        color = Colors.blue;
        icon  = Icons.info_outline;
    }

    return Card(
      color: alert.acknowledged
          ? null
          : color.withOpacity(0.06),
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withOpacity(0.15),
          child: Icon(icon, color: color, size: 20),
        ),
        title: Text(
          alert.message,
          style: TextStyle(
            fontWeight:
                alert.acknowledged ? FontWeight.normal : FontWeight.bold,
            fontSize: 13,
          ),
        ),
        subtitle: Text(
          DateFormat('dd MMM  HH:mm').format(alert.createdAt.toLocal()),
          style: const TextStyle(fontSize: 11),
        ),
        trailing: alert.acknowledged
            ? const Icon(Icons.check, color: Colors.green, size: 18)
            : TextButton(
                onPressed: onAck,
                child: const Text('Dismiss'),
              ),
      ),
    );
  }
}
