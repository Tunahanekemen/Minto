import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/credit.dart';
import '../core/dates.dart';
import '../data/models.dart';
import '../l10n/strings.dart';
import '../state/app_state.dart';
import 'widgets.dart';

/// Yeni görev ekleme ya da var olanı düzenleme formu (alt sayfa).
Future<void> showTaskForm(BuildContext context,
    {Task? task, String initialTitle = '', String? initialDate}) {
  FocusManager.instance.primaryFocus?.unfocus();
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => ChangeNotifierProvider.value(
      value: context.read<AppState>(),
      child: TaskForm(
          task: task, initialTitle: initialTitle, initialDate: initialDate),
    ),
  );
}

class TaskForm extends StatefulWidget {
  const TaskForm(
      {super.key, this.task, this.initialTitle = '', this.initialDate});
  final Task? task;
  final String initialTitle;

  /// Yeni görevin günü (verilmezse bugün).
  final String? initialDate;

  @override
  State<TaskForm> createState() => _TaskFormState();
}

class _TaskFormState extends State<TaskForm> {
  late final TextEditingController _title;
  late final TextEditingController _minutes;
  late Difficulty _difficulty;
  late Recurrence _recurrence;
  late Set<int> _weekdays;
  late String _date;
  String? _time;
  late Reminder _reminder;
  String? _error;

  bool get _editing => widget.task != null;

  @override
  void initState() {
    super.initState();
    final s = context.read<AppState>();
    final t = widget.task;
    _title = TextEditingController(text: t?.title ?? widget.initialTitle);
    _difficulty = t?.difficulty ?? s.defaultDifficulty;
    _minutes = TextEditingController(text: '${t?.minutes ?? s.defaultMinutes}');
    _recurrence = t?.recurrence ?? Recurrence.once;
    _weekdays = {...?t?.weekdays};
    _date = t?.date ?? widget.initialDate ?? s.today;
    _time = t?.time;
    _reminder = t?.reminder ?? Reminder.notify;
  }

  @override
  void dispose() {
    _title.dispose();
    _minutes.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final s = context.read<AppState>();
    final first = parseDay(s.today);
    final current = parseDay(_date);
    final picked = await showDatePicker(
      context: context,
      firstDate: first,
      lastDate: addDays(first, 365 * 2),
      initialDate: current.isBefore(first) ? first : current,
    );
    if (picked != null) setState(() => _date = dayKey(picked));
  }

  Future<void> _pickTime() async {
    final now = TimeOfDay.now();
    final initial = _time == null
        ? TimeOfDay(hour: (now.hour + 1) % 24, minute: 0)
        : TimeOfDay(
            hour: int.parse(_time!.substring(0, 2)),
            minute: int.parse(_time!.substring(3)));
    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
      helpText: S.taskTime,
      builder: (ctx, child) => MediaQuery(
        data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true),
        child: child!,
      ),
    );
    if (picked != null) {
      setState(() {
        _time = '${picked.hour.toString().padLeft(2, '0')}:'
            '${picked.minute.toString().padLeft(2, '0')}';
        if (_reminder == Reminder.none) _reminder = Reminder.notify;
      });
    }
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    final parsed = int.tryParse(_minutes.text.trim());
    final minutes = parsed ?? 0;
    String? err;
    if (title.isEmpty) {
      err = S.errTitleEmpty;
    } else if (parsed == null || parsed < 0 || parsed > 1440) {
      err = S.errMinutesRange;
    } else if (_recurrence == Recurrence.weekly && _weekdays.isEmpty) {
      err = S.errPickDay;
    }
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    final s = context.read<AppState>();
    final nav = Navigator.of(context);
    // Tek seferlik göreve geçmiş tarih verilmez (örn. tekrarlıdan dönüştürme).
    if (_recurrence == Recurrence.once && _date.compareTo(s.today) < 0) {
      _date = s.today;
    }
    final weekdays = _recurrence == Recurrence.weekly ? _weekdays : <int>{};
    final reminder = _time == null ? Reminder.none : _reminder;
    nav.pop();
    if (_editing) {
      await s.updateTask(widget.task!.copyWith(
        title: title,
        difficulty: _difficulty,
        minutes: minutes,
        recurrence: _recurrence,
        weekdays: weekdays,
        date: _date,
        time: _time,
        reminder: reminder,
      ));
    } else {
      await s.addTask(Task(
        title: title,
        difficulty: _difficulty,
        minutes: minutes,
        recurrence: _recurrence,
        weekdays: weekdays,
        date: _date,
        time: _time,
        reminder: reminder,
      ));
    }
  }

  Future<void> _delete() async {
    final s = context.read<AppState>();
    final nav = Navigator.of(context);
    if (await confirmDeleteTask(context, widget.task!)) {
      nav.pop();
      await s.deleteTask(widget.task!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final theme = Theme.of(context);
    final credit = calcCredit(_difficulty, int.tryParse(_minutes.text) ?? 0);
    final tomorrow = addDaysKey(s.today, 1);

    return Padding(
      padding: sheetPadding(context),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_editing ? S.editTask : S.newTask,
                style: theme.textTheme.titleLarge),
            const SizedBox(height: 16),
            TextField(
              controller: _title,
              autofocus: !_editing && widget.initialTitle.isEmpty,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: S.taskLabel,
                hintText: S.taskHint,
                border: const OutlineInputBorder(),
              ),
            ),
            SectionLabel(S.difficulty),
            DifficultyPicker(
                value: _difficulty,
                onChanged: (d) => setState(() => _difficulty = d)),
            SectionLabel(S.estimatedTime),
            MinutesPicker(controller: _minutes, onChanged: () => setState(() {})),
            SectionLabel(S.repeat),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<Recurrence>(
                showSelectedIcon: false,
                segments: [
                  for (final r in Recurrence.values)
                    ButtonSegment(value: r, label: Text(r.label)),
                ],
                selected: {_recurrence},
                onSelectionChanged: (v) => setState(() => _recurrence = v.first),
              ),
            ),
            const SizedBox(height: 10),
            if (_recurrence == Recurrence.weekly)
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (var d = 1; d <= 7; d++)
                    FilterChip(
                      label: Text(S.weekdayShort[d - 1]),
                      selected: _weekdays.contains(d),
                      showCheckmark: false,
                      onSelected: (on) => setState(
                          () => on ? _weekdays.add(d) : _weekdays.remove(d)),
                    ),
                ],
              ),
            if (_recurrence == Recurrence.once)
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  ChoiceChip(
                    label: Text(S.today),
                    selected: _date == s.today,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _date = s.today),
                  ),
                  ChoiceChip(
                    label: Text(S.tomorrow),
                    selected: _date == tomorrow,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _date = tomorrow),
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.calendar_today, size: 18),
                    label: Text(_date != s.today && _date != tomorrow
                        ? formatDayShort(_date)
                        : S.pickDate),
                    onPressed: _pickDate,
                  ),
                ],
              ),
            SectionLabel(S.timeAndReminder),
            Row(
              children: [
                ActionChip(
                  avatar: const Icon(Icons.schedule, size: 18),
                  label: Text(_time ?? S.addTime),
                  onPressed: _pickTime,
                ),
                if (_time != null)
                  IconButton(
                    tooltip: S.removeTime,
                    onPressed: () => setState(() => _time = null),
                    icon: const Icon(Icons.close),
                  ),
              ],
            ),
            if (_time != null) ...[
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<Reminder>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(
                        value: Reminder.none,
                        icon: const Icon(Icons.notifications_off_outlined),
                        label: Text(S.reminderNone)),
                    ButtonSegment(
                        value: Reminder.notify,
                        icon: const Icon(Icons.notifications_outlined),
                        label: Text(S.reminderNotify)),
                    ButtonSegment(
                        value: Reminder.alarm,
                        icon: const Icon(Icons.alarm),
                        label: Text(S.reminderAlarm)),
                  ],
                  selected: {_reminder},
                  onSelectionChanged: (v) => setState(() => _reminder = v.first),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                switch (_reminder) {
                  Reminder.none => S.reminderNoneHint,
                  Reminder.notify => S.reminderNotifyHint,
                  Reminder.alarm => S.reminderAlarmHint,
                },
                style: theme.textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 20),
            CreditBanner(S.creditBanner(credit, missPenalty(credit))),
            if (credit == 0)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(S.zeroCreditHint, style: theme.textTheme.bodySmall),
              ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                if (_editing)
                  TextButton.icon(
                    onPressed: _delete,
                    icon: const Icon(Icons.delete_outline),
                    label: Text(S.delete),
                    style: TextButton.styleFrom(
                        foregroundColor: theme.colorScheme.error),
                  ),
                const Spacer(),
                FilledButton(
                  onPressed: _save,
                  child: Text(_editing ? S.save : S.add),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

Future<bool> confirmDeleteTask(BuildContext context, Task task) =>
    confirmDialog(
      context,
      title: S.deleteTaskTitle,
      message: task.recurrence != Recurrence.once
          ? S.deleteRecurringMsg(task.title)
          : S.deleteTaskMsg(task.title),
    );
