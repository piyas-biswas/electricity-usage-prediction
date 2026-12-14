import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models.dart';
import '../providers.dart';

class OutlookPage extends ConsumerWidget {
  const OutlookPage({super.key});

  /// Energy (kWh) for one weekday if "on" devices run [hours] hours per day.
  double _dayKwh(OutlookData o, int dow, double hours) {
    final on = o.on[dow].fold<double>(0, (a, b) => a + b);
    final off = o.off[dow].fold<double>(0, (a, b) => a + b);
    return off + (hours / 24) * (on - off);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final outlook = ref.watch(outlookProvider);
    final hours = ref.watch(hoursPerDayProvider);
    final tariff = ref.watch(settingsProvider).tariff;
    final watts = ref.watch(onWattsProvider);
    final theme = Theme.of(context);
    final data = outlook.value;

    Widget body;
    if (data == null) {
      body = outlook.hasError && !outlook.isLoading
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('${outlook.error}', textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  FilledButton(
                      onPressed: () => ref.invalidate(outlookProvider),
                      child: const Text('Retry')),
                ]),
              ),
            )
          : const Center(child: CircularProgressIndicator());
    } else {
      final today = DateTime.now();
      final dates = [for (var i = 0; i < 10; i++) today.add(Duration(days: i))];
      final kwh = [for (final d in dates) _dayKwh(data, d.weekday - 1, hours)];
      final total = kwh.reduce((a, b) => a + b);
      final peak = kwh.indexOf(kwh.reduce(math.max));
      final maxY = kwh.reduce(math.max) * 1.2;
      String label(DateTime d) => '${dayNames[d.weekday - 1]} ${d.day}/${d.month}';

      body = ListView(padding: const EdgeInsets.all(16), children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Devices run ${hours.round()} h per day',
                  style: theme.textTheme.titleMedium),
              Slider(
                value: hours,
                min: 1,
                max: 24,
                divisions: 23,
                label: '${hours.round()} h',
                onChanged: (v) => ref.read(hoursPerDayProvider.notifier).set(v),
              ),
              Text(
                watts == 0
                    ? 'No devices are on, so this shows background load only.'
                    : 'Applies to the devices switched on now (${watts.round()} W).',
                style: theme.textTheme.bodySmall,
              ),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              Text('Next 10 days', style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              Text('${total.toStringAsFixed(1)} kWh',
                  style: theme.textTheme.displaySmall
                      ?.copyWith(fontWeight: FontWeight.bold)),
              Text('Estimated cost: ${(total * tariff).toStringAsFixed(0)}',
                  style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              Text(
                'Average ${(total / 10).toStringAsFixed(1)} kWh per day \u00b7 ${(total / 240).toStringAsFixed(2)} kW average load',
                style: theme.textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
              Text(
                'Highest: ${label(dates[peak])} (${kwh[peak].toStringAsFixed(1)} kWh)',
                style: theme.textTheme.bodySmall,
              ),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        Text('Daily energy (kWh)', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        SizedBox(
          height: 220,
          child: BarChart(BarChartData(
            maxY: maxY,
            gridData: const FlGridData(drawVerticalLine: false),
            borderData: FlBorderData(show: false),
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(sideTitles: SideTitles()),
              rightTitles: const AxisTitles(sideTitles: SideTitles()),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 34,
                  getTitlesWidget: (v, _) {
                    final d = dates[v.toInt()];
                    return Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text('${dayNames[d.weekday - 1]}\n${d.day}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 10)),
                    );
                  },
                ),
              ),
            ),
            barGroups: [
              for (var i = 0; i < 10; i++)
                BarChartGroupData(x: i, barRods: [
                  BarChartRodData(
                    toY: kwh[i],
                    width: 16,
                    color: i == peak
                        ? theme.colorScheme.error
                        : theme.colorScheme.primary,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ]),
            ],
          )),
        ),
        const SizedBox(height: 12),
        Text(
          'Assumes the same devices and voltage every day. The model learned only small differences between weekdays from the data, so daily values are close to each other. Use this as a rough estimate.',
          style: theme.textTheme.bodySmall,
        ),
      ]);
    }

    return Scaffold(
      appBar: AppBar(title: const Text('10-day Outlook')),
      body: body,
    );
  }
}
