import 'package:flutter/material.dart';

const dayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// Average kW per hour of day, from the full UCI dataset (2006-2010).
const typicalByHour = [
  0.659, 0.539, 0.481, 0.445, 0.444, 0.454, 0.792, 1.502,
  1.461, 1.332, 1.261, 1.246, 1.207, 1.145, 1.083, 0.991,
  0.949, 1.055, 1.326, 1.733, 1.899, 1.878, 1.413, 0.902,
];

String fmtHour(int h) => '${h % 12 == 0 ? 12 : h % 12}:00 ${h < 12 ? 'AM' : 'PM'}';

enum DeviceGroup { kitchen, laundry, heaterAc }

extension DeviceGroupX on DeviceGroup {
  /// The dataset sub-meter this group feeds.
  String get label => switch (this) {
        DeviceGroup.kitchen => 'Kitchen',
        DeviceGroup.laundry => 'Bedroom & Laundry',
        DeviceGroup.heaterAc => 'Water heater / AC',
      };
  IconData get icon => switch (this) {
        DeviceGroup.kitchen => Icons.kitchen_outlined,
        DeviceGroup.laundry => Icons.local_laundry_service_outlined,
        DeviceGroup.heaterAc => Icons.local_fire_department_outlined,
      };
}

/// A user-defined appliance with a power rating in watts.
class Device {
  const Device({
    required this.id,
    required this.name,
    required this.watts,
    required this.group,
    this.isOn = false,
  });
  final String id;
  final String name;
  final double watts;
  final DeviceGroup group;
  final bool isOn;

  Device copyWith(
          {String? name, double? watts, DeviceGroup? group, bool? isOn}) =>
      Device(
        id: id,
        name: name ?? this.name,
        watts: watts ?? this.watts,
        group: group ?? this.group,
        isOn: isOn ?? this.isOn,
      );

  Map<String, dynamic> toJson() =>
      {'id': id, 'name': name, 'w': watts, 'g': group.name, 'on': isOn};

  factory Device.fromJson(Map<String, dynamic> j) => Device(
        id: j['id'] as String,
        name: j['name'] as String,
        watts: (j['w'] as num).toDouble(),
        group: DeviceGroup.values.byName(j['g'] as String),
        isOn: j['on'] as bool? ?? false,
      );
}

/// Sub-meter values are watt-hours per minute (= watts / 60).
class PredictInput {
  const PredictInput({
    required this.hour,
    required this.day,
    this.voltage = 243,
    this.sub1 = 0,
    this.sub2 = 0,
    this.sub3 = 0,
  });

  final int hour; // 0-23
  final int day; // 0 = Monday
  final double voltage;
  final double sub1; // kitchen
  final double sub2; // bedroom & laundry
  final double sub3; // water heater / AC

  PredictInput copyWith({
    int? hour,
    int? day,
    double? voltage,
    double? sub1,
    double? sub2,
    double? sub3,
  }) =>
      PredictInput(
        hour: hour ?? this.hour,
        day: day ?? this.day,
        voltage: voltage ?? this.voltage,
        sub1: sub1 ?? this.sub1,
        sub2: sub2 ?? this.sub2,
        sub3: sub3 ?? this.sub3,
      );

  Map<String, dynamic> toApi() => {
        'Voltage': voltage,
        'Sub_metering_1': sub1,
        'Sub_metering_2': sub2,
        'Sub_metering_3': sub3,
        'hour': hour,
        'day_of_week': day,
      };
}

class PredictionResult {
  const PredictionResult({
    required this.forecast,
    required this.now,
    required this.heaterOff,
  });
  final List<double> forecast; // 24 values, one per hour
  final double now;
  final double heaterOff;
}

enum UsageLevel { low, normal, high }

/// Thresholds from the full UCI data: median (0.60 kW) and 90th percentile (2.47 kW).
UsageLevel levelOf(double kw) =>
    kw < 0.6 ? UsageLevel.low : (kw < 2.47 ? UsageLevel.normal : UsageLevel.high);

extension UsageLevelX on UsageLevel {
  String get label => switch (this) {
        UsageLevel.low => 'Low',
        UsageLevel.normal => 'Normal',
        UsageLevel.high => 'High',
      };
  Color get color => switch (this) {
        UsageLevel.low => const Color(0xFF2E9E5B),
        UsageLevel.normal => const Color(0xFFE0A100),
        UsageLevel.high => const Color(0xFFD64545),
      };
}

class HistoryEntry {
  const HistoryEntry({
    required this.savedAt,
    required this.hour,
    required this.day,
    required this.kw,
  });
  final DateTime savedAt;
  final int hour;
  final int day;
  final double kw;

  Map<String, dynamic> toJson() =>
      {'t': savedAt.toIso8601String(), 'h': hour, 'd': day, 'kw': kw};

  factory HistoryEntry.fromJson(Map<String, dynamic> j) => HistoryEntry(
        savedAt: DateTime.parse(j['t'] as String),
        hour: j['h'] as int,
        day: j['d'] as int,
        kw: (j['kw'] as num).toDouble(),
      );
}
