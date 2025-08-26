// lib/services/energy_service.dart - ВИПРАВЛЕНА ВЕРСІЯ
import 'dart:async';
import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/energy_data.dart';
import '../config/app_config.dart';

class EnergyService {
  static final EnergyService _instance = EnergyService._internal();
  factory EnergyService() => _instance;
  EnergyService._internal() {
    print('🔧 EnergyService initialized');
  }

  final Dio _dio = Dio(BaseOptions(
    baseUrl: AppConfig.apiUrl,
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 10),
  ));

  // Локальний кеш
  final Map<String, List<EnergyData>> _todayCache = {};
  final Map<String, List<DailyEnergy>> _dailyCache = {};
  final Map<String, List<HourlyEnergy>> _hourlyCache = {};

  DateTime? _lastFetch;
  final Duration _minFetchInterval = const Duration(seconds: 10);

  // ВАЖЛИВО: Stream controller для реального часу
  final StreamController<Map<String, dynamic>> _energyUpdateController =
      StreamController<Map<String, dynamic>>.broadcast();

  Stream<Map<String, dynamic>> get energyUpdateStream =>
      _energyUpdateController.stream;

  Future<String?> _getToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('authToken');
  }

  // Отримати дані за сьогодні
  Future<List<EnergyData>> getTodayData(String deviceId,
      {bool forceRefresh = false}) async {
    try {
      // Використовуємо кеш якщо можна
      if (!forceRefresh &&
          _todayCache.containsKey(deviceId) &&
          _lastFetch != null &&
          DateTime.now().difference(_lastFetch!) < _minFetchInterval) {
        print('📦 Using cached data: ${_todayCache[deviceId]!.length} points');
        return List.from(_todayCache[deviceId]!);
      }

      final token = await _getToken();
      if (token == null) {
        print('❌ No auth token');
        return _todayCache[deviceId] ?? [];
      }

      print('🔄 Loading from server...');

      final response = await _dio.get(
        '/devices/$deviceId/energy/today',
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );

      final List<dynamic> data = response.data;
      final energyData = data
          .map((item) => EnergyData(
                deviceId: item['device_id'],
                powerKw: (item['power_kw'] ?? 0).toDouble(),
                energyKwh: (item['energy_kwh'] ?? 0).toDouble(),
                timestamp: DateTime.parse(item['timestamp']),
              ))
          .toList();

      energyData.sort((a, b) => a.timestamp.compareTo(b.timestamp));

      _todayCache[deviceId] = energyData;
      _lastFetch = DateTime.now();

      print('✅ Loaded ${energyData.length} points');
      return energyData;
    } catch (e) {
      print('❌ Error: $e');
      return _todayCache[deviceId] ?? [];
    }
  }

  // ВАЖЛИВО: Зберегти нову точку і відправити в Stream
  Future<void> saveEnergyPoint(
      String deviceId, double powerKw, double energyKwh) async {
    try {
      final newPoint = EnergyData(
        deviceId: deviceId,
        powerKw: powerKw,
        energyKwh: energyKwh,
        timestamp: DateTime.now(),
      );

      // 1. Додаємо в кеш
      if (!_todayCache.containsKey(deviceId)) {
        _todayCache[deviceId] = [];
      }

      // Перевіряємо чи не дублікат
      final exists = _todayCache[deviceId]!.any((d) =>
          d.timestamp.difference(newPoint.timestamp).inSeconds.abs() < 1);

      if (!exists) {
        _todayCache[deviceId]!.add(newPoint);
        _todayCache[deviceId]!
            .sort((a, b) => a.timestamp.compareTo(b.timestamp));

        // Видаляємо старі точки
        final now = DateTime.now();
        final startOfDay = DateTime(now.year, now.month, now.day);
        _todayCache[deviceId]!
            .removeWhere((d) => d.timestamp.isBefore(startOfDay));

        // 2. ВАЖЛИВО: Відправляємо в Stream
        _energyUpdateController.add({
          'deviceId': deviceId,
          'data': newPoint,
          'type': 'new_point',
        });

        print(
            '📍 New point added and sent to stream: ${powerKw.toStringAsFixed(2)} kW');
      }

      // 3. Зберігаємо на сервер (асинхронно)
      final token = await _getToken();
      if (token != null) {
        _dio
            .post(
          '/devices/$deviceId/energy',
          data: {
            'powerKw': powerKw,
            'energyKwh': energyKwh,
          },
          options: Options(headers: {'Authorization': 'Bearer $token'}),
        )
            .then((_) {
          print('☁️ Saved to server');
        }).catchError((e) {
          print('⚠️ Server save failed: $e');
        });
      }
    } catch (e) {
      print('❌ Error saving: $e');
    }
  }

  // Отримати щоденні дані
  Future<List<DailyEnergy>> getDailyData(String deviceId, String period) async {
    try {
      final cacheKey = '$deviceId-$period';

      final token = await _getToken();
      if (token == null) {
        return _dailyCache[cacheKey] ?? [];
      }

      print('🔄 Loading daily data: $period');

      final response = await _dio.get(
        '/devices/$deviceId/energy/daily',
        queryParameters: {'period': period},
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );

      final List<dynamic> data = response.data;
      final dailyData = data
          .map((item) => DailyEnergy(
                deviceId: item['device_id'],
                date: DateTime.parse(item['date']),
                totalEnergyKwh: (item['total_energy_kwh'] ?? 0).toDouble(),
                maxPowerKw: (item['max_power_kw'] ?? 0).toDouble(),
                avgPowerKw: (item['avg_power_kw'] ?? 0).toDouble(),
                operatingHours: (item['operating_hours'] ?? 0).toDouble(),
                dataPoints: item['data_points'] ?? 0,
              ))
          .toList();

      dailyData.sort((a, b) => a.date.compareTo(b.date));
      _dailyCache[cacheKey] = dailyData;

      print('✅ Loaded ${dailyData.length} days');
      return dailyData;
    } catch (e) {
      print('❌ Error: $e');
      return [];
    }
  }

  // Отримати погодинні дані
  Future<List<HourlyEnergy>> getHourlyData(String deviceId) async {
    try {
      final token = await _getToken();
      if (token == null) {
        return _hourlyCache[deviceId] ?? [];
      }

      final response = await _dio.get(
        '/devices/$deviceId/energy/hourly',
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );

      final List<dynamic> data = response.data;
      final hourlyData = data
          .map((item) => HourlyEnergy(
                hour: DateTime.parse(item['hour']),
                avgPowerKw: (item['avg_power_kw'] ?? 0).toDouble(),
                maxPowerKw: (item['max_power_kw'] ?? 0).toDouble(),
                energyKwh: (item['energy_kwh'] ?? 0).toDouble(),
                dataPoints: item['data_points'] ?? 0,
              ))
          .toList();

      hourlyData.sort((a, b) => a.hour.compareTo(b.hour));
      _hourlyCache[deviceId] = hourlyData;

      return hourlyData;
    } catch (e) {
      print('❌ Error: $e');
      return [];
    }
  }

  void clearDayCache(String deviceId) {
    print('🌙 Clearing cache for $deviceId');
    _todayCache.remove(deviceId);
    _hourlyCache.remove(deviceId);
    _lastFetch = null;
  }

  void clearAllCache() {
    print('🗑️ Clearing all cache');
    _todayCache.clear();
    _dailyCache.clear();
    _hourlyCache.clear();
    _lastFetch = null;
  }

  Future<void> generateTestData(String deviceId) async {
    final now = DateTime.now();
    final startOfDay = DateTime(now.year, now.month, now.day, 6, 0);

    double totalEnergy = 0.0;
    final List<EnergyData> testData = [];

    for (int minutes = 0;
        minutes < now.difference(startOfDay).inMinutes;
        minutes += 5) {
      final timestamp = startOfDay.add(Duration(minutes: minutes));
      if (timestamp.isAfter(now)) break;

      final hour = timestamp.hour;
      double power = 0.0;

      if (hour >= 6 && hour < 9) {
        power = 0.5 + (hour - 6) * 0.5;
      } else if (hour >= 9 && hour < 17) {
        power = 2.0 + (hour - 12).abs() * 0.1;
      } else if (hour >= 17 && hour < 20) {
        power = 1.5 - (hour - 17) * 0.3;
      } else {
        power = 0.1;
      }

      power += (DateTime.now().millisecond % 100 - 50) / 100.0;
      power = power.clamp(0.0, 3.5);

      totalEnergy += power * (5.0 / 60.0);

      testData.add(EnergyData(
        deviceId: deviceId,
        powerKw: power,
        energyKwh: totalEnergy,
        timestamp: timestamp,
      ));
    }

    // Зберігаємо всі точки в кеш
    _todayCache[deviceId] = testData;

    // Відправляємо останню точку в stream
    if (testData.isNotEmpty) {
      _energyUpdateController.add({
        'deviceId': deviceId,
        'data': testData.last,
        'type': 'test_data',
      });

      // Зберігаємо останню точку на сервер
      await saveEnergyPoint(
          deviceId, testData.last.powerKw, testData.last.energyKwh);
    }

    print('✅ Generated ${testData.length} test points');
  }

  void dispose() {
    _energyUpdateController.close();
  }
}

// Моделі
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
}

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
}
