import 'dart:convert';

import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models.dart';

class BusRoutineService {
  static const _cacheKey = 'bus_routine_cache';
  static const _days = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

  final SupabaseClient supabase;

  BusRoutineService(this.supabase);

  static List<DayBusRoutine> emptyWeek() => _days
      .map(
        (day) => DayBusRoutine(
          day: day,
          startingBuses: const [],
          returningBuses: const [],
        ),
      )
      .toList(growable: false);

  Future<List<DayBusRoutine>> loadCached() async {
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString(_cacheKey);
    if (cached == null) return emptyWeek();

    try {
      final decoded = json.decode(cached) as List<dynamic>;
      return _fromJsonList(decoded);
    } catch (_) {
      await prefs.remove(_cacheKey);
      return emptyWeek();
    }
  }

  Future<List<DayBusRoutine>> fetch() async {
    final prefs = await SharedPreferences.getInstance();
    final data = await supabase
        .from('bus_routines')
        .select('day_of_week, trip_type, scheduled_time')
        .order('scheduled_time', ascending: true);

    final routines = _groupByDay(data);
    if (_hasAnyBus(routines)) {
      await prefs.setString(_cacheKey, json.encode(_toJsonList(routines)));
    } else {
      await prefs.remove(_cacheKey);
    }

    return routines;
  }

  List<DayBusRoutine> _groupByDay(List<dynamic> rows) {
    final starting = <String, List<BusEntry>>{};
    final returning = <String, List<BusEntry>>{};

    for (final row in rows) {
      final day = _toAbbr((row['day_of_week'] ?? '').toString());
      if (day.isEmpty) continue;

      final tripType = (row['trip_type'] ?? '').toString();
      final isStarting = _isStartingTrip(tripType);
      final time = _formatTime(row['scheduled_time']?.toString() ?? '');

      final entry = BusEntry(
        time: time,
        route: isStarting ? 'To University' : 'To Home',
        busNumber: tripType.trim().isEmpty ? 'Bus' : tripType.trim(),
      );

      final target = isStarting ? starting : returning;
      target.putIfAbsent(day, () => []).add(entry);
    }

    return _days
        .map(
          (day) => DayBusRoutine(
            day: day,
            startingBuses: starting[day] ?? [],
            returningBuses: returning[day] ?? [],
          ),
        )
        .toList(growable: false);
  }

  bool _isStartingTrip(String tripType) {
    final value = tripType.toLowerCase();
    return value.contains('start') ||
        value.contains('university') ||
        value.contains('campus') ||
        value.contains('to_uni') ||
        value == 'up';
  }

  bool _hasAnyBus(List<DayBusRoutine> routines) {
    return routines.any(
      (day) => day.startingBuses.isNotEmpty || day.returningBuses.isNotEmpty,
    );
  }

  String _toAbbr(String day) {
    if (day.isEmpty) return '';
    final lower = day.toLowerCase();
    if (lower.startsWith('sun')) return 'Sun';
    if (lower.startsWith('mon')) return 'Mon';
    if (lower.startsWith('tue')) return 'Tue';
    if (lower.startsWith('wed')) return 'Wed';
    if (lower.startsWith('thu')) return 'Thu';
    if (lower.startsWith('fri')) return 'Fri';
    if (lower.startsWith('sat')) return 'Sat';
    return day.length >= 3
        ? '${day.substring(0, 1).toUpperCase()}${day.substring(1, 3).toLowerCase()}'
        : day;
  }

  String _formatTime(String raw) {
    try {
      final parts = raw.split(':');
      if (parts.length < 2) return raw;
      final hour = int.tryParse(parts[0]) ?? 0;
      final minute = int.tryParse(parts[1]) ?? 0;
      return DateFormat('h:mm a').format(DateTime(0, 1, 1, hour, minute));
    } catch (_) {
      return raw;
    }
  }

  List<dynamic> _toJsonList(List<DayBusRoutine> list) => list
      .map(
        (day) => {
          'day': day.day,
          'startingBuses': day.startingBuses.map(_busToJson).toList(),
          'returningBuses': day.returningBuses.map(_busToJson).toList(),
        },
      )
      .toList();

  Map<String, String> _busToJson(BusEntry bus) => {
    'time': bus.time,
    'route': bus.route,
    'busNumber': bus.busNumber,
  };

  List<DayBusRoutine> _fromJsonList(List<dynamic> jsonList) =>
      jsonList.map((day) {
        return DayBusRoutine(
          day: (day['day'] ?? '').toString(),
          startingBuses: _busListFromJson(day['startingBuses']),
          returningBuses: _busListFromJson(day['returningBuses']),
        );
      }).toList();

  List<BusEntry> _busListFromJson(dynamic raw) {
    return (raw as List<dynamic>?)
            ?.map(
              (bus) => BusEntry(
                time: (bus['time'] ?? '').toString(),
                route: (bus['route'] ?? '').toString(),
                busNumber: (bus['busNumber'] ?? '').toString(),
              ),
            )
            .toList() ??
        [];
  }
}
