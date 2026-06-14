import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models.dart';
import 'package:intl/intl.dart';

class RoutineService {
  static const _cachePrefix = 'routine_cache_';
  static const _days = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

  final SupabaseClient supabase;

  RoutineService(this.supabase);

  static List<DayRoutine> emptyWeek() => _days
      .map((day) => DayRoutine(day: day, classes: const []))
      .toList(growable: false);

  Future<List<DayRoutine>> loadCachedFor(
    String userId,
    String batch,
    String section,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString(_cacheKey(userId, batch, section));
    if (cached == null) return emptyWeek();

    try {
      final decoded = json.decode(cached) as List<dynamic>;
      return _fromJsonList(decoded);
    } catch (_) {
      await prefs.remove(_cacheKey(userId, batch, section));
      return emptyWeek();
    }
  }

  Future<List<DayRoutine>> fetchFor(
    String userId,
    String batch,
    String section,
  ) async {
    final key = _cacheKey(userId, batch, section);
    final prefs = await SharedPreferences.getInstance();

    final data = await supabase
        .from('class_routines')
        .select(
          'day_of_week, start_time, end_time, course_code, course_name, teacher, room',
        )
        .ilike('batch', batch.trim())
        .ilike('section', section.trim())
        .order('start_time', ascending: true);

    final routines = _groupByDay(data);

    if (_hasAnyClass(routines)) {
      await prefs.setString(key, json.encode(_toJsonList(routines)));
    } else {
      await prefs.remove(key);
    }

    return routines;
  }

  String _cacheKey(String userId, String batch, String section) {
    final normalizedSection = section.trim().toUpperCase();
    return '$_cachePrefix${userId}_${batch.trim()}_$normalizedSection';
  }

  List<DayRoutine> _groupByDay(List<dynamic> rows) {
    final Map<String, List<ClassEntry>> map = {};
    for (final r in rows) {
      final dayRaw = (r['day_of_week'] ?? '').toString();
      final day = _toAbbr(dayRaw);

      final start = r['start_time']?.toString() ?? '';
      final end = r['end_time']?.toString() ?? '';
      final time = _formatTimeRange(start, end);

      final entry = ClassEntry(
        time: time,
        courseCode: (r['course_code'] ?? '').toString(),
        courseName: (r['course_name'] ?? r['course_code'] ?? '').toString(),
        teacher: (r['teacher'] ?? '').toString(),
        room: (r['room'] ?? '').toString(),
      );

      map.putIfAbsent(day, () => []).add(entry);
    }

    return _days
        .map((d) => DayRoutine(day: d, classes: map[d] ?? []))
        .toList(growable: false);
  }

  bool _hasAnyClass(List<DayRoutine> routines) {
    return routines.any((day) => day.classes.isNotEmpty);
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
    // fallback: take first 3 chars capitalized
    return day.length >= 3
        ? '${day.substring(0, 1).toUpperCase()}${day.substring(1, 3).toLowerCase()}'
        : day;
  }

  String _formatTimeRange(String start, String end) {
    try {
      // start/end may be like "13:00:00" or "13:00"
      String parse(String s) {
        final parts = s.split(':');
        if (parts.length >= 2) {
          final h = int.tryParse(parts[0]) ?? 0;
          final m = int.tryParse(parts[1]) ?? 0;
          final dt = DateTime(0, 1, 1, h, m);
          return DateFormat('h:mm a').format(dt);
        }
        return s;
      }

      final s1 = parse(start);
      final s2 = parse(end);
      return '$s1 - $s2';
    } catch (_) {
      return '$start - $end';
    }
  }

  List<dynamic> _toJsonList(List<DayRoutine> list) => list
      .map(
        (d) => {
          'day': d.day,
          'classes': d.classes
              .map(
                (c) => {
                  'time': c.time,
                  'courseCode': c.courseCode,
                  'courseName': c.courseName,
                  'teacher': c.teacher,
                  'room': c.room,
                },
              )
              .toList(),
        },
      )
      .toList();

  List<DayRoutine> _fromJsonList(List<dynamic> jsonList) => jsonList.map((d) {
    final classes =
        (d['classes'] as List<dynamic>?)
            ?.map(
              (c) => ClassEntry(
                time: (c['time'] ?? '').toString(),
                courseCode: (c['courseCode'] ?? '').toString(),
                courseName: (c['courseName'] ?? '').toString(),
                teacher: (c['teacher'] ?? '').toString(),
                room: (c['room'] ?? '').toString(),
              ),
            )
            .toList() ??
        [];
    return DayRoutine(day: (d['day'] ?? '').toString(), classes: classes);
  }).toList();
}
