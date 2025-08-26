// lib/models/energy_data.dart - Повна модель для енергетичних даних
import 'dart:convert';

// Основна модель для точок енергетичних даних
class EnergyData {
  final String deviceId;
  final double powerKw;
  final double energyKwh;
  final DateTime timestamp;

  EnergyData({
    required this.deviceId,
    required this.powerKw,
    required this.energyKwh,
    required this.timestamp,
  });

  factory EnergyData.fromJson(Map<String, dynamic> json) {
    return EnergyData(
      deviceId: json['deviceId'] ?? json['device_id'],
      powerKw: (json['powerKw'] ?? json['power_kw'] ?? 0).toDouble(),
      energyKwh: (json['energyKwh'] ?? json['energy_kwh'] ?? 0).toDouble(),
      timestamp: json['timestamp'] is String
          ? DateTime.parse(json['timestamp'])
          : json['timestamp'] is int
              ? DateTime.fromMillisecondsSinceEpoch(json['timestamp'] * 1000)
              : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'deviceId': deviceId,
      'powerKw': powerKw,
      'energyKwh': energyKwh,
      'timestamp': timestamp.toIso8601String(),
    };
  }

  // Копіювання з змінами
  EnergyData copyWith({
    String? deviceId,
    double? powerKw,
    double? energyKwh,
    DateTime? timestamp,
  }) {
    return EnergyData(
      deviceId: deviceId ?? this.deviceId,
      powerKw: powerKw ?? this.powerKw,
      energyKwh: energyKwh ?? this.energyKwh,
      timestamp: timestamp ?? this.timestamp,
    );
  }

  @override
  String toString() {
    return 'EnergyData(deviceId: $deviceId, powerKw: ${powerKw.toStringAsFixed(2)}, '
        'energyKwh: ${energyKwh.toStringAsFixed(2)}, timestamp: $timestamp)';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;

    return other is EnergyData &&
        other.deviceId == deviceId &&
        (other.powerKw - powerKw).abs() < 0.001 &&
        (other.energyKwh - energyKwh).abs() < 0.001 &&
        other.timestamp.difference(timestamp).inSeconds.abs() < 1;
  }

  @override
  int get hashCode {
    return deviceId.hashCode ^
        powerKw.hashCode ^
        energyKwh.hashCode ^
        timestamp.hashCode;
  }
}

// Модель для щоденної статистики енергії
class DailyEnergy {
  final String deviceId;
  final DateTime date;
  final double totalEnergyKwh;
  final double maxPowerKw;
  final double avgPowerKw;
  final double operatingHours;
  final int dataPoints;

  DailyEnergy({
    required this.deviceId,
    required this.date,
    required this.totalEnergyKwh,
    required this.maxPowerKw,
    required this.avgPowerKw,
    required this.operatingHours,
    required this.dataPoints,
  });

  factory DailyEnergy.fromJson(Map<String, dynamic> json) {
    return DailyEnergy(
      deviceId: json['device_id'] ?? json['deviceId'],
      date: DateTime.parse(json['date']),
      totalEnergyKwh:
          (json['total_energy_kwh'] ?? json['totalEnergyKwh'] ?? 0).toDouble(),
      maxPowerKw: (json['max_power_kw'] ?? json['maxPowerKw'] ?? 0).toDouble(),
      avgPowerKw: (json['avg_power_kw'] ?? json['avgPowerKw'] ?? 0).toDouble(),
      operatingHours:
          (json['operating_hours'] ?? json['operatingHours'] ?? 0).toDouble(),
      dataPoints: json['data_points'] ?? json['dataPoints'] ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'deviceId': deviceId,
      'date': date.toIso8601String().split('T')[0],
      'totalEnergyKwh': totalEnergyKwh,
      'maxPowerKw': maxPowerKw,
      'avgPowerKw': avgPowerKw,
      'operatingHours': operatingHours,
      'dataPoints': dataPoints,
    };
  }

  // Розрахунок ефективності
  double get efficiency {
    if (operatingHours == 0) return 0;
    return totalEnergyKwh / operatingHours;
  }

  // Розрахунок коефіцієнта використання
  double get utilizationFactor {
    if (maxPowerKw == 0) return 0;
    return avgPowerKw / maxPowerKw;
  }

  @override
  String toString() {
    return 'DailyEnergy(date: ${date.toString().split(' ')[0]}, '
        'energy: ${totalEnergyKwh.toStringAsFixed(2)} kWh, '
        'maxPower: ${maxPowerKw.toStringAsFixed(2)} kW)';
  }
}

// Модель для погодинної статистики
class HourlyEnergy {
  final DateTime hour;
  final double avgPowerKw;
  final double maxPowerKw;
  final double energyKwh;
  final int dataPoints;

  HourlyEnergy({
    required this.hour,
    required this.avgPowerKw,
    required this.maxPowerKw,
    required this.energyKwh,
    required this.dataPoints,
  });

  factory HourlyEnergy.fromJson(Map<String, dynamic> json) {
    return HourlyEnergy(
      hour: DateTime.parse(json['hour']),
      avgPowerKw: (json['avg_power_kw'] ?? json['avgPowerKw'] ?? 0).toDouble(),
      maxPowerKw: (json['max_power_kw'] ?? json['maxPowerKw'] ?? 0).toDouble(),
      energyKwh: (json['energy_kwh'] ?? json['energyKwh'] ?? 0).toDouble(),
      dataPoints: json['data_points'] ?? json['dataPoints'] ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'hour': hour.toIso8601String(),
      'avgPowerKw': avgPowerKw,
      'maxPowerKw': maxPowerKw,
      'energyKwh': energyKwh,
      'dataPoints': dataPoints,
    };
  }

  String get hourLabel {
    return '${hour.hour.toString().padLeft(2, '0')}:00';
  }

  @override
  String toString() {
    return 'HourlyEnergy($hourLabel: ${energyKwh.toStringAsFixed(2)} kWh)';
  }
}

// Модель для енергетичної статистики
class EnergyStatistics {
  final double totalEnergy;
  final double averagePower;
  final double peakPower;
  final double minPower;
  final Duration operatingTime;
  final int dataPoints;
  final DateTime? firstDataPoint;
  final DateTime? lastDataPoint;

  EnergyStatistics({
    required this.totalEnergy,
    required this.averagePower,
    required this.peakPower,
    required this.minPower,
    required this.operatingTime,
    required this.dataPoints,
    this.firstDataPoint,
    this.lastDataPoint,
  });

  factory EnergyStatistics.fromEnergyDataList(List<EnergyData> data) {
    if (data.isEmpty) {
      return EnergyStatistics(
        totalEnergy: 0,
        averagePower: 0,
        peakPower: 0,
        minPower: 0,
        operatingTime: Duration.zero,
        dataPoints: 0,
      );
    }

    // Сортуємо за часом
    final sortedData = List<EnergyData>.from(data)
      ..sort((a, b) => a.timestamp.compareTo(b.timestamp));

    final totalEnergy = sortedData.last.energyKwh;
    final powers = sortedData.map((d) => d.powerKw).toList();
    final peakPower = powers.reduce((a, b) => a > b ? a : b);
    final minPower = powers.reduce((a, b) => a < b ? a : b);
    final averagePower = powers.reduce((a, b) => a + b) / powers.length;

    // Розраховуємо час роботи (коли потужність > 0.1 kW)
    Duration operatingTime = Duration.zero;
    for (int i = 1; i < sortedData.length; i++) {
      if (sortedData[i - 1].powerKw > 0.1) {
        operatingTime +=
            sortedData[i].timestamp.difference(sortedData[i - 1].timestamp);
      }
    }

    return EnergyStatistics(
      totalEnergy: totalEnergy,
      averagePower: averagePower,
      peakPower: peakPower,
      minPower: minPower,
      operatingTime: operatingTime,
      dataPoints: data.length,
      firstDataPoint: sortedData.first.timestamp,
      lastDataPoint: sortedData.last.timestamp,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'totalEnergy': totalEnergy,
      'averagePower': averagePower,
      'peakPower': peakPower,
      'minPower': minPower,
      'operatingTimeMinutes': operatingTime.inMinutes,
      'dataPoints': dataPoints,
      'firstDataPoint': firstDataPoint?.toIso8601String(),
      'lastDataPoint': lastDataPoint?.toIso8601String(),
    };
  }

  String get operatingTimeFormatted {
    final hours = operatingTime.inHours;
    final minutes = operatingTime.inMinutes % 60;
    return '${hours}г ${minutes}хв';
  }

  double get capacityFactor {
    if (peakPower == 0) return 0;
    return averagePower / peakPower;
  }
}

// Енум для періодів
enum EnergyPeriod {
  today,
  week,
  month,
  twoMonths,
  year,
  all;

  String get label {
    switch (this) {
      case EnergyPeriod.today:
        return 'Сьогодні';
      case EnergyPeriod.week:
        return '7 днів';
      case EnergyPeriod.month:
        return '30 днів';
      case EnergyPeriod.twoMonths:
        return '60 днів';
      case EnergyPeriod.year:
        return '1 рік';
      case EnergyPeriod.all:
        return 'Весь час';
    }
  }

  String get apiValue {
    switch (this) {
      case EnergyPeriod.today:
        return 'today';
      case EnergyPeriod.week:
        return '7d';
      case EnergyPeriod.month:
        return '30d';
      case EnergyPeriod.twoMonths:
        return '60d';
      case EnergyPeriod.year:
        return '1y';
      case EnergyPeriod.all:
        return 'all';
    }
  }

  DateTime getStartDate() {
    final now = DateTime.now();
    switch (this) {
      case EnergyPeriod.today:
        return DateTime(now.year, now.month, now.day);
      case EnergyPeriod.week:
        return now.subtract(const Duration(days: 7));
      case EnergyPeriod.month:
        return now.subtract(const Duration(days: 30));
      case EnergyPeriod.twoMonths:
        return now.subtract(const Duration(days: 60));
      case EnergyPeriod.year:
        return now.subtract(const Duration(days: 365));
      case EnergyPeriod.all:
        return DateTime(2000); // Дуже давня дата
    }
  }
}

// Розширення для фільтрації
extension EnergyDataFilter on List<EnergyData> {
  List<EnergyData> lastHours(int hours) {
    final start = DateTime.now().subtract(Duration(hours: hours));
    return where((data) => data.timestamp.isAfter(start)).toList();
  }

  List<EnergyData> lastDays(int days) {
    final start = DateTime.now().subtract(Duration(days: days));
    return where((data) => data.timestamp.isAfter(start)).toList();
  }

  List<EnergyData> today() {
    final now = DateTime.now();
    final startOfDay = DateTime(now.year, now.month, now.day);
    return where((data) => data.timestamp.isAfter(startOfDay)).toList();
  }
}
