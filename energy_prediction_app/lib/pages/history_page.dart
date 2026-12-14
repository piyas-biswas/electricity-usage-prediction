import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models.dart';
import '../providers.dart';

class HistoryPage extends ConsumerWidget {
  const HistoryPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(historyProvider);
    final notifier = ref.read(historyProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: const Text('History'),
        actions: [
          if (items.isNotEmpty)
            IconButton(
              tooltip: 'Clear all',
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: notifier.clear,
            ),
        ],
      ),
      body: items.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Text(
                  'No saved predictions yet.\nPress Save on the Predict tab.',
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : ListView.separated(
              itemCount: items.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, i) {
                final e = items[i];
                final level = levelOf(e.kw);
                return Dismissible(
                  key: ValueKey(e.savedAt.toIso8601String()),
                  background: Container(
                    color: Theme.of(context).colorScheme.errorContainer,
                    alignment: Alignment.centerRight,
                    padding: const EdgeInsets.only(right: 20),
                    child: const Icon(Icons.delete),
                  ),
                  direction: DismissDirection.endToStart,
                  onDismissed: (_) {
                    notifier.remove(e);
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(SnackBar(
                        content: const Text('Deleted'),
                        action: SnackBarAction(
                            label: 'Undo', onPressed: () => notifier.restore(e)),
                      ));
                  },
                  child: ListTile(
                    leading: CircleAvatar(
                        backgroundColor: level.color,
                        child: const Icon(Icons.bolt, color: Colors.white)),
                    title: Text('${e.kw.toStringAsFixed(2)} kW · ${level.label}'),
                    subtitle: Text(
                        '${dayNames[e.day]} ${fmtHour(e.hour)} · saved ${e.savedAt.day}/${e.savedAt.month}/${e.savedAt.year}'),
                  ),
                );
              },
            ),
    );
  }
}
