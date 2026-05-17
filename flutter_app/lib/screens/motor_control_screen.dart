// ============================================================
//  Motor Control Screen — ON/OFF button, Auto/Manual toggle
// ============================================================

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/tank_service.dart';

class MotorControlScreen extends StatefulWidget {
  const MotorControlScreen({super.key});
  @override
  State<MotorControlScreen> createState() => _MotorControlScreenState();
}

class _MotorControlScreenState extends State<MotorControlScreen> {
  bool _sending = false;

  Future<void> _sendCommand(TankService svc, String action) async {
    setState(() => _sending = true);
    try {
      await svc.sendMotorCommand(action);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(action == 'MOTOR_ON'
                ? 'Motor ON command sent!'
                : 'Motor OFF command sent!'),
            backgroundColor:
                action == 'MOTOR_ON' ? Colors.green : Colors.red,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    }
    if (mounted) setState(() => _sending = false);
  }

  Future<void> _setMode(TankService svc, String mode) async {
    await svc.setMode(mode);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Mode set to $mode')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final svc    = context.watch<TankService>();
    final sensor = svc.latestSensor;
    final isOn   = sensor?.motorState == 'ON';
    final isAuto = sensor?.autoMode ?? true;
    final cs     = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Motor Control')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // ── Current status ──────────────────────────────
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isOn
                    ? Colors.green.withOpacity(0.1)
                    : Colors.grey.withOpacity(0.1),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  Text('Current Status',
                      style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 4),
                  Text(
                    isOn ? 'RUNNING' : 'STOPPED',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      color: isOn ? Colors.green : Colors.grey.shade600,
                    ),
                  ),
                  if (sensor != null)
                    Text(
                      '${sensor.currentAmps.toStringAsFixed(2)} A  •  ${sensor.powerW.toStringAsFixed(0)} W',
                      style: const TextStyle(color: Colors.grey),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 40),

            // ── Big ON/OFF button ───────────────────────────
            _sending
                ? const CircularProgressIndicator()
                : GestureDetector(
                    onTap: isAuto
                        ? null // disable manual button in auto mode
                        : () => _sendCommand(
                            svc, isOn ? 'MOTOR_OFF' : 'MOTOR_ON'),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      width: 160,
                      height: 160,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isAuto
                            ? Colors.grey.shade200
                            : isOn
                                ? Colors.red.shade400
                                : Colors.green.shade500,
                        boxShadow: isAuto
                            ? []
                            : [
                                BoxShadow(
                                  color: (isOn ? Colors.red : Colors.green)
                                      .withOpacity(0.4),
                                  blurRadius: 24,
                                  spreadRadius: 4,
                                )
                              ],
                      ),
                      child: Icon(
                        Icons.power_settings_new,
                        size: 72,
                        color: isAuto ? Colors.grey : Colors.white,
                      ),
                    ),
                  ),
            const SizedBox(height: 16),
            Text(
              isAuto
                  ? 'Switch to Manual mode to control'
                  : (isOn ? 'Tap to STOP motor' : 'Tap to START motor'),
              style: TextStyle(color: Colors.grey.shade600),
            ),
            const SizedBox(height: 40),

            // ── Auto / Manual toggle ────────────────────────
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Control Mode',
                        style: Theme.of(context).textTheme.titleSmall),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: _ModeButton(
                            label: 'Auto',
                            subtitle: 'Level-based control',
                            icon: Icons.auto_mode,
                            selected: isAuto,
                            onTap: () => _setMode(svc, 'AUTO'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _ModeButton(
                            label: 'Manual',
                            subtitle: 'App button control',
                            icon: Icons.touch_app,
                            selected: !isAuto,
                            onTap: () => _setMode(svc, 'MANUAL'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // ── Quick actions ───────────────────────────────
            if (!isAuto) ...[
              Text('Quick Actions',
                  style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                          backgroundColor: Colors.green),
                      onPressed: _sending
                          ? null
                          : () => _sendCommand(svc, 'MOTOR_ON'),
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('Start'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                          backgroundColor: Colors.red),
                      onPressed: _sending
                          ? null
                          : () => _sendCommand(svc, 'MOTOR_OFF'),
                      icon: const Icon(Icons.stop),
                      label: const Text('Stop'),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ModeButton extends StatelessWidget {
  final String label, subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _ModeButton({
    required this.label,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? cs.primaryContainer : cs.surfaceVariant,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? cs.primary : Colors.transparent,
            width: 2,
          ),
        ),
        child: Column(
          children: [
            Icon(icon,
                color: selected ? cs.primary : Colors.grey, size: 28),
            const SizedBox(height: 6),
            Text(label,
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: selected ? cs.primary : Colors.grey.shade600)),
            Text(subtitle,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11, color: Colors.grey)),
          ],
        ),
      ),
    );
  }
}
