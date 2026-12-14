import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models.dart';
import '../providers.dart';

class ForecastPage extends ConsumerWidget {
  const ForecastPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pred = ref.watch(predictionProvider);
    final input = ref.watch(inputProvider);
    final tariff = ref.watch(settingsProvider).tariff;
    final scheme = Theme.of(context).colorScheme;
    final r = pred.value;

    Widget body;
    if (r == null) {
      body = pred.hasError && !pred.isLoading
          ? Center(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text('${pred.error}', textAlign: TextAlign.center),
                const SizedBox(height: 12),
                FilledButton(
                    onPressed: () => ref.invalidate(predictionProvider),
                    child: const Text('Retry')),
              ]),
            )
          : const Center(child: CircularProgressIndicator());
    } else {
      final f = r.forecast;
      final peak = f.indexOf(f.reduce(math.max));
      final low = f.indexOf(f.reduce(math.min));
      final total = f.reduce((a, b) => a + b);
      final maxY = math.max(f.reduce(math.max), 3.0) + 0.5;

      body = ListView(padding: const EdgeInsets.all(16), children: [
        Text('Tap a point to jump to that hour. Dashed line = typical day.',
            style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 12),
        SizedBox(
          height: 260,
          child: LineChart(LineChartData(
            minX: 0,
            maxX: 23,
            minY: 0,
            maxY: maxY,
            gridData: const FlGridData(drawVerticalLine: false),
            borderData: FlBorderData(show: false),
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(sideTitles: SideTitles()),
              rightTitles: const AxisTitles(sideTitles: SideTitles()),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  interval: 4,
                  getTitlesWidget: (v, _) => Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text('${v.toInt()}h',
                        style: const TextStyle(fontSize: 11)),
                  ),
                ),
              ),
            ),
            extraLinesData: ExtraLinesData(verticalLines: [
              VerticalLine(
                x: input.hour.toDouble(),
                color: scheme.primary.withAlpha(120),
                dashArray: [4, 4],
              ),
            ]),
            lineTouchData: LineTouchData(
              touchCallback: (event, resp) {
                final spots = resp?.lineBarSpots;
                if (event is FlTapUpEvent && spots != null && spots.isNotEmpty) {
                  ref.read(inputProvider.notifier).set(
                      input.copyWith(hour: spots.first.x.round()));
                }
              },
            ),
            lineBarsData: [
              LineChartBarData(
                spots: [
                  for (var h = 0; h < 24; h++) FlSpot(h.toDouble(), f[h])
                ],
                isCurved: true,
                color: scheme.primary,
                barWidth: 3,
                dotData: const FlDotData(show: false),
                belowBarData: BarAreaData(
                    show: true, color: scheme.primary.withAlpha(40)),
              ),
              LineChartBarData(
                spots: [
                  for (var h = 0; h < 24; h++)
                    FlSpot(h.toDouble(), typicalByHour[h])
                ],
                isCurved: true,
                color: scheme.outline,
                barWidth: 1.5,
                dashArray: [5, 4],
                dotData: const FlDotData(show: false),
              ),
            ],
          )),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Peak: ${fmtHour(peak)} (${f[peak].toStringAsFixed(2)} kW)'),
              const SizedBox(height: 4),
              Text('Lowest: ${fmtHour(low)} (${f[low].toStringAsFixed(2)} kW)'),
              const SizedBox(height: 4),
              Text(
                  'If this setup ran all day: about ${total.toStringAsFixed(1)} kWh, cost ${(total * tariff).toStringAsFixed(0)}'),
            ]),
          ),
        ),
      ]);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('24-hour Forecast')),
      body: body,
    );
  }
}
