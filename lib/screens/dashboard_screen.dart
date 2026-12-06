import 'package:flutter/material.dart';
import '../db.dart';
import '../logic.dart';
import '../theme.dart';
import '../validators.dart';
import '../widgets.dart';
import 'energy_screen.dart';
import 'rescue_screen.dart';
import 'task_form_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key, required this.userId});
  final int userId;
  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  String _name = '';
  List<Map<String, Object?>> _tasks = [];
  String? _energy;
  int _streak = 0;
  TodayPlanProgress _plan = const TodayPlanProgress(0, 0);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final today = dateKey(DateTime.now());
    final user = await AppDb.instance.user(widget.userId);
    final tasks = await AppDb.instance.tasks(widget.userId);
    final day = await AppDb.instance.activitiesOn(widget.userId, today);
    final checkins = await AppDb.instance.checkinsOn(widget.userId, today);
    final energy = await AppDb.instance.energy(widget.userId, today);
    final historyStart = dateKey(DateTime.now().subtract(const Duration(days: 365)));
    final completedActivities = await AppDb.instance.completedActivitiesBetween(
        widget.userId, historyStart, today);
    final taskCompletions = await AppDb.instance.taskCompletionsBetween(
        widget.userId, historyStart, today);
    final adjustedLowDays = await AppDb.instance.lowEnergyAdjustedDates(
        widget.userId, historyStart, today);
    final rescueDates = await AppDb.instance.rescueDatesBetween(
        widget.userId, historyStart, today);
    if (!mounted) return;

    final winDates = <String>{
      for (final task in taskCompletions) task['date'] as String,
      for (final activity in completedActivities) activity['date'] as String,
      ...adjustedLowDays,
      ...rescueDates,
    };
    final plan = todayPlanProgress(
        date: today,
        tasks: tasks,
        activities: day,
        checkins: checkins);

    setState(() {
      _name = user['name'] as String;
      _tasks = tasks;
      _energy = energy;
      _streak = streak(winDates, DateTime.now());
      _plan = plan;
    });
  }

  Future<void> _open([Map<String, Object?>? task]) async {
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => TaskFormScreen(userId: widget.userId, task: task)));
    _load();
  }

  Future<void> _go(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    _load();
  }

  Widget _row(IconData icon, String label, String value, Color color) => Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
                color: color.withAlpha(38), borderRadius: BorderRadius.circular(14)),
            child: Icon(icon, color: color, size: 23),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: context.cs.onSurfaceVariant)),
                Text(value,
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final today = dateKey(DateTime.now());
    final pending = _tasks.where((t) => t['done'] == 0).toList();
    final hour = DateTime.now().hour;
    final greeting = hour < 12
        ? 'Good morning'
        : hour < 18
            ? 'Good afternoon'
            : 'Good evening';

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [cs.primaryContainer, cs.secondaryContainer],
            ),
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: cs.outlineVariant.withAlpha(150)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('$greeting,',
                        style: TextStyle(color: cs.onSurfaceVariant, fontWeight: FontWeight.w700)),
                    Text(_name,
                        style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: cs.onSurface)),
                    Text(MaterialLocalizations.of(context).formatFullDate(DateTime.now()),
                        style: TextStyle(color: cs.onSurfaceVariant)),
                    const SizedBox(height: 10),
                    Tag(_streak == 1 ? '1 day streak' : '$_streak day streak',
                        icon: Icons.local_fire_department_rounded,
                        color: _streak > 0 ? cs.primary : cs.onSurfaceVariant),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 62,
                height: 62,
                decoration: BoxDecoration(
                  color: cs.surface.withAlpha(175),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.local_florist_rounded, color: cs.primary, size: 34),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        BloomCard(done: _plan.done, pending: _plan.pending),
        const SizedBox(height: 10),
        Card(
          color: cs.secondaryContainer,
          child: ListTile(
            leading: Icon(Icons.battery_charging_full_rounded, color: cs.secondary),
            title: Text(
              _energy == null ? 'How is your energy today?' : 'Today’s energy: $_energy',
              style: TextStyle(fontWeight: FontWeight.w900, color: cs.onSecondaryContainer),
            ),
            subtitle: Text(
              _energy == null ? 'A quick check-in helps shape a realistic day.' : 'Tap to update your check-in.',
              style: TextStyle(color: cs.onSecondaryContainer),
            ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => _go(EnergyScreen(userId: widget.userId)),
          ),
        ),
        Row(
          children: [
            Expanded(
                child: ActionTile(
                    icon: Icons.add_task_rounded, label: 'Add task', onTap: () => _open())),
            const SizedBox(width: 10),
            Expanded(
                child: ActionTile(
                    icon: Icons.healing_rounded,
                    label: 'Rescue day',
                    onTap: () => _go(RescueScreen(userId: widget.userId)))),
          ],
        ),
        const SizedBox(height: 8),
        const SectionTitle('Tasks to do', icon: Icons.checklist_rounded),
        if (pending.isEmpty)
          const EmptyState('Nothing pending. Enjoy your day!', icon: Icons.celebration_rounded),
        for (final t in pending.take(5))
          Card(
            clipBehavior: Clip.antiAlias,
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              leading: CategoryBadge(t['category'] as String),
              title: Text(t['title'] as String,
                  style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text(t['next_step'] != null
                  ? 'Start with: ${t['next_step']}'
                  : '${t['priority']} priority'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _open(t),
            ),
          ),
      ],
    );
  }
}
