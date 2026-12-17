import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/credit.dart';
import '../core/dates.dart';
import '../data/models.dart';
import '../l10n/strings.dart';
import '../state/app_state.dart';
import 'habit_calendar_page.dart';
import 'pomodoro_page.dart';
import 'shop_page.dart';
import 'task_form.dart';
import 'theme.dart';
import 'widgets.dart';

/// Gün sayfası: varsayılan olarak bugün; oklarla ya da tarihe dokunarak
/// yarını, dünü ya da herhangi bir günü gösterir.
class TodayPage extends StatefulWidget {
  const TodayPage({super.key});

  @override
  State<TodayPage> createState() => _TodayPageState();
}

enum _Mode { today, past, future }

class _TodayPageState extends State<TodayPage> {
  final _quick = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _quick.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _submitQuick() async {
    final text = _quick.text.trim();
    if (text.isEmpty) return;
    _quick.clear();
    _focus.requestFocus();
    await context.read<AppState>().quickAdd(text);
  }

  void _openDetailed() {
    final s = context.read<AppState>();
    final text = _quick.text.trim();
    _quick.clear();
    _focus.unfocus();
    showTaskForm(context,
        initialTitle: text, initialDate: s.viewingFuture ? s.viewDay : null);
  }

  void _move(int days) {
    final s = context.read<AppState>();
    _focus.unfocus();
    s.showDay(addDaysKey(s.shownDay, days));
  }

  Future<void> _pickDay() async {
    final s = context.read<AppState>();
    _focus.unfocus();
    final today = parseDay(s.today);
    final picked = await showDatePicker(
      context: context,
      firstDate: addDays(today, -365 * 3),
      lastDate: addDays(today, 365 * 2),
      initialDate: parseDay(s.shownDay),
      helpText: S.pickDay,
    );
    if (picked != null) await s.showDay(dayKey(picked));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final theme = Theme.of(context);
    final day = s.shownDay;
    final mode = s.viewingPast
        ? _Mode.past
        : s.viewingFuture
            ? _Mode.future
            : _Mode.today;
    final dateText =
        day.isEmpty ? '' : DateFormat('d MMMM EEEE', S.dateLocale).format(parseDay(day));

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            IconButton(
              tooltip: S.previousDay,
              onPressed: () => _move(-1),
              icon: const Icon(Icons.chevron_left),
            ),
            Flexible(
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: _pickDay,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(dayTitle(day, s.today), overflow: TextOverflow.ellipsis),
                      Text(dateText,
                          style: theme.textTheme.bodySmall,
                          overflow: TextOverflow.ellipsis),
                    ],
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: S.nextDay,
              onPressed: () => _move(1),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        actions: [
          if (mode == _Mode.today)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: ActionChip(
                tooltip: S.shopTitle,
                onPressed: () => openShop(context),
                avatar: Icon(Icons.eco,
                    size: 18, color: theme.colorScheme.primary),
                label: Text(S.creditsChip(s.balance)),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: TextButton.icon(
                onPressed: () => s.showDay(null),
                icon: const Icon(Icons.today, size: 18),
                label: Text(S.today),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: switch (mode) {
              _Mode.today => _TodayList(state: s),
              _Mode.past => _PastList(state: s),
              _Mode.future => _FutureList(state: s),
            },
          ),
          if (mode != _Mode.past)
            _QuickAddBar(
              controller: _quick,
              focusNode: _focus,
              onSubmit: _submitQuick,
              onDetailed: _openDetailed,
              hint: mode == _Mode.future
                  ? S.addFor(daysBetween(s.today, day) == 1
                      ? S.tomorrow
                      : formatDayShort(day))
                  : S.quickAddHint(s.defaultDifficulty.label,
                      formatMinutes(s.defaultMinutes)),
            ),
        ],
      ),
    );
  }
}

/// "Bugün", "Yarın", "Dün" ya da gün adı.
String dayTitle(String day, String today) {
  final diff = daysBetween(today, day);
  if (diff == 0) return S.today;
  if (diff == 1) return S.tomorrow;
  if (diff == -1) return S.yesterday;
  return DateFormat('EEEE', S.dateLocale).format(parseDay(day));
}

Widget _header(BuildContext context, String text, [int? count]) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
      child: Text(count == null ? text : '$text ($count)',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: Theme.of(context).colorScheme.primary)),
    );

List<DayItem> _byTime(Iterable<DayItem> items) => items.toList()
  ..sort((a, b) {
    final ta = a.task.time, tb = b.task.time;
    if (ta != null && tb != null) return ta.compareTo(tb);
    if (ta != null) return -1;
    if (tb != null) return 1;
    return a.task.id!.compareTo(b.task.id!);
  });

class _TodayList extends StatelessWidget {
  const _TodayList({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final s = state;
    final total = s.items.length;
    return ListView(
      padding: const EdgeInsets.only(bottom: 16),
      children: [
        const PomodoroCard(),
        _SummaryCard(
          rows: [
            [
              (S.completed, '${s.done.length} / $total'),
              (S.duration,
                  '${formatMinutes(s.doneMinutes)} / ${formatMinutes(s.plannedMinutes)}'),
            ],
            [
              (S.earnedToday, fmtSigned(s.earnedToday)),
              (S.streak, S.daysCount(s.streak)),
            ],
          ],
          progress: total == 0 ? 0 : s.done.length / total,
        ),
        if (s.items.isEmpty)
          _EmptyState(
            title: S.noTasksToday,
            text: S.noTasksTodayHint,
          )
        else ...[
          if (s.pending.isNotEmpty)
            _header(context, S.toDo, s.pending.length),
          for (final i in s.pending) _TaskTile(item: i, mode: _Mode.today),
          if (s.done.isNotEmpty)
            _header(context, S.completedHeader, s.done.length),
          for (final i in s.done) _TaskTile(item: i, mode: _Mode.today),
          if (s.failed.isNotEmpty)
            _header(context, S.failedHeader, s.failed.length),
          for (final i in s.failed) _TaskTile(item: i, mode: _Mode.today),
        ],
      ],
    );
  }
}

class _FutureList extends StatelessWidget {
  const _FutureList({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final items = _byTime(state.viewItems);
    final minutes = items.fold<int>(0, (s, i) => s + i.task.minutes);
    final credit = items.fold<double>(0, (s, i) => s + i.task.credit);
    return ListView(
      padding: const EdgeInsets.only(bottom: 16),
      children: [
        _SummaryCard(rows: [
          [
            (S.planned, S.tasksCount(items.length)),
            (S.duration, formatMinutes(minutes)),
          ],
          [
            (S.earnable, fmtSigned(credit)),
            (S.ifNotDone,
                fmtSigned(-items.fold<double>(0, (s, i) => s + missPenalty(i.task.credit)))),
          ],
        ]),
        if (items.isEmpty)
          _EmptyState(
            title: S.noTasksThatDay,
            text: S.noTasksThatDayHint,
          )
        else ...[
          _header(context, S.plannedHeader, items.length),
          for (final i in items) _TaskTile(item: i, mode: _Mode.future),
        ],
      ],
    );
  }
}

class _PastList extends StatelessWidget {
  const _PastList({required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final s = state;
    final theme = Theme.of(context);
    final items = _byTime(s.viewItems);
    final done = items.where((i) => i.isDone).toList();
    final missed = items
        .where((i) => i.completion?.status == CompletionStatus.missed)
        .toList();
    final open = items.where((i) => i.completion == null).toList();
    final doneMin = done.fold<int>(0, (a, i) => a + i.completion!.minutes) +
        s.viewSteps.fold<int>(0, (a, st) => a + st.minutes);
    final net = s.viewNet;
    final nothing = items.isEmpty && s.viewSteps.isEmpty && s.viewJournal.isEmpty;

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        _SummaryCard(
          rows: [
            [
              (S.doneLabel, '${done.length} / ${items.length}'),
              (S.timeWorked, formatMinutes(doneMin)),
            ],
            [
              (S.netThatDay, fmtSigned(net)),
              (S.missedLabel, S.tasksCount(missed.length)),
            ],
          ],
          progress: items.isEmpty ? null : done.length / items.length,
        ),
        if (nothing)
          _EmptyState(
            title: S.noRecordsThatDay,
            text: S.noRecordsThatDayHint,
          ),
        if (done.isNotEmpty) _header(context, S.doneHeader, done.length),
        for (final i in done) _TaskTile(item: i, mode: _Mode.past),
        if (missed.isNotEmpty) _header(context, S.notDoneHeader, missed.length),
        for (final i in missed) _TaskTile(item: i, mode: _Mode.past),
        if (open.isNotEmpty) _header(context, S.unmarkedHeader, open.length),
        for (final i in open) _TaskTile(item: i, mode: _Mode.past),
        if (s.viewSteps.isNotEmpty)
          _header(context, S.longTaskSteps, s.viewSteps.length),
        for (final st in s.viewSteps)
          ListTile(
            leading: Icon(Icons.flag, color: theme.colorScheme.primary),
            title: Text(st.title),
            subtitle: Text('${st.longTaskTitle} · ${formatMinutes(st.minutes)}'),
            trailing: Text(fmtSigned(st.credit),
                style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w600)),
          ),
        if (s.viewJournal.isNotEmpty)
          _header(context, S.journalNotes, s.viewJournal.length),
        for (final e in s.viewJournal)
          Card(
            margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(e.text),
            ),
          ),
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.rows, this.progress});

  /// Her satırda iki (etiket, değer).
  final List<List<(String, String)>> rows;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var r = 0; r < rows.length; r++) ...[
              if (r > 0) const SizedBox(height: 12),
              Row(children: [
                for (final (label, value) in rows[r])
                  _Stat(label: label, value: value),
              ]),
            ],
            if (progress != null) ...[
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 8,
                  backgroundColor: theme.colorScheme.surfaceContainerHighest,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: theme.textTheme.bodySmall),
          const SizedBox(height: 2),
          Text(value,
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _TaskTile extends StatelessWidget {
  const _TaskTile({required this.item, required this.mode});
  final DayItem item;
  final _Mode mode;

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    final theme = Theme.of(context);
    final t = item.task;
    final c = item.completion;
    final done = item.isDone;
    final missed = c?.status == CompletionStatus.missed;
    final minutes = done ? c!.minutes : t.minutes;
    final now = TimeOfDay.now();
    final nowStr =
        '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final late = mode == _Mode.today &&
        !done &&
        t.time != null &&
        t.time!.compareTo(nowStr) < 0;
    final muted = theme.colorScheme.onSurfaceVariant;
    final info = [
      t.difficulty.label,
      formatMinutes(minutes),
      t.scheduleLabel,
      if (mode == _Mode.today && t.isCarriedOver) S.postponed,
    ].join(' · ');
    final strike = done && mode == _Mode.today;

    final Widget leading = switch (mode) {
      _Mode.today => missed
          ? IconButton(
              tooltip: S.undo,
              onPressed: () => s.toggle(item),
              icon: const Icon(Icons.cancel, color: MintoColors.danger),
            )
          : Checkbox(value: done, onChanged: (_) => s.toggle(item)),
      _Mode.future => Padding(
          padding: const EdgeInsets.all(12),
          child: Icon(Icons.radio_button_unchecked, color: muted),
        ),
      _Mode.past => Padding(
          padding: const EdgeInsets.all(12),
          child: Icon(
            done
                ? Icons.check_circle
                : missed
                    ? Icons.cancel
                    : Icons.radio_button_unchecked,
            color: done
                ? theme.colorScheme.primary
                : missed
                    ? MintoColors.danger
                    : muted,
          ),
        ),
    };

    final String trailing;
    final Color trailingColor;
    if (c != null) {
      final d = c.creditDelta;
      trailing = fmtSigned(d);
      trailingColor = d >= 0 ? theme.colorScheme.primary : MintoColors.danger;
    } else {
      trailing = fmtCredit(t.credit);
      trailingColor = muted;
    }

    final tile = ListTile(
      leading: leading,
      title: Text(
        t.title,
        style: strike
            ? TextStyle(decoration: TextDecoration.lineThrough, color: muted)
            : null,
      ),
      subtitle: Text.rich(
        TextSpan(children: [
          if (t.time != null) ...[
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Icon(
                switch (t.reminder) {
                  Reminder.alarm => Icons.alarm,
                  Reminder.notify => Icons.notifications_outlined,
                  Reminder.none => Icons.schedule,
                },
                size: 15,
                color: late ? MintoColors.warning : theme.colorScheme.primary,
              ),
            ),
            TextSpan(
              text: ' ${t.time}  ',
              style: TextStyle(
                  color: late ? MintoColors.warning : theme.colorScheme.primary,
                  fontWeight: FontWeight.w600),
            ),
          ],
          TextSpan(
            text: info,
            style: TextStyle(
                color: mode == _Mode.today && t.isCarriedOver && !done
                    ? theme.colorScheme.error
                    : muted),
          ),
        ]),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (t.recurrence != Recurrence.once)
            IconButton(
              tooltip: S.habitCalendar,
              visualDensity: VisualDensity.compact,
              onPressed: () => openHabitCalendar(context, taskId: t.id),
              icon: Icon(Icons.calendar_month_outlined, size: 20, color: muted),
            ),
          Text(
            trailing,
            style: theme.textTheme.titleMedium?.copyWith(
              color: trailingColor,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (mode == _Mode.today && item.isOpen)
            IconButton(
              tooltip: S.markFailed,
              visualDensity: VisualDensity.compact,
              onPressed: () => s.failTask(item),
              icon: Icon(Icons.close, size: 20, color: muted),
            ),
        ],
      ),
      onTap: mode == _Mode.past ? null : () => showTaskForm(context, task: t),
      onLongPress: mode != _Mode.today
          ? null
          : () async {
              final m = await askActualMinutes(context, t.title, t.minutes);
              if (m != null) await s.completeWithMinutes(item, m);
            },
    );

    if (mode == _Mode.past) return tile;
    return Dismissible(
      key: ValueKey('task-${t.id}-${mode.name}'),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        color: theme.colorScheme.errorContainer,
        child: Icon(Icons.delete_outline,
            color: theme.colorScheme.onErrorContainer),
      ),
      confirmDismiss: (_) => confirmDeleteTask(context, t),
      onDismissed: (_) => s.deleteTask(t),
      child: tile,
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.title, required this.text});
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 48, 32, 0),
      child: Column(
        children: [
          const MintoLogo(size: 72),
          const SizedBox(height: 16),
          Text(title, style: theme.textTheme.titleMedium),
          const SizedBox(height: 6),
          Text(text, textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _QuickAddBar extends StatelessWidget {
  const _QuickAddBar({
    required this.controller,
    required this.focusNode,
    required this.onSubmit,
    required this.onDetailed,
    required this.hint,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final VoidCallback onSubmit;
  final VoidCallback onDetailed;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Row(
          children: [
            IconButton(
              tooltip: S.detailedAdd,
              onPressed: onDetailed,
              icon: const Icon(Icons.tune),
            ),
            Expanded(
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => onSubmit(),
                decoration: InputDecoration(
                  hintText: hint,
                  isDense: true,
                  filled: true,
                  fillColor: theme.colorScheme.surfaceContainerHigh,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            IconButton.filled(
              tooltip: S.add,
              onPressed: onSubmit,
              icon: const Icon(Icons.add),
            ),
          ],
        ),
      ),
    );
  }
}
