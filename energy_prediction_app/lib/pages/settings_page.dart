import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api_service.dart';
import '../providers.dart';

class SettingsPage extends ConsumerStatefulWidget {
  const SettingsPage({super.key});

  @override
  ConsumerState<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends ConsumerState<SettingsPage> {
  late final TextEditingController _url;
  late final TextEditingController _tariff;
  String? _status;
  bool _testing = false;

  @override
  void initState() {
    super.initState();
    final s = ref.read(settingsProvider);
    _url = TextEditingController(text: s.serverUrl);
    _tariff = TextEditingController(text: s.tariff.toString());
  }

  @override
  void dispose() {
    _url.dispose();
    _tariff.dispose();
    super.dispose();
  }

  void _snack(String m) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));

  Future<void> _test() async {
    setState(() {
      _testing = true;
      _status = null;
    });
    final ok = await ApiService(_url.text.trim()).health();
    if (!mounted) return;
    setState(() {
      _testing = false;
      _status = ok ? 'Server is online' : 'Cannot reach the server';
    });
  }

  Future<void> _save() async {
    final url = _url.text.trim();
    final tariff = double.tryParse(_tariff.text.trim());
    if (!url.startsWith('http') || tariff == null || tariff < 0) {
      _snack('Enter a valid URL (http://...) and tariff.');
      return;
    }
    await ref.read(settingsProvider.notifier).save(url, tariff);
    if (!mounted) return;
    _snack('Settings saved');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(
          controller: _url,
          keyboardType: TextInputType.url,
          decoration: const InputDecoration(
            labelText: 'Server URL',
            hintText: 'http://192.168.0.10:5050',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 12),
        Row(children: [
          OutlinedButton.icon(
            onPressed: _testing ? null : _test,
            icon: _testing
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.wifi_tethering),
            label: const Text('Test connection'),
          ),
          const SizedBox(width: 12),
          if (_status != null) Flexible(child: Text(_status!)),
        ]),
        const SizedBox(height: 24),
        TextField(
          controller: _tariff,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(
            labelText: 'Electricity price per kWh',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 24),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ]),
    );
  }
}
