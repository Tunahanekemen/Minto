import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/dates.dart';
import '../data/models.dart';
import '../l10n/strings.dart';
import '../state/app_state.dart';
import 'theme.dart';

Future<void> openHabitCalendar(BuildContext context, {int? taskId}) =>
    Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => HabitCalendarPage(taskId: taskId)));

/// Takvimde bir günün görünümü.
enum HabitDay {
  /// Görev o güne ait değil (başlamadan önce ya da haftalıkta boş gün).
  off,
  done,
  missed,

  /// Bugün, henüz işaretlenmedi.
  open,
  future,
}

HabitDay habitDay(Task task, Map<String, CompletionStatus> history, String day,
    String today) {
  // Kayıt her zaman önce gelir: görevin günleri sonradan değişmiş olabilir.
  switch (history[day]) {
    case CompletionStatus.done:
      return HabitDay.done;
    case CompletionStatus.missed:
      return HabitDay.missed;
    case null:
      break;
  }
  if (!task.occursOn(day) || day.compareTo(today) < 0) return HabitDay.off;
  return day == today ? HabitDay.open : HabitDay.future;
}

/// Tekrarlayan bir görevin ayın hangi günlerinde yapıldığını gösterir.
class HabitCalendarPage extends StatefulWidget {
  const HabitCalendarPage({super.key, this.taskId});
  final int? taskId;

  @override
  State<HabitCalendarPage> createState() => _HabitCalendarPageState();
}

class _HabitCalendarPageState extends State<HabitCalendarPage> {
  List<Task>? _tasks;
  Map<String, CompletionStatus> _history = {};
  int? _taskId;
  DateTime? _month;
  int _revision = -1;

  Future<void> _load() async {
    final repo = context.read<AppState>().repo;
    final tasks = await repo.recurringTasks();
    var id = _taskId ?? widget.taskId;
    if (!tasks.any((t) => t.id == id)) {
      id = tasks.isEmpty ? null : tasks.first.id;
    }
    final history =
        id == null ? <String, CompletionStatus>{} : await repo.history(id);
    if (!mounted) return;
    setState(() {
      _tasks = tasks;
      _taskId = id;
      _history = history;
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    if (_revision != s.revision) {
      _revision = s.revision;
      _load();
    }
    final theme = Theme.of(context);
    final tasks = _tasks;
    final today = parseDay(s.today);
    final month = _month ??= DateTime(today.year, today.month);

    Widget body;
    if (tasks == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (tasks.isEmpty) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(S.noRecurringTasks, textAlign: TextAlign.center),
        ),
      );
    } else {
      final task = tasks.firstWhere((t) => t.id == _taskId);
      final count = DateUtils.getDaysInMonth(month.year, month.month);
      final days = [
        for (var d = 1; d <= count; d++)
          dayKey(DateTime(month.year, month.month, d))
      ];
      final states = [
        for (final d in days) habitDay(task, _history, d, s.today)
      ];
      final done = states.where((x) => x == HabitDay.done).length;
      final missed = states.where((x) => x == HabitDay.missed).length;
      // Sonu gelmiş günler: yapılan + kaçırılan.
      final total = done + missed;
      final lead = month.weekday - 1;

      body = ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          DropdownButtonFormField<int>(
            key: ValueKey(_taskId),
            initialValue: _taskId,
            isExpanded: true,
            decoration: const InputDecoration(border: OutlineInputBorder()),
            items: [
              for (final t in tasks)
                DropdownMenuItem(
                    value: t.id,
                    child: Text(t.title, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (id) {
              _taskId = id;
              _load();
            },
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              IconButton(
                onPressed: () => setState(
                    () => _month = DateTime(month.year, month.month - 1)),
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Text(
                  DateFormat('MMMM y', S.dateLocale).format(month),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium,
                ),
              ),
              IconButton(
                onPressed: () => setState(
                    () => _month = DateTime(month.year, month.month + 1)),
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          Row(
            children: [
              for (final w in S.weekdayShort)
                Expanded(
                    child: Text(w,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall)),
            ],
          ),
          const SizedBox(height: 4),
          GridView.count(
            crossAxisCount: 7,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              for (var i = 0; i < lead; i++) const SizedBox.shrink(),
              for (var i = 0; i < count; i++)
                _DayCell(
                    day: i + 1,
                    state: states[i],
                    isToday: days[i] == s.today),
            ],
          ),
          const SizedBox(height: 16),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(S.habitSummary(done, total),
                      style: theme.textTheme.titleMedium),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: total == 0 ? 0 : done / total,
                      minHeight: 8,
                      backgroundColor:
                          theme.colorScheme.surfaceContainerHighest,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(S.habitStreak(_streak(task, s.today)),
                      style: theme.textTheme.bodySmall),
                ],
              ),
            ),
          ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(S.habitCalendar)),
      body: SafeArea(top: false, child: body),
    );
  }

  /// Bu görevde üst üste yapılan gün sayısı (görevsiz günler seriyi bozmaz).
  int _streak(Task task, String today) {
    final recorded = _history.keys.toList()..sort((a, b) => b.compareTo(a));
    var n = 0;
    for (final d in recorded) {
      if (_history[d] != CompletionStatus.done) break;
      n++;
    }
    return n;
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell(
      {required this.day, required this.state, required this.isToday});
  final int day;
  final HabitDay state;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (Color? fill, Color text) = switch (state) {
      HabitDay.done => (scheme.primary, scheme.onPrimary),
      HabitDay.missed => (scheme.errorContainer, scheme.onErrorContainer),
      HabitDay.open => (null, scheme.onSurface),
      HabitDay.future => (null, scheme.onSurfaceVariant),
      HabitDay.off => (null, scheme.outlineVariant),
    };
    return Container(
      margin: const EdgeInsets.all(3),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: fill,
        border: isToday
            ? Border.all(color: MintoColors.warning, width: 2)
            : state == HabitDay.open || state == HabitDay.future
                ? Border.all(color: scheme.outlineVariant)
                : null,
      ),
      child: Text('$day',
          style: TextStyle(
              color: text,
              fontWeight:
                  state == HabitDay.done ? FontWeight.w700 : FontWeight.w500)),
    );
  }
}
