import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import 'event_constants.dart';
import 'user_profile_scope.dart';

final _supabase = Supabase.instance.client;

class EventScreen extends StatefulWidget {
  const EventScreen({super.key});

  @override
  State<EventScreen> createState() => _EventScreenState();
}

class _EventScreenState extends State<EventScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<Map<String, dynamic>> _events = [];
  bool _loading = true;
  UserProfileScope? _userScope;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _fetchEvents();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _fetchEvents() async {
    setState(() => _loading = true);
    try {
      final scope = await loadCurrentUserProfileScope(_supabase);
      if (!scope.hasClassScope) {
        setState(() {
          _userScope = scope;
          _events = [];
          _loading = false;
        });
        return;
      }

      final data = await _supabase
          .from('events')
          .select('*')
          .eq('batch', scope.batch)
          .eq('section', scope.section)
          .order('event_date', ascending: true);
      setState(() {
        _userScope = scope;
        _events = List<Map<String, dynamic>>.from(data);
        _loading = false;
      });
    } catch (e) {
      setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> get _upcomingEvents {
    final todayDate = _todayDate();
    return _events.where((e) {
      final d = DateTime.tryParse(e['event_date'] ?? '');
      return d != null && !d.isBefore(todayDate);
    }).toList();
  }

  List<Map<String, dynamic>> get _completedEvents {
    final todayDate = _todayDate();
    return _events.where((e) {
      final d = DateTime.tryParse(e['event_date'] ?? '');
      return d != null && d.isBefore(todayDate);
    }).toList()..sort(
      (a, b) =>
          (b['event_date'] as String).compareTo(a['event_date'] as String),
    );
  }

  DateTime _todayDate() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final currentUserId = _supabase.auth.currentUser?.id;
    final scopeLabel = _userScope?.hasClassScope == true
        ? 'Batch ${_userScope!.batch} - Section ${_userScope!.section}'
        : null;

    return Scaffold(
      backgroundColor: colorScheme.surface,
      body: NestedScrollView(
        headerSliverBuilder: (ctx, _) => [
          SliverAppBar(
            pinned: true,
            backgroundColor: colorScheme.primary,
            title: Text(
              scopeLabel == null ? 'Events' : 'Events ($scopeLabel)',
              style: TextStyle(
                color: colorScheme.onPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 20,
              ),
            ),
            actions: [
              IconButton(
                icon: Icon(Icons.refresh, color: colorScheme.onPrimary),
                onPressed: _fetchEvents,
              ),
            ],
            bottom: TabBar(
              controller: _tabController,
              labelColor: colorScheme.onPrimary,
              unselectedLabelColor: colorScheme.onPrimary.withOpacity(0.6),
              indicatorColor: colorScheme.onPrimary,
              indicatorWeight: 3,
              tabs: const [
                Tab(text: 'Upcoming'),
                Tab(text: 'Completed'),
              ],
            ),
          ),
        ],
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                controller: _tabController,
                children: [
                  _EventList(
                    events: _upcomingEvents,
                    isCompleted: false,
                    currentUserId: currentUserId,
                    hasClassScope: _userScope?.hasClassScope ?? true,
                    onRefresh: _fetchEvents,
                  ),
                  _EventList(
                    events: _completedEvents,
                    isCompleted: true,
                    currentUserId: currentUserId,
                    hasClassScope: _userScope?.hasClassScope ?? true,
                    onRefresh: _fetchEvents,
                  ),
                ],
              ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final created = await Navigator.push<bool>(
            context,
            MaterialPageRoute(builder: (_) => const AddEditEventScreen()),
          );
          if (created == true) _fetchEvents();
        },
        backgroundColor: colorScheme.primary,
        foregroundColor: colorScheme.onPrimary,
        icon: const Icon(Icons.add),
        label: const Text('Add Event'),
      ),
    );
  }
}

class _EventList extends StatelessWidget {
  final List<Map<String, dynamic>> events;
  final bool isCompleted;
  final String? currentUserId;
  final bool hasClassScope;
  final VoidCallback onRefresh;

  const _EventList({
    required this.events,
    required this.isCompleted,
    required this.currentUserId,
    required this.hasClassScope,
    required this.onRefresh,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    if (events.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isCompleted
                  ? Icons.check_circle_outline
                  : Icons.event_available_outlined,
              size: 56,
              color: colorScheme.outline,
            ),
            const SizedBox(height: 12),
            Text(
              !hasClassScope
                  ? 'Add your batch and section in profile first'
                  : isCompleted
                  ? 'No completed events'
                  : 'No upcoming events',
              style: TextStyle(
                color: colorScheme.outline,
                fontSize: 15,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () async => onRefresh(),
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: events.length,
        itemBuilder: (ctx, i) => _EventCard(
          event: events[i],
          isCompleted: isCompleted,
          currentUserId: currentUserId,
          onRefresh: onRefresh,
        ),
      ),
    );
  }
}

class _EventCard extends StatelessWidget {
  final Map<String, dynamic> event;
  final bool isCompleted;
  final String? currentUserId;
  final VoidCallback onRefresh;

  const _EventCard({
    required this.event,
    required this.isCompleted,
    required this.currentUserId,
    required this.onRefresh,
  });

  int _daysRemaining() {
    final d = DateTime.tryParse(event['event_date'] ?? '');
    if (d == null) return 0;
    final now = DateTime.now();
    final todayDate = DateTime(now.year, now.month, now.day);
    return d.difference(todayDate).inDays;
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final eventType = event['event_type'] as String? ?? 'Others';
    final accentColor = eventTypeColors[eventType] ?? const Color(0xFF37474F);
    final icon = eventTypeIcons[eventType] ?? Icons.event_note_outlined;
    final days = _daysRemaining();
    final isOwner =
        currentUserId != null && currentUserId == event['created_by'];

    String daysLabel;
    Color daysColor;
    if (isCompleted) {
      daysLabel = 'Completed';
      daysColor = Colors.grey;
    } else if (days == 0) {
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

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colorScheme.outlineVariant.withOpacity(0.5)),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 5,
              decoration: BoxDecoration(
                color: isCompleted ? Colors.grey : accentColor,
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
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: (isCompleted ? Colors.grey : accentColor)
                                .withOpacity(0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                icon,
                                size: 12,
                                color: isCompleted ? Colors.grey : accentColor,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                eventType,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: isCompleted
                                      ? Colors.grey
                                      : accentColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: (isCompleted ? Colors.grey : daysColor)
                                .withOpacity(0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            daysLabel,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: isCompleted ? Colors.grey : daysColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      event['course_name'] as String? ?? '',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(
                          Icons.calendar_today_outlined,
                          size: 13,
                          color: colorScheme.outline,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _formatDate(event['event_date']),
                          style: TextStyle(
                            fontSize: 12,
                            color: colorScheme.outline,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Icon(
                          Icons.person_outline,
                          size: 13,
                          color: colorScheme.outline,
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            event['created_by_name'] as String? ?? 'Unknown',
                            style: TextStyle(
                              fontSize: 12,
                              color: colorScheme.outline,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    if ((event['additional_info'] as String?)?.isNotEmpty ==
                        true) ...[
                      const SizedBox(height: 6),
                      Text(
                        event['additional_info'] as String,
                        style: TextStyle(
                          fontSize: 12,
                          color: colorScheme.onSurfaceVariant,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Spacer(),
                        if (isOwner) ...[
                          InkWell(
                            onTap: () async {
                              final updated = await Navigator.push<bool>(
                                context,
                                MaterialPageRoute(
                                  builder: (_) =>
                                      AddEditEventScreen(existingEvent: event),
                                ),
                              );
                              if (updated == true) onRefresh();
                            },
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Icon(
                                Icons.edit_outlined,
                                size: 16,
                                color: colorScheme.primary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          InkWell(
                            onTap: () => _confirmDelete(context, event['id']),
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Icon(
                                Icons.delete_outline,
                                size: 16,
                                color: colorScheme.error,
                              ),
                            ),
                          ),
                        ],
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

  String _formatDate(dynamic raw) {
    if (raw == null) return '';
    final d = DateTime.tryParse(raw.toString());
    if (d == null) return raw.toString();
    return DateFormat('dd MMM yyyy').format(d);
  }

  void _confirmDelete(BuildContext context, dynamic id) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete Event'),
        content: const Text('Are you sure you want to delete this event?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(context);
              await _supabase.from('events').delete().eq('id', id);
              onRefresh();
            },
            child: const Text('Delete', style: TextStyle(color: Colors.red)),
          ),
        ],
      ),
    );
  }
}

class AddEditEventScreen extends StatefulWidget {
  final Map<String, dynamic>? existingEvent;
  const AddEditEventScreen({super.key, this.existingEvent});

  @override
  State<AddEditEventScreen> createState() => _AddEditEventScreenState();
}

class _AddEditEventScreenState extends State<AddEditEventScreen> {
  final _courseController = TextEditingController();
  String? _selectedType;
  DateTime? _selectedDate;
  final _infoController = TextEditingController();
  bool _saving = false;

  bool get _isEdit => widget.existingEvent != null;

  @override
  void initState() {
    super.initState();
    if (_isEdit) {
      _courseController.text = widget.existingEvent!['course_name'] ?? '';
      _selectedType = widget.existingEvent!['event_type'];
      _selectedDate = DateTime.tryParse(
        widget.existingEvent!['event_date'] ?? '',
      );
      _infoController.text = widget.existingEvent!['additional_info'] ?? '';
    }
  }

  @override
  void dispose() {
    _courseController.dispose();
    _infoController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 2),
    );
    if (picked != null) setState(() => _selectedDate = picked);
  }

  Future<void> _save() async {
    if (_courseController.text.trim().isEmpty ||
        _selectedType == null ||
        _selectedDate == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please fill course, type, and date')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final user = _supabase.auth.currentUser!;
      final scope = await loadCurrentUserProfileScope(_supabase);
      if (!scope.hasClassScope) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Please add batch and section to your profile'),
            ),
          );
        }
        setState(() => _saving = false);
        return;
      }

      final payload = {
        'course_name': _courseController.text.trim(),
        'event_type': _selectedType,
        'event_date': DateFormat('yyyy-MM-dd').format(_selectedDate!),
        'additional_info': _infoController.text.trim(),
        'created_by': user.id,
        'created_by_name': scope.fullName,
        'batch': scope.batch,
        'section': scope.section,
      };
      if (_isEdit) {
        await _supabase
            .from('events')
            .update(payload)
            .eq('id', widget.existingEvent!['id']);
      } else {
        await _supabase.from('events').insert(payload);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
    setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'Edit Event' : 'Add Event'),
        backgroundColor: colorScheme.primary,
        foregroundColor: colorScheme.onPrimary,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _label('Course Name'),
            const SizedBox(height: 8),
            TextField(
              controller: _courseController,
              decoration: _inputDecoration('Enter course name'),
            ),
            const SizedBox(height: 20),
            _label('Event Type'),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              value: _selectedType,
              decoration: _inputDecoration('Select type'),
              items: eventTypes
                  .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                  .toList(),
              onChanged: (v) => setState(() => _selectedType = v),
            ),
            const SizedBox(height: 20),
            _label('Date'),
            const SizedBox(height: 8),
            InkWell(
              onTap: _pickDate,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 16,
                ),
                decoration: BoxDecoration(
                  border: Border.all(color: colorScheme.outline),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.calendar_today_outlined,
                      size: 18,
                      color: colorScheme.primary,
                    ),
                    const SizedBox(width: 10),
                    Text(
                      _selectedDate == null
                          ? 'Pick a date'
                          : DateFormat('dd MMM yyyy').format(_selectedDate!),
                      style: TextStyle(
                        color: _selectedDate == null
                            ? colorScheme.outline
                            : colorScheme.onSurface,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            _label('Additional Information'),
            const SizedBox(height: 8),
            TextField(
              controller: _infoController,
              maxLines: 4,
              decoration: _inputDecoration(
                'Add details, syllabus, instructions....',
              ),
            ),
            const SizedBox(height: 32),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: _saving ? null : _save,
                style: ElevatedButton.styleFrom(
                  backgroundColor: colorScheme.primary,
                  foregroundColor: colorScheme.onPrimary,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: _saving
                    ? const CircularProgressIndicator(color: Colors.white)
                    : Text(
                        _isEdit ? 'Update Event' : 'Add Event',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _label(String text) => Text(
    text,
    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
  );

  InputDecoration _inputDecoration(String hint) => InputDecoration(
    hintText: hint,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
  );
}
