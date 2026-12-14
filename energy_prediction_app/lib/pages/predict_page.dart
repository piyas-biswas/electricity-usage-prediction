import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models.dart';
import '../providers.dart';
import '../widgets/devices_card.dart';

class PredictPage extends ConsumerWidget {
  const PredictPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final input = ref.watch(inputProvider);
    final pred = ref.watch(predictionProvider);
    final tariff = ref.watch(settingsProvider).tariff;
    final set = ref.read(inputProvider.notifier).set;

    return Scaffold(
      appBar: AppBar(title: const Text('Energy Predictor')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _ResultCard(pred: pred, input: input, tariff: tariff),
          const SizedBox(height: 12),
          _TimeCard(input: input, set: set),
          const SizedBox(height: 12),
          const DevicesCard(),
          const SizedBox(height: 12),
          _AdvancedCard(input: input, set: set),
          const SizedBox(height: 12),
          _WhatIfCard(
            hasLoad: ref.watch(effectiveInputProvider).sub3 > 0,
            result: pred.value,
          ),
        ],
      ),
    );
  }
}

// ---------- Result ----------
class _ResultCard extends ConsumerWidget {
  const _ResultCard(
      {required this.pred, required this.input, required this.tariff});
  final AsyncValue<PredictionResult> pred;
  final PredictInput input;
  final double tariff;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = pred.value;
    final theme = Theme.of(context);
    final watts = ref.watch(onWattsProvider);

    Widget body;
    if (r == null && pred.hasError && !pred.isLoading) {
      body = Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Column(children: [
          Icon(Icons.cloud_off, size: 40, color: theme.colorScheme.error),
          const SizedBox(height: 8),
          Text('${pred.error}', textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () => ref.invalidate(predictionProvider),
            icon: const Icon(Icons.refresh),
            label: const Text('Retry'),
          ),
        ]),
      );
    } else if (r == null) {
      body = const Padding(
        padding: EdgeInsets.all(48),
        child: Center(child: CircularProgressIndicator()),
      );
    } else if (watts == 0) {
      body = Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Column(children: [
          Icon(Icons.power_off_outlined,
              size: 40, color: theme.colorScheme.outline),
          const SizedBox(height: 8),
          const Text('No devices are on',
              style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text('Switch on a device below to see the predicted usage.',
              textAlign: TextAlign.center, style: theme.textTheme.bodyMedium),
          const SizedBox(height: 8),
          Text(
            'Background load at ${fmtHour(input.hour)}: about ${r.now.toStringAsFixed(2)} kW (lights, fridge and other unmetered use)',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
        ]),
      );
    } else {
      final kw = r.now;
      final level = levelOf(kw);
      final typical = typicalByHour[input.hour];
      final diff = ((kw / typical - 1) * 100).round();
      body = Column(children: [
        TweenAnimationBuilder<double>(
          tween: Tween(end: kw),
          duration: const Duration(milliseconds: 500),
          curve: Curves.easeOut,
          builder: (_, v, __) => Column(children: [
            SizedBox(
              width: 240,
              height: 130,
              child: CustomPaint(
                painter: _GaugePainter(
                  fraction: v / 4,
                  color: levelOf(v).color,
                  track: theme.colorScheme.surfaceContainerHighest,
                ),
              ),
            ),
            Text('${v.toStringAsFixed(2)} kW',
                style: theme.textTheme.headlineLarge
                    ?.copyWith(fontWeight: FontWeight.bold)),
          ]),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          decoration: BoxDecoration(
              color: level.color, borderRadius: BorderRadius.circular(99)),
          child: Text(level.label,
              style: const TextStyle(
                  color: Colors.white, fontWeight: FontWeight.w600)),
        ),
        const SizedBox(height: 8),
        Text(
          '${diff.abs()}% ${diff >= 0 ? 'above' : 'below'} typical usage at ${fmtHour(input.hour)}',
          style: theme.textTheme.bodyMedium,
        ),
        Text(
          'About ${(kw * tariff).toStringAsFixed(1)} per hour at this load',
          style: theme.textTheme.bodySmall,
        ),
        Text('Devices on: ${watts.round()} W', style: theme.textTheme.bodySmall),
        const SizedBox(height: 8),
        FilledButton.tonalIcon(
          onPressed: () {
            ref.read(historyProvider.notifier).add(HistoryEntry(
                savedAt: DateTime.now(),
                hour: input.hour,
                day: input.day,
                kw: kw));
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(const SnackBar(content: Text('Saved to history')));
          },
          icon: const Icon(Icons.bookmark_add_outlined),
          label: const Text('Save'),
        ),
      ]);
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          SizedBox(
            height: 3,
            child: pred.isLoading && r != null
                ? const LinearProgressIndicator()
                : null,
          ),
          body,
        ]),
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  _GaugePainter(
      {required this.fraction, required this.color, required this.track});
  final double fraction;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final d = size.width - 32;
    final rect = Rect.fromLTWH(16, 16, d, d);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 16
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, math.pi, math.pi, false, paint..color = track);
    canvas.drawArc(rect, math.pi, math.pi * fraction.clamp(0.0, 1.0), false,
        paint..color = color);
  }

  @override
  bool shouldRepaint(_GaugePainter old) =>
      old.fraction != fraction || old.color != color || old.track != track;
}

// ---------- Time ----------
class _TimeCard extends StatelessWidget {
  const _TimeCard({required this.input, required this.set});
  final PredictInput input;
  final ValueChanged<PredictInput> set;

  @override
  Widget build(BuildContext context) {
    final isDay = input.hour >= 6 && input.hour < 18;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(isDay ? Icons.wb_sunny_outlined : Icons.nightlight_outlined),
            const SizedBox(width: 8),
            Text('${fmtHour(input.hour)} · ${dayNames[input.day]}',
                style: Theme.of(context).textTheme.titleMedium),
            const Spacer(),
            TextButton(
              onPressed: () {
                final n = DateTime.now();
                set(input.copyWith(hour: n.hour, day: n.weekday - 1));
              },
              child: const Text('Now'),
            ),
          ]),
          Slider(
            value: input.hour.toDouble(),
            min: 0,
            max: 23,
            divisions: 23,
            label: fmtHour(input.hour),
            onChanged: (v) => set(input.copyWith(hour: v.round())),
          ),
          Wrap(spacing: 6, children: [
            for (var i = 0; i < 7; i++)
              ChoiceChip(
                label: Text(dayNames[i]),
                selected: input.day == i,
                onSelected: (_) => set(input.copyWith(day: i)),
              ),
          ]),
        ]),
      ),
    );
  }
}

// ---------- Advanced ----------
class _AdvancedCard extends StatelessWidget {
  const _AdvancedCard({required this.input, required this.set});
  final PredictInput input;
  final ValueChanged<PredictInput> set;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        title: const Text('Advanced'),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(children: [
              Text('Voltage ${input.voltage.round()} V'),
              Expanded(
                child: Slider(
                  value: input.voltage,
                  min: 233,
                  max: 251,
                  divisions: 18,
                  onChanged: (v) => set(input.copyWith(voltage: v)),
                ),
              ),
            ]),
          ),
        ],
      ),
    );
  }
}

// ---------- What-if ----------
class _WhatIfCard extends StatelessWidget {
  const _WhatIfCard({required this.hasLoad, required this.result});
  final bool hasLoad;
  final PredictionResult? result;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget content;
    if (!hasLoad) {
      content = const Text(
          'Switch on a water heater or AC device to see how much load it adds.');
    } else if (result == null) {
      content = const Text('Calculating...');
    } else {
      final saved = result!.now - result!.heaterOff;
      Widget box(String label, double v) => Expanded(
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: theme.colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(children: [
                Text(label, style: theme.textTheme.bodySmall),
                Text('${v.toStringAsFixed(2)} kW',
                    style: theme.textTheme.titleLarge),
              ]),
            ),
          );
      content = Column(children: [
        Row(children: [
          box('Now', result!.now),
          const SizedBox(width: 10),
          box('Heater & AC off', result!.heaterOff),
        ]),
        const SizedBox(height: 10),
        Text(
          saved > 0.01
              ? 'Turning them off saves ${saved.toStringAsFixed(2)} kW'
              : 'No change at this setting',
          style: theme.textTheme.titleSmall
              ?.copyWith(color: const Color(0xFF2E9E5B)),
        ),
      ]);
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('What if?', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          content,
        ]),
      ),
    );
  }
}
