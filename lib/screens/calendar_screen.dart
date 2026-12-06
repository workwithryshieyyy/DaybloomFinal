import 'package:flutter/material.dart';
import '../db.dart';
import '../logic.dart';
import '../theme.dart';
import '../validators.dart';
import '../widgets.dart';
import 'activity_form_screen.dart';
import 'rescue_screen.dart';

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key, required this.userId});
  final int userId;
  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  DateTime _day = DateTime.now();
  List<Activity> _items = [];
  bool _monthView = false;
  Set<int> _busyDays = {};
  Map<int, Map<String, Object?>> _checkins = {};
  bool _wakeupAdjusted = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final day = _day;
    final date = dateKey(day);
    final items = await AppDb.instance.activitiesOn(widget.userId, date);
    final checkins = await AppDb.instance.checkinsOn(widget.userId, date);
    final wakeupAdjusted = await AppDb.instance.dailyAdjustmentExists(widget.userId, date, 'wake_up_adjustment');
    final busy = <int>{};
    if (_monthView) {
      final count = DateTime(day.year, day.month + 1, 0).day;
      for (var n = 1; n <= count; n++) {
        final list = await AppDb.instance.activitiesOn(
            widget.userId, dateKey(DateTime(day.year, day.month, n)));
        if (list.isNotEmpty) busy.add(n);
      }
    }
    if (!mounted || dateKey(day) != dateKey(_day)) return;
    setState(() {
      _items = items;
      _checkins = checkins;
      _busyDays = busy;
      _wakeupAdjusted = wakeupAdjusted;
    });
  }

  bool get _isToday => dateKey(_day) == dateKey(DateTime.now());

  Future<void> _toggleLinkedTask(Activity activity, bool currentlyDone) async {
    final taskId = activity.taskId;
    if (taskId == null) return;
    if (currentlyDone) {
      await AppDb.instance.setTaskDone(taskId, false);
    } else {
      await AppDb.instance.setTaskDone(taskId, true);
    }
    await _load();
  }

  Future<void> _markDone(Activity activity) async {
    var markTaskToo = false;
    final taskId = activity.taskId;
    if (taskId != null) {
      final tasks = await AppDb.instance.tasks(widget.userId, includeAll: true);
      final linked = tasks.where((task) => task['id'] == taskId).toList();
      if (linked.isNotEmpty && linked.first['done'] != 1 && mounted) {
        markTaskToo = await showDialog<bool>(
              context: context,
              builder: (c) => AlertDialog(
                title: const Text('Finish this time block?'),
                content: Text('Also mark “${linked.first['title']}” as done?'),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Block only')),
                  FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Mark both done')),
                ],
              ),
            ) ??
            false;
      }
    }
    await AppDb.instance.markActivityDone(activity.id, dateKey(_day));
    if (markTaskToo && taskId != null) await AppDb.instance.setTaskDone(taskId, true);
    _load();
  }

  Future<void> _wakeUpAndAdjust() async {
    final now = DateTime.now();
    final today = dateKey(now);
    if (today != dateKey(_day)) return;
    final user = await AppDb.instance.user(widget.userId);
    final wakeParts = (user['wake_time'] as String).split(':');
    final planned = int.parse(wakeParts[0]) * 60 + int.parse(wakeParts[1]);
    final actual = now.hour * 60 + now.minute;
    final delay = actual - planned;
    if (delay <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('You are up on time. Your schedule can stay as planned!')),
      );
      return;
    }
    if (_wakeupAdjusted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('You have already adjusted today’s schedule.')));
      return;
    }
    final confirm = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Good morning!'),
        content: Text('You planned to wake at ${clock(planned)} and checked in at ${clock(actual)}. Shift today’s flexible time blocks by ${delay ~/ 60 > 0 ? '${delay ~/ 60}h ' : ''}${delay % 60}m? Fixed commitments and completed blocks will stay where they are.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep schedule')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Adjust my day')),
        ],
      ),
    );
    if (confirm != true) return;
    final checkins = await AppDb.instance.checkinsOn(widget.userId, today);
    final items = await AppDb.instance.activitiesOn(widget.userId, today);
    for (final a in items) {
      if (a.fixed || checkins[a.id]?['status'] == 'done' || a.start < planned) continue;
      final shiftedStart = a.start + delay;
      final shiftedEnd = a.end + delay;
      if (shiftedStart >= 1439 || shiftedEnd > 1439) continue;
      final newStart = shiftedStart;
      final newEnd = shiftedEnd;
      await AppDb.instance.changeForDay(a.id, today,
        title: a.title, category: a.category, start: newStart, end: newEnd,
        fixed: a.fixed, essential: a.essential, alternative: a.alternative);
    }
    await AppDb.instance.recordDailyAdjustment(widget.userId, today, null, 'wake_up_adjustment');
    await _load();
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Your flexible blocks have been shifted for today.')),
    );
  }

  void _select(DateTime day) {
    setState(() => _day = DateTime(day.year, day.month, day.day));
    _load();
  }

  DateTime _shift(DateTime d, int days) => DateTime(d.year, d.month, d.day + days);

  Future<void> _open([Activity? activity, int? start, int? length]) async {
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ActivityFormScreen(
            userId: widget.userId,
            date: dateKey(_day),
            activity: activity,
            initialStart: start,
            initialLength: length)));
    _load();
  }

  List<Widget> _timeline() {
    final widgets = <Widget>[];
    int? busyUntil;
    for (final activity in _items) {
      final from = busyUntil;
      if (from != null && activity.start - from >= 30) {
        final length = activity.start - from > 60 ? 60 : activity.start - from;
        widgets.add(Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: OutlinedButton.icon(
            onPressed: () => _open(null, from, length),
            icon: const Icon(Icons.add_rounded),
            label: Text('Free ${clock(from)} - ${clock(activity.start)}'),
          ),
        ));
      }
      final date = dateKey(_day);
      final checkin = _checkins[activity.id];
      final status = blockStatus(activity, date, DateTime.now(), checkin);
      final minute = DateTime.now().hour * 60 + DateTime.now().minute;
      final active = status == 'Happening now';
      widgets.add(ActivityCard(
        activity,
        onTap: () => _open(activity),
        status: status,
        onDone: activity.taskId != null
            ? (_isToday ? () => _toggleLinkedTask(activity, checkin?['status'] == 'done') : null)
            : (active ? () => _markDone(activity) : null),
        isDone: checkin?['status'] == 'done',
        onReschedule: status == 'Missed'
            ? () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => ActivityFormScreen(
                    userId: widget.userId,
                    date: nextDay(dateKey(_day)),
                    copyFrom: activity))).then((_) => _load())
            : null,
      ));
      if (from == null || activity.end > from) busyUntil = activity.end;
    }
    return widgets;
  }

  void _move(int direction) {
    _select(_monthView
        ? DateTime(_day.year, _day.month + direction, 1)
        : _shift(_day, 7 * direction));
  }

  Widget _dayCell(DateTime date, String label) {
    final cs = context.cs;
    final selected = dateKey(date) == dateKey(_day);
    final isToday = dateKey(date) == dateKey(DateTime.now());
    final busy = _monthView && _busyDays.contains(date.day);
    return Semantics(
      button: true,
      label: '${MaterialLocalizations.of(context).formatFullDate(date)}${busy ? ', has activities' : ''}',
      selected: selected,
      child: GestureDetector(
        onTap: () => _select(date),
        child: Container(
          margin: const EdgeInsets.all(2),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected
                ? cs.primary
                : (busy ? cs.primaryContainer : cs.surfaceContainerLowest),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
                color: isToday && !selected ? cs.secondary : Colors.transparent, width: 2),
          ),
          child: Text(busy ? '$label\n•' : label,
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: selected ? cs.onPrimary : cs.onSurface,
                  fontWeight: isToday ? FontWeight.w900 : FontWeight.w600,
                  height: 1.1)),
        ),
      ),
    );
  }

  Widget _grid() {
    const names = ['Su', 'Mo', 'Tu', 'We', 'Th', 'Fr', 'Sa'];
    final cells = <Widget>[];
    if (_monthView) {
      final blanks = DateTime(_day.year, _day.month, 1).weekday % 7;
      final count = DateTime(_day.year, _day.month + 1, 0).day;
      for (final name in names) {
        cells.add(Center(child: Text(name)));
      }
      for (var i = 0; i < blanks; i++) {
        cells.add(const SizedBox());
      }
      for (var n = 1; n <= count; n++) {
        cells.add(_dayCell(DateTime(_day.year, _day.month, n), '$n'));
      }
    } else {
      final sunday = _shift(_day, -(_day.weekday % 7));
      for (var i = 0; i < 7; i++) {
        final date = _shift(sunday, i);
        cells.add(_dayCell(date, '${names[i]}\n${date.day}'));
      }
    }
    return GridView.count(
      crossAxisCount: 7,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      childAspectRatio: _monthView ? 1 : 0.8,
      children: cells,
    );
  }

  @override
  Widget build(BuildContext context) {
    final texts = MaterialLocalizations.of(context);
    final isToday = _isToday;
    return Scaffold(
      appBar: AppBar(title: const Text('Calendar')),
      floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _open(),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Add time block')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 90),
        children: [
          Center(
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(
                    value: false, icon: Icon(Icons.view_week_rounded), label: Text('Week')),
                ButtonSegment(
                    value: true, icon: Icon(Icons.calendar_view_month_rounded), label: Text('Month')),
              ],
              selected: {_monthView},
              onSelectionChanged: (v) {
                setState(() => _monthView = v.first);
                _load();
              },
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(onPressed: () => _move(-1), icon: const Icon(Icons.chevron_left_rounded)),
              Text(_monthView ? texts.formatMonthYear(_day) : texts.formatMediumDate(_day),
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              IconButton(onPressed: () => _move(1), icon: const Icon(Icons.chevron_right_rounded)),
            ],
          ),
          GestureDetector(
            onHorizontalDragEnd: (details) {
              final velocity = details.primaryVelocity ?? 0;
              if (velocity.abs() > 150 && !_monthView) {
                _select(_shift(_day, velocity < 0 ? 1 : -1));
              }
            },
            child: Column(children: [
              _grid(),
              Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: Text(
              'Swipe left or right to move between days. Tap a block to view or change it.',
              style: TextStyle(color: context.cs.onSurfaceVariant, fontSize: 14),
            ),
          ),
            ]),
          ),
          if (isToday)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: OutlinedButton.icon(
                onPressed: _wakeupAdjusted ? null : _wakeUpAndAdjust,
                icon: const Icon(Icons.wb_sunny_rounded),
                label: Text(_wakeupAdjusted ? 'Today’s schedule adjusted' : 'I’m awake — adjust my day'),
              ),
            ),
          const SizedBox(height: 8),
          SectionTitle(texts.formatFullDate(_day), icon: Icons.event_note_rounded),
          if (_items.isEmpty)
            const EmptyState('A free day. Tap Time block to add an activity.', icon: Icons.wb_sunny_rounded)
          else
            ..._timeline(),
          if (!isToday)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: OutlinedButton.icon(
                onPressed: () => _select(DateTime.now()),
                icon: const Icon(Icons.today_rounded),
                label: const Text('Back to today'),
              ),
            ),
        ],
      ),
    );
  }
}
