import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'models.dart';
import 'event_constants.dart';
import 'services/bus_routine_service.dart';
import 'services/routine_service.dart';
import 'sign_in_page.dart';
import 'user_profile_scope.dart';

final _supabase = Supabase.instance.client;

class _AppVersionInfo {
  final String version;
  final int buildNumber;
  final String downloadUrl;
  const _AppVersionInfo({
    required this.version,
    required this.buildNumber,
    required this.downloadUrl,
  });
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Timer _timer;
  late DateTime _now;

  static const _dayNames = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

  List<Map<String, dynamic>> _latestEvents = [];
  bool _eventsLoading = true;
  List<DayRoutine> _classRoutines = RoutineService.emptyWeek();
  List<DayBusRoutine> _busRoutines = BusRoutineService.emptyWeek();

  _AppVersionInfo? _availableUpdate;
  bool _updateDismissed = false;
  bool _updateDownloading = false;

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      setState(() => _now = DateTime.now());
    });
    _fetchTodayRoutine();
    _fetchBusRoutines();
    _fetchLatestEvents();
    _checkForUpdate();
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }


  Future<void> _checkForUpdate() async {
    try {
      final currentBuild = 7;

      final data = await _supabase
          .from('app_versions')
          .select()
          .order('build_number', ascending: false)
          .limit(1)
          .maybeSingle();

      if (data == null) return;

      final latestBuild = (data['build_number'] as int?) ?? 0;
      if (latestBuild > currentBuild && mounted) {
        setState(() {
          _availableUpdate = _AppVersionInfo(
            version: data['version'] as String? ?? '',
            buildNumber: latestBuild,
            downloadUrl: data['download_url'] as String? ?? '',
          );
          _updateDismissed = false;
        });
      }
    } catch (_) {
      // Silently ignore — update check is non-critical
    }
  }

  Future<void> _launchUpdate(String url) async {
    if (url.isEmpty) return;
    setState(() => _updateDownloading = true);
    try {
      final uri = Uri.parse(url);
      final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (launched && mounted) {
        // Give the OS a moment to start the download/install, then dismiss
        await Future.delayed(const Duration(seconds: 2));
        if (mounted) {
          setState(() {
            _updateDismissed = true;
            _updateDownloading = false;
          });
        }
      } else {
        if (mounted) setState(() => _updateDownloading = false);
      }
    } catch (_) {
      if (mounted) setState(() => _updateDownloading = false);
    }
  }

  // Data fetching

  Future<void> _fetchLatestEvents() async {
    try {
      final today = DateFormat('yyyy-MM-dd').format(DateTime.now());
      final scope = await loadCurrentUserProfileScope(_supabase);
      if (!scope.hasClassScope) {
        if (mounted) {
          setState(() {
            _latestEvents = [];
            _eventsLoading = false;
          });
        }
        return;
      }

      final data = await _supabase
          .from('events')
          .select()
          .eq('batch', scope.batch)
          .eq('section', scope.section)
          .gte('event_date', today)
          .order('event_date', ascending: true)
          .limit(3);
      if (mounted) {
        setState(() {
          _latestEvents = List<Map<String, dynamic>>.from(data);
          _eventsLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _eventsLoading = false);
    }
  }

  Future<void> _fetchTodayRoutine() async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;

    try {
      final scope = await loadCurrentUserProfileScope(_supabase);
      if (!scope.hasClassScope) {
        if (mounted) {
          setState(() => _classRoutines = RoutineService.emptyWeek());
        }
        return;
      }

      final service = RoutineService(_supabase);
      final cached = await service.loadCachedFor(
        userId,
        scope.batch,
        scope.section,
      );
      if (mounted) setState(() => _classRoutines = cached);

      final fetched = await service.fetchFor(
        userId,
        scope.batch,
        scope.section,
      );
      if (mounted) setState(() => _classRoutines = fetched);
    } catch (_) {
      // Keep cached routine on network errors.
    }
  }

  Future<void> _fetchBusRoutines() async {
    try {
      final service = BusRoutineService(_supabase);
      final cached = await service.loadCached();
      if (mounted) setState(() => _busRoutines = cached);

      final fetched = await service.fetch();
      if (mounted) setState(() => _busRoutines = fetched);
    } catch (_) {
      // Keep cached bus routine on network errors.
    }
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  String get _todayAbbr {
    final wd = _now.weekday; // 1=Mon, 7=Sun
    final idx = wd == 7 ? 0 : wd;
    return _dayNames[idx];
  }

  DayRoutine get _todayRoutine => _classRoutines.firstWhere(
    (d) => d.day == _todayAbbr,
    orElse: () => DayRoutine(day: _todayAbbr, classes: []),
  );

  DayBusRoutine get _todayBusRoutine => _busRoutines.firstWhere(
    (d) => d.day == _todayAbbr,
    orElse: () =>
        DayBusRoutine(day: _todayAbbr, startingBuses: [], returningBuses: []),
  );

  ({DateTime start, DateTime end})? _parseClassTime(String timeStr) {
    try {
      final parts = timeStr.split(RegExp(r'\s*-\s*'));
      if (parts.length < 2) return null;
      DateTime? parseHHMM(String s) {
        final p = s.trim().split(':');
        if (p.length < 2) return null;
        var h = int.parse(p[0]);
        final m = int.parse(p[1]);
        if (h >= 1 && h <= 7) h += 12;
        return DateTime(_now.year, _now.month, _now.day, h, m);
      }

      final start = parseHHMM(parts[0]);
      final end = parseHHMM(parts[1]);
      if (start == null || end == null) return null;
      return (start: start, end: end);
    } catch (_) {
      return null;
    }
  }

  _ClassStatus _classStatus(ClassEntry c) {
    final t = _parseClassTime(c.time);
    if (t == null) return _ClassStatus.upcoming;
    if (_now.isAfter(t.end)) return _ClassStatus.done;
    if (!_now.isBefore(t.start)) return _ClassStatus.running;
    return _ClassStatus.upcoming;
  }

  Future<void> _refreshData() async {
    await Future.wait([
      _fetchTodayRoutine(),
      _fetchBusRoutines(),
      _fetchLatestEvents(),
      _checkForUpdate(),
    ]);
  }

  String _dayFullName(String abbr) {
    const names = {
      'Sun': 'Sunday',
      'Mon': 'Monday',
      'Tue': 'Tuesday',
      'Wed': 'Wednesday',
      'Thu': 'Thursday',
      'Fri': 'Friday',
      'Sat': 'Saturday',
    };
    return names[abbr] ?? abbr;
  }

  Future<void> _logout() async {
    try {
      await _supabase.auth.signOut();
      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (context) => const SignInPage()),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Logout failed: ${e.toString()}')),
        );
      }
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final todayClasses = _todayRoutine.classes;
    final todayBusRoutine = _todayBusRoutine;
    final metadata = _supabase.auth.currentUser?.userMetadata;
    final userName =
        (metadata?['full_name'] as String?) ??
        (metadata?['name'] as String?) ??
        'User';

    final showUpdateBanner =
        _availableUpdate != null && !_updateDismissed;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      body: RefreshIndicator(
        onRefresh: _refreshData,
        child: CustomScrollView(
          slivers: [
            SliverAppBar(
              expandedHeight: 110,
              pinned: true,
              backgroundColor: colorScheme.primary,
              actions: [
                IconButton(
                  icon: const Icon(Icons.refresh),
                  onPressed: _refreshData,
                  tooltip: 'Refresh',
                ),
                IconButton(
                  icon: const Icon(Icons.logout),
                  onPressed: _logout,
                  tooltip: 'Logout',
                ),
              ],
              flexibleSpace: FlexibleSpaceBar(
                titlePadding: const EdgeInsets.only(left: 20, bottom: 14),
                title: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Hey, $userName',
                      style: TextStyle(
                        color: colorScheme.onPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      _dayFullName(_todayAbbr),
                      style: TextStyle(
                        color: colorScheme.onPrimary.withValues(alpha: 0.8),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.all(16),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  // ── Update Banner ──
                  if (showUpdateBanner) ...[
                    _UpdateBanner(
                      versionInfo: _availableUpdate!,
                      isDownloading: _updateDownloading,
                      onUpdate: () => _launchUpdate(_availableUpdate!.downloadUrl),
                      onDismiss: () => setState(() => _updateDismissed = true),
                    ),
                    const SizedBox(height: 20),
                  ],

                  // ── Bus Countdowns ──
                  _SectionHeader(
                    icon: Icons.directions_bus,
                    title: 'Bus Schedule',
                  ),
                  const SizedBox(height: 12),
                  _HomeBusTimeGroup(
                    title: 'Starting Bus',
                    buses: todayBusRoutine.startingBuses,
                    emptyText: 'No starting buses today',
                  ),
                  const SizedBox(height: 10),
                  _HomeBusTimeGroup(
                    title: 'Return Bus',
                    buses: todayBusRoutine.returningBuses,
                    emptyText: 'No return buses today',
                  ),
                  const SizedBox(height: 24),

                  // ── Today's Classes ──
                  Row(
                    children: [
                      Icon(Icons.class_, color: colorScheme.primary, size: 20),
                      const SizedBox(width: 8),
                      Text(
                        "Today's Classes",
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: colorScheme.onSurface,
                        ),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '${todayClasses.length} class${todayClasses.length != 1 ? 'es' : ''}',
                          style: TextStyle(
                            fontSize: 12,
                            color: colorScheme.onPrimaryContainer,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (todayClasses.isEmpty)
                    _EmptyState(
                      icon: Icons.weekend_outlined,
                      message: 'No classes today. Enjoy your day!',
                    )
                  else
                    ...todayClasses.map(
                      (c) => _HomeClassCard(entry: c, status: _classStatus(c)),
                    ),

                  const SizedBox(height: 24),

                  // ── Upcoming Events ──
                  _SectionHeader(icon: Icons.event, title: 'Upcoming Events'),
                  const SizedBox(height: 12),
                  if (_eventsLoading)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: 20),
                        child: CircularProgressIndicator(),
                      ),
                    )
                  else if (_latestEvents.isEmpty)
                    _EmptyState(
                      icon: Icons.event_available_outlined,
                      message: 'No upcoming events',
                    )
                  else
                    ..._latestEvents.map((e) => _HomeEventCard(event: e)),

                  const SizedBox(height: 16),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Update Banner ─────────────────────────────────────────────────────────────

class _UpdateBanner extends StatelessWidget {
  final _AppVersionInfo versionInfo;
  final bool isDownloading;
  final VoidCallback onUpdate;
  final VoidCallback onDismiss;

  const _UpdateBanner({
    required this.versionInfo,
    required this.isDownloading,
    required this.onUpdate,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    // Amber/warning palette that works with Material 3 theming
    const bannerBg = Color(0xFFFFF8E1);
    const bannerBorder = Color(0xFFFFE082);
    const bannerIconBg = Color(0xFFFFF3CD);
    const bannerAccent = Color(0xFFF57F17);
    const bannerAccentDark = Color(0xFFE65100);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: bannerBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: bannerBorder, width: 1),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: bannerIconBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.system_update_alt_rounded,
              color: bannerAccent,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Update Available',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: bannerAccentDark,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Version ${versionInfo.version} is ready to install',
                  style: const TextStyle(
                    fontSize: 12,
                    color: bannerAccent,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // Dismiss button
          IconButton(
            icon: const Icon(Icons.close, size: 18, color: bannerAccent),
            onPressed: onDismiss,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            tooltip: 'Dismiss',
          ),
          const SizedBox(width: 4),
          // Update button
          SizedBox(
            height: 34,
            child: isDownloading
                ? const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 12),
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: bannerAccent,
                      ),
                    ),
                  )
                : ElevatedButton.icon(
                    onPressed: onUpdate,
                    icon: const Icon(Icons.download_rounded, size: 16),
                    label: const Text(
                      'Update',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: bannerAccentDark,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 0,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

// ── Class Status Enum ─────────────────────────────────────────────────────────

enum _ClassStatus { upcoming, running, done }

// ── Section Header ────────────────────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  const _SectionHeader({required this.icon, required this.title});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(icon, color: colorScheme.primary, size: 20),
        const SizedBox(width: 8),
        Text(
          title,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: colorScheme.onSurface,
          ),
        ),
      ],
    );
  }
}

// ── Bus Countdown Card ────────────────────────────────────────────────────────

class _HomeBusTimeGroup extends StatelessWidget {
  final String title;
  final List<BusEntry> buses;
  final String emptyText;

  const _HomeBusTimeGroup({
    required this.title,
    required this.buses,
    required this.emptyText,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          if (buses.isEmpty)
            Text(
              emptyText,
              style: TextStyle(fontSize: 13, color: colorScheme.outline),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: buses
                  .map(
                    (bus) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        bus.time,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: colorScheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
        ],
      ),
    );
  }
}

// ── Home Class Card ───────────────────────────────────────────────────────────

class _HomeClassCard extends StatelessWidget {
  final ClassEntry entry;
  final _ClassStatus status;
  const _HomeClassCard({required this.entry, required this.status});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    final Color barColor;
    Widget? statusBadge;

    switch (status) {
      case _ClassStatus.running:
        barColor = const Color(0xFF2E7D32);
        statusBadge = Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: const Color(0xFF2E7D32),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: const [
              Icon(Icons.circle, size: 7, color: Colors.white),
              SizedBox(width: 4),
              Text(
                'Running',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        );
      case _ClassStatus.done:
        barColor = colorScheme.outline.withValues(alpha: 0.4);
        statusBadge = Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: colorScheme.outline.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            'Done',
            style: TextStyle(
              color: colorScheme.outline,
              fontSize: 10,
              fontWeight: FontWeight.w700,
            ),
          ),
        );
      case _ClassStatus.upcoming:
        barColor = colorScheme.primary;
        statusBadge = null;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: status == _ClassStatus.done
            ? colorScheme.surfaceContainerHighest.withValues(alpha: 0.5)
            : colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: status == _ClassStatus.running
              ? const Color(0xFF2E7D32).withValues(alpha: 0.4)
              : colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 4,
              height: 56,
              decoration: BoxDecoration(
                color: barColor,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Opacity(
                opacity: status == _ClassStatus.done ? 0.55 : 1.0,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: colorScheme.primaryContainer,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            entry.courseCode,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: colorScheme.onPrimaryContainer,
                            ),
                          ),
                        ),
                        const Spacer(),
                        if (statusBadge != null) ...[
                          statusBadge,
                          const SizedBox(width: 8),
                        ],
                        Icon(
                          Icons.schedule,
                          size: 13,
                          color: colorScheme.outline,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          entry.time,
                          style: TextStyle(
                            fontSize: 11,
                            color: colorScheme.outline,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      entry.courseName,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Icon(
                          Icons.person_outline,
                          size: 13,
                          color: colorScheme.outline,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          entry.teacher,
                          style: TextStyle(
                            fontSize: 12,
                            color: colorScheme.outline,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Icon(
                          Icons.room_outlined,
                          size: 13,
                          color: colorScheme.outline,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          entry.room,
                          style: TextStyle(
                            fontSize: 12,
                            color: colorScheme.outline,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Home Event Card ───────────────────────────────────────────────────────────

class _HomeEventCard extends StatelessWidget {
  final Map<String, dynamic> event;
  const _HomeEventCard({required this.event});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final eventType = event['event_type'] as String? ?? 'Others';
    final accentColor = eventTypeColors[eventType] ?? const Color(0xFF37474F);
    final icon = eventTypeIcons[eventType] ?? Icons.event_note_outlined;

    final now = DateTime.now();
    final todayDate = DateTime(now.year, now.month, now.day);
    final eventDate = DateTime.tryParse(event['event_date'] ?? '');
    final days = eventDate?.difference(todayDate).inDays;

    String daysLabel = '';
    Color daysColor = accentColor;
    if (days != null) {
      if (days == 0) {
        daysLabel = 'Today!';
        daysColor = const Color(0xFFC62828);
      } else if (days == 1) {
        daysLabel = 'Tomorrow';
        daysColor = const Color(0xFFE65100);
      } else {
        daysLabel = '$days days left';
        daysColor = days <= 3
            ? const Color(0xFFE65100)
            : days <= 7
            ? const Color(0xFF1565C0)
            : const Color(0xFF2E7D32);
      }
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: accentColor, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  event['course_name'] as String? ?? '',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: accentColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        eventType,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: accentColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _formatDate(event['event_date']),
                      style: TextStyle(
                        fontSize: 11,
                        color: colorScheme.outline,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      Icons.person_outline,
                      size: 11,
                      color: colorScheme.outline,
                    ),
                    const SizedBox(width: 3),
                    Expanded(
                      child: Text(
                        event['created_by_name'] as String? ?? '',
                        style: TextStyle(
                          fontSize: 11,
                          color: colorScheme.outline,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (daysLabel.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: daysColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                daysLabel,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: daysColor,
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _formatDate(dynamic raw) {
    if (raw == null) return '';
    final d = DateTime.tryParse(raw.toString());
    if (d == null) return raw.toString();
    return DateFormat('dd MMM').format(d);
  }
}

// ── Empty State ───────────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String message;
  const _EmptyState({required this.icon, required this.message});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 36),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Icon(icon, size: 44, color: colorScheme.outline),
          const SizedBox(height: 10),
          Text(
            message,
            style: TextStyle(color: colorScheme.outline, fontSize: 14),
          ),
        ],
      ),
    );
  }
}