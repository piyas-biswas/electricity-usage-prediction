import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_service.dart';
import 'models.dart';

final prefsProvider =
    Provider<SharedPreferences>((ref) => throw UnimplementedError());

// ---- Settings ----
class Settings {
  const Settings({required this.serverUrl, required this.tariff});
  final String serverUrl;
  final double tariff; // currency per kWh
}

class SettingsNotifier extends Notifier<Settings> {
  @override
  Settings build() {
    final p = ref.read(prefsProvider);
    return Settings(
      serverUrl: p.getString('server_url') ??
          const String.fromEnvironment('API_URL',
              defaultValue: 'http://192.168.100.2:5050'),
      tariff: p.getDouble('tariff') ?? 8.0,
    );
  }

  Future<void> save(String url, double tariff) async {
    final p = ref.read(prefsProvider);
    await p.setString('server_url', url);
    await p.setDouble('tariff', tariff);
    state = Settings(serverUrl: url, tariff: tariff);
  }
}

final settingsProvider =
    NotifierProvider<SettingsNotifier, Settings>(SettingsNotifier.new);

final apiProvider =
    Provider<ApiService>((ref) => ApiService(ref.watch(settingsProvider).serverUrl));

// ---- User input ----
class InputNotifier extends Notifier<PredictInput> {
  @override
  PredictInput build() {
    final n = DateTime.now();
    return PredictInput(hour: n.hour, day: n.weekday - 1);
  }

  void set(PredictInput v) => state = v;
}

final inputProvider =
    NotifierProvider<InputNotifier, PredictInput>(InputNotifier.new);

// ---- Live prediction (debounced) ----
// One batch request returns: all 24 hours + "heater off" for the current hour.
final predictionProvider =
    FutureProvider.autoDispose<PredictionResult>((ref) async {
  final input = ref.watch(effectiveInputProvider);
  final api = ref.watch(apiProvider);

  var superseded = false;
  ref.onDispose(() => superseded = true);
  await Future.delayed(const Duration(milliseconds: 350)); // debounce
  if (superseded) throw StateError('superseded');

  final items = [
    for (var h = 0; h < 24; h++) input.copyWith(hour: h),
    input.copyWith(sub3: 0),
  ];
  final p = await api.predictBatch(items);
  return PredictionResult(
    forecast: p.sublist(0, 24),
    now: p[input.hour],
    heaterOff: p[24],
  );
});

// ---- History ----
class HistoryNotifier extends Notifier<List<HistoryEntry>> {
  @override
  List<HistoryEntry> build() {
    final raw = ref.read(prefsProvider).getStringList('history') ?? [];
    return raw
        .map((s) => HistoryEntry.fromJson(jsonDecode(s) as Map<String, dynamic>))
        .toList();
  }

  Future<void> _persist() => ref.read(prefsProvider).setStringList(
      'history', state.map((e) => jsonEncode(e.toJson())).toList());

  Future<void> add(HistoryEntry e) async {
    state = [e, ...state].take(50).toList();
    await _persist();
  }

  Future<void> remove(HistoryEntry e) async {
    state = state.where((x) => x != e).toList();
    await _persist();
  }

  Future<void> restore(HistoryEntry e) async {
    state = [...state, e]..sort((a, b) => b.savedAt.compareTo(a.savedAt));
    await _persist();
  }

  Future<void> clear() async {
    state = [];
    await _persist();
  }
}

final historyProvider =
    NotifierProvider<HistoryNotifier, List<HistoryEntry>>(HistoryNotifier.new);

// ---- Devices (saved on the phone, each with an on/off switch) ----
class DevicesNotifier extends Notifier<List<Device>> {
  @override
  List<Device> build() {
    final raw = ref.read(prefsProvider).getStringList('devices') ?? [];
    return raw
        .map((s) => Device.fromJson(jsonDecode(s) as Map<String, dynamic>))
        .toList();
  }

  Future<void> _persist() => ref.read(prefsProvider).setStringList(
      'devices', state.map((d) => jsonEncode(d.toJson())).toList());

  Future<void> add(String name, double watts, DeviceGroup group) async {
    state = [
      ...state,
      Device(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        name: name,
        watts: watts,
        group: group,
      ),
    ];
    await _persist();
  }

  Future<void> update(Device d) async {
    state = [for (final x in state) x.id == d.id ? d : x];
    await _persist();
  }

  Future<void> toggle(String id, bool on) async {
    state = [for (final x in state) x.id == id ? x.copyWith(isOn: on) : x];
    await _persist();
  }

  Future<void> remove(String id) async {
    state = state.where((x) => x.id != id).toList();
    await _persist();
  }

  Future<void> restore(Device d) async {
    state = [...state, d];
    await _persist();
  }
}

final devicesProvider =
    NotifierProvider<DevicesNotifier, List<Device>>(DevicesNotifier.new);

/// Total watts of devices that are switched on.
final onWattsProvider = Provider<double>((ref) => ref
    .watch(devicesProvider)
    .where((d) => d.isOn)
    .fold<double>(0, (a, d) => a + d.watts));

/// Time/voltage input combined with the devices that are on.
/// Each group's watts / 60 = watt-hours per minute for its sub-meter.
final effectiveInputProvider = Provider<PredictInput>((ref) {
  final base = ref.watch(inputProvider);
  final devices = ref.watch(devicesProvider);
  double whPerMin(DeviceGroup g) => devices
      .where((d) => d.isOn && d.group == g)
      .fold<double>(0, (a, d) => a + d.watts) /
      60;
  return base.copyWith(
    sub1: whPerMin(DeviceGroup.kitchen),
    sub2: whPerMin(DeviceGroup.laundry),
    sub3: whPerMin(DeviceGroup.heaterAc),
  );
});

// ---- 10-day outlook ----
class HoursNotifier extends Notifier<double> {
  @override
  double build() => 8; // hours per day that "on" devices run
  void set(double v) => state = v;
}

final hoursPerDayProvider =
    NotifierProvider<HoursNotifier, double>(HoursNotifier.new);

/// Hourly kW for each weekday (Mon..Sun): with the devices on, and with
/// every device off (background load only).
class OutlookData {
  const OutlookData({required this.on, required this.off});
  final List<List<double>> on; // [weekday][hour]
  final List<List<double>> off;
}

final outlookProvider = FutureProvider.autoDispose<OutlookData>((ref) async {
  // Only refetch when the load or voltage changes, not when the hour moves.
  final key = ref.watch(effectiveInputProvider
      .select((i) => (i.voltage, i.sub1, i.sub2, i.sub3)));
  final api = ref.watch(apiProvider);

  var superseded = false;
  ref.onDispose(() => superseded = true);
  await Future.delayed(const Duration(milliseconds: 350)); // debounce
  if (superseded) throw StateError('superseded');

  final (voltage, s1, s2, s3) = key;

  Future<List<double>> oneWeekday(int d) {
    final items = [
      for (var h = 0; h < 24; h++)
        PredictInput(
            hour: h, day: d, voltage: voltage, sub1: s1, sub2: s2, sub3: s3),
      for (var h = 0; h < 24; h++)
        PredictInput(hour: h, day: d, voltage: voltage),
    ];
    return api.predictBatch(items);
  }

  // 7 small requests (48 items each), no backend change needed.
  final results = await Future.wait([for (var d = 0; d < 7; d++) oneWeekday(d)]);
  return OutlookData(
    on: [for (final r in results) r.sublist(0, 24)],
    off: [for (final r in results) r.sublist(24)],
  );
});
