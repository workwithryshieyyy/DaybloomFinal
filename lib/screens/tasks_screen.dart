import 'package:flutter/material.dart';
import '../db.dart';
import '../logic.dart';
import '../theme.dart';
import '../validators.dart';
import '../widgets.dart';
import 'task_form_screen.dart';

class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key, required this.userId});
  final int userId;
  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  List<Map<String, Object?>> _tasks = [];
  String _view = 'Priority';
  String _status = 'Pending';
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final tasks = await AppDb.instance.tasks(widget.userId, includeAll: true);
    if (mounted) setState(() => _tasks = tasks);
  }

  Future<void> _open([Map<String, Object?>? task]) async {
    await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => TaskFormScreen(userId: widget.userId, task: task)));
    _load();
  }

  bool _isOverdue(Map<String, Object?> t) {
    final deadline = t['deadline'] as String?;
    return t['done'] == 0 &&
        deadline != null &&
        deadline.compareTo(dateKey(DateTime.now())) < 0;
  }

  bool _matches(Map<String, Object?> t) {
    final q = _query.trim().toLowerCase();
    if (q.isNotEmpty && !(t['title'] as String).toLowerCase().contains(q)) return false;
    if (_status == 'Pending') {
      final recurring = (t['repeat'] as String? ?? 'none') != 'none';
      return t['done'] == 0 &&
          (!recurring || taskOccursOn(t, dateKey(DateTime.now())));
    }
    if (_status == 'Overdue') return _isOverdue(t);
    if (_status == 'Done') return t['done'] == 1;
    return true;
  }

  String _durationLabel(int minutes) {
    final hours = minutes ~/ 60;
    final remainder = minutes % 60;
    if (hours == 0) return '$remainder min';
    if (remainder == 0) return '${hours}h';
    return '${hours}h ${remainder}m';
  }

  Widget _card(Map<String, Object?> t) {
    final cs = context.cs;
    final overdue = _isOverdue(t);
    final done = t['done'] == 1;
    final recurring = (t['repeat'] as String? ?? 'none') != 'none';
    final dueToday = !recurring || taskOccursOn(t, dateKey(DateTime.now()));
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _open(t),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
          child: Row(
            children: [
              CategoryBadge(t['category'] as String),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t['title'] as String,
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: done ? cs.onSurfaceVariant : cs.onSurface,
                            decoration: done ? TextDecoration.lineThrough : null)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        Tag(t['priority'] as String,
                            icon: priorityIcon(t['priority'] as String),
                            color: priorityColor(t['priority'] as String)),
                        Tag(_durationLabel(t['duration'] as int),
                            icon: Icons.timer_outlined, color: cs.onSurfaceVariant),
                        if (recurring)
                          Tag((t['repeat'] == 'daily') ? 'Daily' : 'Weekly', icon: Icons.repeat_rounded, color: cs.secondary),
                        if (recurring && !dueToday)
                          const Tag('Not today', icon: Icons.event_busy_rounded),
                        if (t['deadline'] != null)
                          Tag(overdue ? 'Overdue ${t['deadline']}' : 'Due ${t['deadline']}',
                              icon: overdue
                                  ? Icons.error_outline_rounded
                                  : Icons.event_rounded,
                              color: overdue ? cs.error : cs.secondary),
                        if ((t['scheduled_count'] as int? ?? 0) > 0)
                          const Tag('Time blocked', icon: Icons.link_rounded),
                      ],
                    ),
                  ],
                ),
              ),
              Checkbox(
                shape: const CircleBorder(),
                value: done,
                onChanged: dueToday ? (v) async {
                  await AppDb.instance.setTaskDone(t['id'] as int, v ?? false);
                  _load();
                } : null,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chips(List<String> options, String selected, void Function(String) pick) =>
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: [
            for (final o in options)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(o),
                  selected: selected == o,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => pick(o)),
                ),
              ),
          ],
        ),
      );

  Widget _groupHeader(String g, bool byPriority) {
    final cs = context.cs;
    if (byPriority) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(4, 14, 4, 2),
        child: Row(
          children: [
            Icon(priorityIcon(g), size: 20, color: priorityColor(g)),
            const SizedBox(width: 8),
            Text('$g priority',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          ],
        ),
      );
    }
    final style = categoryStyle[g]!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 14, 4, 2),
      child: Row(
        children: [
          Icon(style.icon, size: 20, color: context.isDark ? cs.primary : style.fg),
          const SizedBox(width: 8),
          Text(g, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final shown = _tasks.where(_matches).toList();
    final byPriority = _view == 'Priority';
    final groups = byPriority ? priorities : categories;
    final key = byPriority ? 'priority' : 'category';
    final overdueCount = _tasks.where(_isOverdue).length;
    return Scaffold(
      appBar: AppBar(title: const Text('Tasks')),
      floatingActionButton:
          FloatingActionButton(onPressed: () => _open(), child: const Icon(Icons.add_rounded)),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: const InputDecoration(
                hintText: 'Search tasks',
                prefixIcon: Icon(Icons.search_rounded),
                contentPadding: EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                      value: 'Priority',
                      icon: Icon(Icons.flag_rounded),
                      label: Text('By priority')),
                  ButtonSegment(
                      value: 'Category',
                      icon: Icon(Icons.category_rounded),
                      label: Text('By category')),
                ],
                selected: {_view},
                onSelectionChanged: (v) => setState(() => _view = v.first),
              ),
            ),
          ),
          const SizedBox(height: 10),
          _chips(['Pending', 'Overdue', 'Done', 'All'], _status, (v) => _status = v),
          if (overdueCount > 0)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: ActionChip(
                avatar: Icon(Icons.error_outline_rounded, color: cs.error),
                label: Text('$overdueCount overdue · View tasks'),
                onPressed: () => setState(() => _status = 'Overdue'),
              ),
            ),
          Expanded(
            child: shown.isEmpty
                ? const Center(child: EmptyState('No tasks here.', icon: Icons.inbox_rounded))
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
                    children: [
                      for (final g in groups)
                        if (shown.any((t) => t[key] == g)) ...[
                          _groupHeader(g, byPriority),
                          for (final t in shown.where((t) => t[key] == g)) _card(t),
                        ],
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
