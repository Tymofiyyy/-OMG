// lib/screens/energy_chart_screen.dart - ОПТИМІЗОВАНА ВЕРСІЯ
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'dart:async';
import 'dart:math' as math;
import '../models/device.dart';
import '../models/energy_data.dart';
import '../services/energy_service.dart' as service;
import '../providers/mqtt_provider.dart';
import '../providers/device_provider.dart';

class EnergyChartScreen extends StatefulWidget {
  final Device device;

  const EnergyChartScreen({super.key, required this.device});

  @override
  State<EnergyChartScreen> createState() => _EnergyChartScreenState();
}

class _EnergyChartScreenState extends State<EnergyChartScreen>
    with SingleTickerProviderStateMixin {
  // Сервіси
  final service.EnergyService _energyService = service.EnergyService();

  // Дані для графіків
  List<EnergyData> _todayData = [];
  List<service.DailyEnergy> _dailyData = [];
  List<service.HourlyEnergy> _hourlyData = [];

  // Стан
  bool _isLoading = true;
  String _selectedDailyPeriod = '30d';

  // Таймери та підписки
  Timer? _autoRefreshTimer;
  StreamSubscription? _energyStreamSubscription;

  // Анімація
  late AnimationController _animationController;

  // Статистика
  int _liveUpdatesCount = 0;
  DateTime? _lastLiveUpdate;

  @override
  void initState() {
    super.initState();

    _animationController = AnimationController(
      duration: const Duration(milliseconds: 300),
      vsync: this,
    );

    _initializeData();
  }

  Future<void> _initializeData() async {
    // 1. Завантажуємо дані з сервера
    await _loadAllData();

    // 2. Підписуємось на live оновлення
    _subscribeToLiveUpdates();

    // 3. Запускаємо автооновлення кожні 10 секунд
    _startAutoRefresh();

    // 4. Плануємо очищення опівночі
    _scheduleMiddnightReset();
  }

  Future<void> _loadAllData() async {
    if (!mounted) return;

    setState(() => _isLoading = true);

    try {
      // Завантажуємо всі три типи даних паралельно
      final results = await Future.wait([
        _energyService.getTodayData(widget.device.deviceId),
        _energyService.getDailyData(
            widget.device.deviceId, _selectedDailyPeriod),
        _energyService.getHourlyData(widget.device.deviceId),
      ]);

      if (mounted) {
        setState(() {
          _todayData = results[0] as List<EnergyData>;
          _dailyData = results[1] as List<service.DailyEnergy>;
          _hourlyData = results[2] as List<service.HourlyEnergy>;
          _isLoading = false;
        });

        print('📊 Data loaded: ${_todayData.length} today points, '
            '${_dailyData.length} daily records, ${_hourlyData.length} hourly records');
      }
    } catch (e) {
      print('❌ Error loading data: $e');
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _subscribeToLiveUpdates() {
    print('📡 Subscribing to energy updates...');

    _energyStreamSubscription = _energyService.energyUpdateStream.listen(
      (event) {
        print('📨 Stream event received: ${event['type']}');
        if (event['deviceId'] == widget.device.deviceId) {
          final data = event['data'] as EnergyData;
          _handleLiveUpdate(data);
        }
      },
      onError: (error) {
        print('❌ Stream error: $error');
      },
      onDone: () {
        print('⚠️ Stream closed');
      },
    );
  }

  void _handleLiveUpdate(EnergyData newData) {
    if (!mounted) return;

    setState(() {
      // Перевіряємо чи це не дублікат
      final exists = _todayData.any(
          (d) => d.timestamp.difference(newData.timestamp).inSeconds.abs() < 2);

      if (!exists) {
        // Додаємо нову точку
        _todayData.add(newData);

        // Сортуємо за часом
        _todayData.sort((a, b) => a.timestamp.compareTo(b.timestamp));

        // Обмежуємо кількість точок (макс 1000 для продуктивності)
        if (_todayData.length > 1000) {
          _todayData = _todayData.sublist(_todayData.length - 1000);
        }

        _liveUpdatesCount++;
        _lastLiveUpdate = DateTime.now();

        // Анімація індикатора
        _animationController.forward().then((_) {
          _animationController.reverse();
        });

        print('🔴 Live update #$_liveUpdatesCount: '
            '${newData.powerKw.toStringAsFixed(2)} kW at '
            '${newData.timestamp.toString().substring(11, 19)}');
      }
    });

    // Оновлюємо погодинні дані якщо потрібно
    _updateHourlyDataIfNeeded();
  }

  void _updateHourlyDataIfNeeded() {
    final now = DateTime.now();
    if (_hourlyData.isEmpty ||
        _hourlyData.last.hour.hour < now.hour ||
        _hourlyData.last.hour.day < now.day) {
      // Нова година почалася - оновлюємо погодинні дані
      _energyService.getHourlyData(widget.device.deviceId).then((data) {
        if (mounted) {
          setState(() {
            _hourlyData = data;
          });
        }
      });
    }
  }

  void _startAutoRefresh() {
    // Автооновлення кожні 10 секунд
    _autoRefreshTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted) {
        _loadTodayData();
      }
    });
  }

  Future<void> _loadTodayData() async {
    final data = await _energyService.getTodayData(widget.device.deviceId);
    if (mounted) {
      setState(() {
        _todayData = data;
      });
    }
  }

  void _scheduleMiddnightReset() {
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    final timeUntilMidnight = tomorrow.difference(now);

    Timer(timeUntilMidnight, () {
      print('🌙 Midnight reset triggered');

      // Очищаємо кеш
      _energyService.clearDayCache(widget.device.deviceId);

      // Очищаємо локальні дані
      if (mounted) {
        setState(() {
          _todayData = [];
          _hourlyData = [];
          _liveUpdatesCount = 0;
          _lastLiveUpdate = null;
        });

        // Перезавантажуємо дані
        _loadAllData();

        // Плануємо наступне очищення
        _scheduleMiddnightReset();
      }
    });
  }

  @override
  void dispose() {
    _autoRefreshTimer?.cancel();
    _energyStreamSubscription?.cancel();
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Consumer2<MqttProvider, DeviceProvider>(
      builder: (context, mqttProvider, deviceProvider, _) {
        final currentDevice = deviceProvider.devices.firstWhere(
          (d) => d.deviceId == widget.device.deviceId,
          orElse: () => widget.device,
        );

        return Scaffold(
          appBar: _buildAppBar(mqttProvider.isConnected),
          body: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _loadAllData,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        _buildStatusCard(currentDevice),
                        const SizedBox(height: 16),
                        _buildPowerChart(),
                        const SizedBox(height: 16),
                        _buildEnergyChart(),
                        const SizedBox(height: 16),
                        _buildDailyEnergyChart(),
                      ],
                    ),
                  ),
                ),
        );
      },
    );
  }

  PreferredSizeWidget _buildAppBar(bool isConnected) {
    return AppBar(
      title: Text('Енергія - ${widget.device.name}'),
      backgroundColor: const Color(0xFF3B82F6),
      foregroundColor: Colors.white,
      actions: [
        // Live індикатор
        AnimatedBuilder(
          animation: _animationController,
          builder: (context, child) {
            return Container(
              margin: const EdgeInsets.all(8),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: isConnected ? Colors.green : Colors.red,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.circle,
                    size: 8,
                    color: Colors.white.withOpacity(
                        _animationController.value > 0.5 ? 1.0 : 0.5),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    isConnected ? 'LIVE' : 'OFFLINE',
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
        // Меню
        PopupMenuButton<String>(
          onSelected: (value) async {
            switch (value) {
              case 'refresh':
                await _loadAllData();
                break;
              case 'test':
                await _energyService.generateTestData(widget.device.deviceId);
                await _loadAllData();
                break;
              case 'clear':
                _energyService.clearAllCache();
                setState(() {
                  _todayData = [];
                  _dailyData = [];
                  _hourlyData = [];
                });
                break;
            }
          },
          itemBuilder: (context) => [
            const PopupMenuItem(
              value: 'refresh',
              child: Row(
                children: [
                  Icon(Icons.refresh, color: Colors.blue),
                  SizedBox(width: 8),
                  Text('Оновити дані'),
                ],
              ),
            ),
            const PopupMenuItem(
              value: 'test',
              child: Row(
                children: [
                  Icon(Icons.science, color: Colors.orange),
                  SizedBox(width: 8),
                  Text('Тестові дані'),
                ],
              ),
            ),
            const PopupMenuItem(
              value: 'clear',
              child: Row(
                children: [
                  Icon(Icons.delete_outline, color: Colors.red),
                  SizedBox(width: 8),
                  Text('Очистити кеш'),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildStatusCard(Device device) {
    final powerKw = device.status?.powerKw ?? 0.0;
    final energyKwh = device.status?.energyKwh ?? 0.0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Поточний стан',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                if (_lastLiveUpdate != null)
                  Text(
                    'Оновлено: ${DateFormat('HH:mm:ss').format(_lastLiveUpdate!)}',
                    style: const TextStyle(fontSize: 12, color: Colors.grey),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _MetricCard(
                    title: 'Потужність',
                    value: '${powerKw.toStringAsFixed(2)} kW',
                    icon: Icons.flash_on,
                    color: Colors.orange,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _MetricCard(
                    title: 'Енергія',
                    value: '${energyKwh.toStringAsFixed(2)} kWh',
                    icon: Icons.battery_charging_full,
                    color: Colors.green,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: powerKw / 3.5, // Максимум 3.5 kW
              backgroundColor: Colors.grey[200],
              valueColor: AlwaysStoppedAnimation<Color>(
                powerKw > 2.5
                    ? Colors.red
                    : powerKw > 1.5
                        ? Colors.orange
                        : Colors.green,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Точок даних: ${_todayData.length} | Live оновлень: $_liveUpdatesCount',
              style: const TextStyle(fontSize: 11, color: Colors.grey),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPowerChart() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Потужність протягом дня',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.orange[100],
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(
                    'kW',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.orange,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 200,
              child: _todayData.length < 2
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.hourglass_empty,
                              size: 48, color: Colors.grey[300]),
                          const SizedBox(height: 8),
                          const Text('Очікування даних...',
                              style: TextStyle(color: Colors.grey)),
                        ],
                      ),
                    )
                  : LineChart(_createPowerChartData()),
            ),
          ],
        ),
      ),
    );
  }

  LineChartData _createPowerChartData() {
    final spots = _todayData.asMap().entries.map((entry) {
      return FlSpot(entry.key.toDouble(), entry.value.powerKw);
    }).toList();

    final maxPower = _todayData.isEmpty
        ? 3.5
        : _todayData.map((d) => d.powerKw).reduce(math.max) * 1.2;

    return LineChartData(
      gridData: const FlGridData(show: true),
      titlesData: FlTitlesData(
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            interval: _todayData.length > 100 ? _todayData.length / 4 : 20,
            getTitlesWidget: (value, meta) {
              final index = value.toInt();
              if (index >= 0 && index < _todayData.length) {
                return SideTitleWidget(
                  axisSide: meta.axisSide,
                  child: Text(
                    DateFormat('HH:mm').format(_todayData[index].timestamp),
                    style: const TextStyle(fontSize: 10),
                  ),
                );
              }
              return const SizedBox();
            },
          ),
        ),
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 40,
            getTitlesWidget: (value, meta) {
              return Text(
                value.toStringAsFixed(1),
                style: const TextStyle(fontSize: 12),
              );
            },
          ),
        ),
        rightTitles:
            const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
      ),
      borderData: FlBorderData(show: true),
      minX: 0,
      maxX: spots.isNotEmpty ? spots.last.x : 1,
      minY: 0,
      maxY: maxPower,
      lineBarsData: [
        LineChartBarData(
          spots: spots,
          isCurved: true,
          curveSmoothness: 0.3,
          color: Colors.orange,
          barWidth: 2,
          dotData: const FlDotData(show: false),
          belowBarData: BarAreaData(
            show: true,
            gradient: LinearGradient(
              colors: [
                Colors.orange.withOpacity(0.3),
                Colors.orange.withOpacity(0.0),
              ],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEnergyChart() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Накопичена енергія',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.green[100],
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(
                    'kWh',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.green,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 200,
              child: _todayData.length < 2
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.hourglass_empty,
                              size: 48, color: Colors.grey[300]),
                          const SizedBox(height: 8),
                          const Text('Очікування даних...',
                              style: TextStyle(color: Colors.grey)),
                        ],
                      ),
                    )
                  : LineChart(_createEnergyChartData()),
            ),
          ],
        ),
      ),
    );
  }

  LineChartData _createEnergyChartData() {
    final spots = _todayData.asMap().entries.map((entry) {
      return FlSpot(entry.key.toDouble(), entry.value.energyKwh);
    }).toList();

    final maxEnergy = _todayData.isEmpty
        ? 10.0
        : _todayData.map((d) => d.energyKwh).reduce(math.max) * 1.1;

    return LineChartData(
      gridData: const FlGridData(show: true),
      titlesData: FlTitlesData(
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            interval: _todayData.length > 100 ? _todayData.length / 4 : 20,
            getTitlesWidget: (value, meta) {
              final index = value.toInt();
              if (index >= 0 && index < _todayData.length) {
                return SideTitleWidget(
                  axisSide: meta.axisSide,
                  child: Text(
                    DateFormat('HH:mm').format(_todayData[index].timestamp),
                    style: const TextStyle(fontSize: 10),
                  ),
                );
              }
              return const SizedBox();
            },
          ),
        ),
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 50,
            getTitlesWidget: (value, meta) {
              return Text(
                value.toStringAsFixed(1),
                style: const TextStyle(fontSize: 12),
              );
            },
          ),
        ),
        rightTitles:
            const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
      ),
      borderData: FlBorderData(show: true),
      minX: 0,
      maxX: spots.isNotEmpty ? spots.last.x : 1,
      minY: 0,
      maxY: maxEnergy,
      lineBarsData: [
        LineChartBarData(
          spots: spots,
          isCurved: true,
          curveSmoothness: 0.3,
          color: Colors.green,
          barWidth: 2,
          dotData: const FlDotData(show: false),
          belowBarData: BarAreaData(
            show: true,
            gradient: LinearGradient(
              colors: [
                Colors.green.withOpacity(0.3),
                Colors.green.withOpacity(0.0),
              ],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDailyEnergyChart() {
    final periodOptions = {
      '7d': '7 днів',
      '30d': '30 днів',
      '60d': '60 днів',
      '1y': '1 рік',
      'all': 'Весь час',
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Щоденна енергія',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            // Селектор періоду
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: periodOptions.entries.map((entry) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(entry.value),
                      selected: _selectedDailyPeriod == entry.key,
                      onSelected: (selected) async {
                        if (selected) {
                          setState(() {
                            _selectedDailyPeriod = entry.key;
                          });
                          // Перезавантажуємо дані для нового періоду
                          final data = await _energyService.getDailyData(
                              widget.device.deviceId, entry.key);
                          if (mounted) {
                            setState(() {
                              _dailyData = data;
                            });
                          }
                        }
                      },
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 250,
              child: _dailyData.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.calendar_today,
                              size: 48, color: Colors.grey[300]),
                          const SizedBox(height: 8),
                          const Text('Немає даних за період',
                              style: TextStyle(color: Colors.grey)),
                        ],
                      ),
                    )
                  : BarChart(_createDailyChartData()),
            ),
          ],
        ),
      ),
    );
  }

  BarChartData _createDailyChartData() {
    final spots = _dailyData.asMap().entries.map((entry) {
      return BarChartGroupData(
        x: entry.key,
        barRods: [
          BarChartRodData(
            toY: entry.value.totalEnergyKwh,
            gradient: LinearGradient(
              colors: [Colors.blue[600]!, Colors.blue[400]!],
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
            ),
            width: _dailyData.length > 30 ? 6 : 16,
            borderRadius: BorderRadius.circular(4),
          ),
        ],
      );
    }).toList();

    final maxEnergy = _dailyData.isEmpty
        ? 10.0
        : _dailyData.map((d) => d.totalEnergyKwh).reduce(math.max) * 1.2;

    return BarChartData(
      alignment: BarChartAlignment.spaceAround,
      maxY: maxEnergy,
      barGroups: spots,
      gridData: FlGridData(
        show: true,
        drawVerticalLine: false,
        horizontalInterval: maxEnergy / 5,
      ),
      titlesData: FlTitlesData(
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            getTitlesWidget: (value, meta) {
              final index = value.toInt();
              if (index >= 0 && index < _dailyData.length) {
                final showLabel = _dailyData.length <= 7 ||
                    index % (_dailyData.length ~/ 7) == 0;
                if (showLabel) {
                  return SideTitleWidget(
                    axisSide: meta.axisSide,
                    child: Text(
                      DateFormat('d.MM').format(_dailyData[index].date),
                      style: const TextStyle(fontSize: 9),
                    ),
                  );
                }
              }
              return const SizedBox();
            },
          ),
        ),
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 50,
            getTitlesWidget: (value, meta) {
              return Text(
                '${value.toStringAsFixed(1)}',
                style: const TextStyle(fontSize: 10),
              );
            },
          ),
        ),
        rightTitles:
            const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
      ),
      borderData: FlBorderData(show: false),
      barTouchData: BarTouchData(
        touchTooltipData: BarTouchTooltipData(
          getTooltipItem: (group, groupIndex, rod, rodIndex) {
            final data = _dailyData[group.x];
            return BarTooltipItem(
              '${DateFormat('dd.MM.yyyy').format(data.date)}\n'
              '${rod.toY.toStringAsFixed(2)} kWh',
              const TextStyle(color: Colors.white, fontSize: 12),
            );
          },
        ),
      ),
    );
  }
}

// Допоміжний віджет для метрик
class _MetricCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;

  const _MetricCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 4),
              Text(
                title,
                style: TextStyle(fontSize: 12, color: Colors.grey[600]),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
