import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'models.dart';
import 'user_profile_scope.dart';
import 'services/bus_routine_service.dart';
import 'services/routine_service.dart';

class RoutineScreen extends StatefulWidget {
  const RoutineScreen({super.key});

  @override
  State<RoutineScreen> createState() => _RoutineScreenState();
}

class _RoutineScreenState extends State<RoutineScreen> {
  late int _selectedIndex;
  late ScrollController _dayScrollController;
  List<DayRoutine> _routines = RoutineService.emptyWeek();
  List<DayBusRoutine> _busRoutines = BusRoutineService.emptyWeek();
  UserProfileScope? _userScope;

  static const _days = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

  @override
  void initState() {
    super.initState();
    _dayScrollController = ScrollController();
    // Mon=1…Sat=6, Sun=7  →  Sun→0, Mon→1…Sat→6
    final wd = DateTime.now().weekday;
    _selectedIndex = wd == 7 ? 0 : wd;
    _loadRoutines();
    _loadBusRoutines();
  }

  @override
  void dispose() {
    _dayScrollController.dispose();
    super.dispose();
  }

  DayRoutine get _selectedDayRoutine => _routines.firstWhere(
    (d) => d.day == _days[_selectedIndex],
    orElse: () => DayRoutine(day: _days[_selectedIndex], classes: []),
  );

  DayBusRoutine get _selectedDayBusRoutine => _busRoutines.firstWhere(
    (d) => d.day == _days[_selectedIndex],
    orElse: () => DayBusRoutine(
      day: _days[_selectedIndex],
      startingBuses: const [],
      returningBuses: const [],
    ),
  );

  Future<void> _loadRoutines() async {
    final supabase = Supabase.instance.client;
    final userId = supabase.auth.currentUser?.id;

    try {
      final profile = await loadCurrentUserProfileScope(supabase);
      if (!mounted) return;

      setState(() => _userScope = profile);

      if (!profile.hasClassScope || userId == null) {
        setState(() => _routines = RoutineService.emptyWeek());
        return;
      }

      final service = RoutineService(supabase);
      final cached = await service.loadCachedFor(
        userId,
        profile.batch,
        profile.section,
      );
      if (!mounted) return;
      setState(() => _routines = cached);

      final fetched = await service.fetchFor(
        userId,
        profile.batch,
        profile.section,
      );
      if (!mounted) return;
      setState(() => _routines = fetched);
    } catch (error) {
      if (mounted && _userScope?.hasClassScope != true) {
        setState(() => _routines = RoutineService.emptyWeek());
      }
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Routine fetch failed: $error')));
      }
    }
  }

  Future<void> _loadBusRoutines() async {
    final service = BusRoutineService(Supabase.instance.client);
    try {
      final cached = await service.loadCached();
      if (!mounted) return;
      setState(() => _busRoutines = cached);

      final fetched = await service.fetch();
      if (!mounted) return;
      setState(() => _busRoutines = fetched);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Bus routine fetch failed: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final classes = _selectedDayRoutine.classes;
    final busRoutine = _selectedDayBusRoutine;

    // Today's index for highlighting the day chip
    final todayWd = DateTime.now().weekday;
    final todayIndex = todayWd == 7 ? 0 : todayWd;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            backgroundColor: colorScheme.primary,
            title: Text(
              _userScope?.hasClassScope == true
                  ? 'Class Routine (Batch ${_userScope!.batch} - ${_userScope!.section})'
                  : 'Class Routine',
              style: TextStyle(
                color: colorScheme.onPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 20,
              ),
            ),
            actions: [
              IconButton(
                icon: Icon(Icons.refresh, color: colorScheme.onPrimary),
                onPressed: () {
                  _loadRoutines();
                  _loadBusRoutines();
                },
              ),
            ],
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(60),
              child: _DaySelector(
                days: _days,
                selectedIndex: _selectedIndex,
                todayIndex: todayIndex,
                scrollController: _dayScrollController,
                onDaySelected: (i) => setState(() => _selectedIndex = i),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.all(16),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                Row(
                  children: [
                    Text(
                      _fullDayName(_days[_selectedIndex]),
                      style: TextStyle(
                        fontSize: 18,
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
                        '${classes.length} class${classes.length != 1 ? 'es' : ''}',
                        style: TextStyle(
                          fontSize: 12,
                          color: colorScheme.onPrimaryContainer,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (classes.isEmpty)
                  _EmptyDayState(day: _fullDayName(_days[_selectedIndex]))
                else
                  ...classes.asMap().entries.map(
                    (e) => _ClassCard(entry: e.value, index: e.key),
                  ),
                const SizedBox(height: 18),
                _BusScheduleSection(
                  startingBuses: busRoutine.startingBuses,
                  returningBuses: busRoutine.returningBuses,
                  day: _fullDayName(_days[_selectedIndex]),
                ),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  String _fullDayName(String abbr) {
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
}

// ── Day Selector ──────────────────────────────────────────────────────────────

class _DaySelector extends StatelessWidget {
  final List<String> days;
  final int selectedIndex;
  final int todayIndex;
  final ScrollController scrollController;
  final ValueChanged<int> onDaySelected;

  const _DaySelector({
    required this.days,
    required this.selectedIndex,
    required this.todayIndex,
    required this.scrollController,
    required this.onDaySelected,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 56,
      child: ListView.builder(
        controller: scrollController,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        itemCount: days.length,
        itemBuilder: (ctx, i) {
          final isSelected = i == selectedIndex;
          final isToday = i == todayIndex;

          return GestureDetector(
            onTap: () => onDaySelected(i),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
              decoration: BoxDecoration(
                color: isSelected
                    ? colorScheme.onPrimary
                    : colorScheme.onPrimary.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(20),
                border: isToday && !isSelected
                    ? Border.all(
                        color: colorScheme.onPrimary.withValues(alpha: 0.7),
                        width: 1.5,
                      )
                    : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    days[i],
                    style: TextStyle(
                      color: isSelected
                          ? colorScheme.primary
                          : colorScheme.onPrimary.withValues(alpha: 0.85),
                      fontWeight: isSelected
                          ? FontWeight.w800
                          : FontWeight.w500,
                      fontSize: 13,
                    ),
                  ),
                  // Small dot under today's label when not selected
                  if (isToday && !isSelected) ...[
                    const SizedBox(width: 4),
                    Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        color: colorScheme.onPrimary.withValues(alpha: 0.8),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

// ── Class Card ────────────────────────────────────────────────────────────────

class _ClassCard extends StatelessWidget {
  final ClassEntry entry;
  final int index;

  const _ClassCard({required this.entry, required this.index});

  static const _cardColors = [
    Color(0xFF1565C0),
    Color(0xFF6A1B9A),
    Color(0xFF00695C),
    Color(0xFFE65100),
    Color(0xFF283593),
    Color(0xFF558B2F),
  ];

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final accentColor = _cardColors[index % _cardColors.length];

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 5,
              decoration: BoxDecoration(
                color: accentColor,
                borderRadius: const BorderRadius.horizontal(
                  left: Radius.circular(16),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.access_time, size: 14, color: accentColor),
                        const SizedBox(width: 4),
                        Text(
                          entry.time,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: accentColor,
                          ),
                        ),
                        const Spacer(),
                        Icon(
                          Icons.meeting_room_outlined,
                          size: 14,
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
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: accentColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        entry.courseCode,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: accentColor,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      entry.courseName,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(
                          Icons.person_outline,
                          size: 14,
                          color: colorScheme.outline,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          entry.teacher,
                          style: TextStyle(
                            fontSize: 13,
                            color: colorScheme.onSurfaceVariant,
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

// ── Empty Day State ───────────────────────────────────────────────────────────

class _BusScheduleSection extends StatelessWidget {
  final List<BusEntry> startingBuses;
  final List<BusEntry> returningBuses;
  final String day;

  const _BusScheduleSection({
    required this.startingBuses,
    required this.returningBuses,
    required this.day,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              Icons.directions_bus_outlined,
              size: 18,
              color: colorScheme.primary,
            ),
            const SizedBox(width: 8),
            Text(
              'Bus Schedule',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: colorScheme.onSurface,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _BusTimeGroup(
          title: 'Starting Bus',
          emptyText: 'No starting buses on $day',
          buses: startingBuses,
        ),
        const SizedBox(height: 10),
        _BusTimeGroup(
          title: 'Return Bus',
          emptyText: 'No return buses on $day',
          buses: returningBuses,
        ),
      ],
    );
  }
}

class _BusTimeGroup extends StatelessWidget {
  final String title;
  final String emptyText;
  final List<BusEntry> buses;

  const _BusTimeGroup({
    required this.title,
    required this.emptyText,
    required this.buses,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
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

class _EmptyDayState extends StatelessWidget {
  final String day;
  const _EmptyDayState({required this.day});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 48),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Icon(
            Icons.event_available_outlined,
            size: 52,
            color: colorScheme.outline,
          ),
          const SizedBox(height: 12),
          Text(
            'No classes on $day',
            style: TextStyle(
              color: colorScheme.outline,
              fontSize: 15,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Enjoy your free day!',
            style: TextStyle(
              color: colorScheme.outline.withValues(alpha: 0.7),
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}
