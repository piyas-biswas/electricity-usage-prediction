import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models.dart';
import '../providers.dart';

const _presets = <(String, int, DeviceGroup)>[
  ('Water heater', 1500, DeviceGroup.heaterAc),
  ('AC', 1500, DeviceGroup.heaterAc),
  ('Ceiling fan', 75, DeviceGroup.laundry),
  ('Bedroom light', 20, DeviceGroup.laundry),
  ('TV', 100, DeviceGroup.laundry),
  ('Refrigerator', 150, DeviceGroup.laundry),
  ('Washing machine', 500, DeviceGroup.laundry),
  ('Microwave', 1000, DeviceGroup.kitchen),
  ('Oven', 2000, DeviceGroup.kitchen),
  ('Dishwasher', 1200, DeviceGroup.kitchen),
];

class DevicesCard extends ConsumerWidget {
  const DevicesCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final devices = ref.watch(devicesProvider);
    final notifier = ref.read(devicesProvider.notifier);
    final theme = Theme.of(context);
    final on = devices.where((d) => d.isOn).toList();
    final totalOn = on.fold<double>(0, (a, d) => a + d.watts);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text('My devices', style: theme.textTheme.titleMedium),
            const Spacer(),
            FilledButton.tonalIcon(
              onPressed: () => _showSheet(context, notifier),
              icon: const Icon(Icons.add),
              label: const Text('Add'),
            ),
          ]),
          if (devices.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                'No devices yet. Add a device with its power in watts, then switch it on or off.',
                style: theme.textTheme.bodyMedium,
              ),
            )
          else ...[
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('${on.length} on \u00b7 ${totalOn.round()} W total',
                  style: theme.textTheme.bodySmall),
            ),
            for (final d in devices)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(d.group.icon),
                title: Text(d.name),
                subtitle: Text('${d.watts.round()} W \u00b7 ${d.group.label}'),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  Switch(
                    value: d.isOn,
                    onChanged: (v) {
                      HapticFeedback.selectionClick();
                      notifier.toggle(d.id, v);
                    },
                  ),
                  PopupMenuButton<String>(
                    onSelected: (v) {
                      if (v == 'edit') {
                        _showSheet(context, notifier, existing: d);
                      } else {
                        notifier.remove(d.id);
                        ScaffoldMessenger.of(context)
                          ..hideCurrentSnackBar()
                          ..showSnackBar(SnackBar(
                            content: Text('Deleted ${d.name}'),
                            action: SnackBarAction(
                                label: 'Undo',
                                onPressed: () => notifier.restore(d)),
                          ));
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'edit', child: Text('Edit')),
                      PopupMenuItem(value: 'delete', child: Text('Delete')),
                    ],
                  ),
                ]),
              ),
          ],
        ]),
      ),
    );
  }

  void _showSheet(BuildContext context, DevicesNotifier n, {Device? existing}) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _DeviceForm(
        existing: existing,
        onSave: (name, watts, group) {
          if (existing == null) {
            n.add(name, watts, group);
          } else {
            n.update(existing.copyWith(name: name, watts: watts, group: group));
          }
        },
      ),
    );
  }
}

class _DeviceForm extends StatefulWidget {
  const _DeviceForm({required this.onSave, this.existing});
  final Device? existing;
  final void Function(String name, double watts, DeviceGroup group) onSave;

  @override
  State<_DeviceForm> createState() => _DeviceFormState();
}

class _DeviceFormState extends State<_DeviceForm> {
  final _key = GlobalKey<FormState>();
  late final TextEditingController _name =
      TextEditingController(text: widget.existing?.name ?? '');
  late final TextEditingController _watts = TextEditingController(
      text: widget.existing == null
          ? ''
          : widget.existing!.watts.round().toString());
  late DeviceGroup _group = widget.existing?.group ?? DeviceGroup.laundry;

  @override
  void dispose() {
    _name.dispose();
    _watts.dispose();
    super.dispose();
  }

  void _save() {
    if (!_key.currentState!.validate()) return;
    widget.onSave(_name.text.trim(), double.parse(_watts.text.trim()), _group);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
          16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Form(
          key: _key,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.existing == null ? 'Add device' : 'Edit device',
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              if (widget.existing == null)
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final p in _presets)
                    ActionChip(
                      label: Text(p.$1),
                      onPressed: () => setState(() {
                        _name.text = p.$1;
                        _watts.text = p.$2.toString();
                        _group = p.$3;
                      }),
                    ),
                ]),
              const SizedBox(height: 12),
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(
                    labelText: 'Device name', border: OutlineInputBorder()),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Enter a name' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _watts,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Power',
                  hintText: 'e.g. 1500',
                  suffixText: 'W',
                  border: OutlineInputBorder(),
                ),
                validator: (v) {
                  final w = double.tryParse((v ?? '').trim());
                  if (w == null || w <= 0 || w > 10000) {
                    return 'Enter watts between 1 and 10000';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<DeviceGroup>(
                value: _group,
                decoration: const InputDecoration(
                    labelText: 'Room / meter', border: OutlineInputBorder()),
                items: [
                  for (final g in DeviceGroup.values)
                    DropdownMenuItem(value: g, child: Text(g.label)),
                ],
                onChanged: (g) {
                  if (g != null) setState(() => _group = g);
                },
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(onPressed: _save, child: const Text('Save')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
