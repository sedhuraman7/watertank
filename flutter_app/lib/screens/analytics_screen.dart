// ============================================================
//  Analytics Screen — charts for voltage, current, water level
// ============================================================

import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:provider/provider.dart';
import '../services/tank_service.dart';

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});
  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final svc = context.watch<TankService>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Analytics'),
        bottom: TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'Water Level'),
            Tab(text: 'Voltage'),
            Tab(text: 'Current'),
          ],
        ),
      ),
      body: svc.loading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabs,
              children: [
                _ChartView(
                  title: 'Water Level (%)',
                  data: svc.sensorHistory.reversed
                      .toList()
                      .asMap()
                      .entries
                      .map((e) => FlSpot(
                            e.key.toDouble(),
                            e.value.waterLevelPct,
                          ))
                      .toList(),
                  color: Colors.blue,
                  minY: 0,
                  maxY: 100,
                  unit: '%',
                ),
                _ChartView(
                  title: 'Voltage (V)',
                  data: svc.sensorHistory.reversed
                      .toList()
                      .asMap()
                      .entries
                      .map((e) => FlSpot(
                            e.key.toDouble(),
                            e.value.voltage,
                          ))
                      .toList(),
                  color: Colors.orange,
                  minY: 150,
                  maxY: 280,
                  unit: 'V',
                  refLines: [
                    HorizontalLine(y: 180, color: Colors.red.withOpacity(0.5),
                        strokeWidth: 1, dashArray: [5]),
                    HorizontalLine(y: 260, color: Colors.red.withOpacity(0.5),
                        strokeWidth: 1, dashArray: [5]),
                  ],
                ),
                _ChartView(
                  title: 'Current (A)',
                  data: svc.sensorHistory.reversed
                      .toList()
                      .asMap()
                      .entries
                      .map((e) => FlSpot(
                            e.key.toDouble(),
                            e.value.currentAmps,
                          ))
                      .toList(),
                  color: Colors.purple,
                  minY: 0,
                  maxY: 20,
                  unit: 'A',
                  refLines: [
                    HorizontalLine(y: 1, color: Colors.orange.withOpacity(0.5),
                        strokeWidth: 1, dashArray: [5],
                        label: HorizontalLineLabel(
                            show: true, labelResolver: (_) => 'Dry run')),
                    HorizontalLine(y: 15, color: Colors.red.withOpacity(0.5),
                        strokeWidth: 1, dashArray: [5],
                        label: HorizontalLineLabel(
                            show: true, labelResolver: (_) => 'Overcurrent')),
                  ],
                ),
              ],
            ),
    );
  }
}

// ── Chart view widget ─────────────────────────────────────────
class _ChartView extends StatelessWidget {
  final String title, unit;
  final List<FlSpot> data;
  final Color color;
  final double minY, maxY;
  final List<HorizontalLine> refLines;

  const _ChartView({
    required this.title,
    required this.data,
    required this.color,
    required this.minY,
    required this.maxY,
    required this.unit,
    this.refLines = const [],
  });

  @override
  Widget build(BuildContext context) {
    if (data.isEmpty) {
      return const Center(child: Text('No data yet'));
    }

    final current = data.isNotEmpty ? data.last.y : 0.0;

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Summary card ──────────────────────────────────
          Card(
            color: color.withOpacity(0.1),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title,
                          style: const TextStyle(color: Colors.grey, fontSize: 12)),
                      Text(
                        '${current.toStringAsFixed(1)} $unit',
                        style: TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: color,
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  Text(
                    'Last ${data.length} readings',
                    style: const TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // ── Line chart ────────────────────────────────────
          Expanded(
            child: LineChart(
              LineChartData(
                minY: minY,
                maxY: maxY,
                gridData: FlGridData(
                  show: true,
                  getDrawingHorizontalLine: (_) => FlLine(
                    color: Colors.grey.withOpacity(0.15),
                    strokeWidth: 1,
                  ),
                  getDrawingVerticalLine: (_) => FlLine(
                    color: Colors.grey.withOpacity(0.1),
                    strokeWidth: 1,
                  ),
                ),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 40,
                      getTitlesWidget: (v, _) => Text(
                        v.toStringAsFixed(0),
                        style: const TextStyle(fontSize: 10, color: Colors.grey),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  topTitles: AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  rightTitles: AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                ),
                extraLinesData: ExtraLinesData(horizontalLines: refLines),
                lineBarsData: [
                  LineChartBarData(
                    spots: data,
                    isCurved: true,
                    color: color,
                    barWidth: 2.5,
                    dotData: FlDotData(show: false),
                    belowBarData: BarAreaData(
                      show: true,
                      color: color.withOpacity(0.1),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
