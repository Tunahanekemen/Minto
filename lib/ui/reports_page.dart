import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/credit.dart';
import '../core/dates.dart';
import '../data/models.dart';
import '../l10n/strings.dart';
import '../state/app_state.dart';
import 'habit_calendar_page.dart';
import 'theme.dart';
import 'today_page.dart' show dayTitle;
import 'widgets.dart';

/// Bar color in the chart (a mint tone validated on the dark surface).
const _barColor = Color(0xFF3FB57E);

enum _Mode { day, week, month }

/// Everything a day report shows.
class _DayData {
  _DayData(this.stat, this.items, this.steps, this.notes);
  final DayStat stat;
  final List<DayItem> items;
  final List<DoneStep> steps;
  final List<JournalEntry> notes;
}

/// A week or a month, with the period before it for comparison.
class _PeriodData {
  _PeriodData(this.days, this.previous);
  final List<DayStat> days;
  final List<DayStat> previous;
}

/// Reports: one day in detail, a week, or a month — hours worked, tasks and
/// credits. Tapping a day in the lists opens its detailed report.
class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key});

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  _Mode _mode = _Mode.week;

  /// Any day inside the period being shown (null = today).
  String? _anchor;
  String? _selected;

  String _loadedKey = '';
  Future<Object>? _future;

  String _anchorOf(AppState s) => _anchor ?? s.today;

  // ---- period boundaries ----

  (String, String) _range(AppState s) {
    final a = _anchorOf(s);
    switch (_mode) {
      case _Mode.day:
        return (a, a);
      case _Mode.week:
        final d = parseDay(a);
        final start = addDays(d, -(d.weekday - 1));
        return (dayKey(start), dayKey(addDays(start, 6)));
      case _Mode.month:
        final d = parseDay(a);
        return (dayKey(DateTime(d.year, d.month, 1)),
            dayKey(DateTime(d.year, d.month + 1, 0)));
    }
  }

  (String, String) _previousRange(String start) {
    switch (_mode) {
      case _Mode.day:
        final p = addDaysKey(start, -1);
        return (p, p);
      case _Mode.week:
        final p = addDaysKey(start, -7);
        return (p, addDaysKey(p, 6));
      case _Mode.month:
        final d = parseDay(start);
        return (dayKey(DateTime(d.year, d.month - 1, 1)),
            dayKey(DateTime(d.year, d.month, 0)));
    }
  }

  /// Moves to the previous (-1) or next (+1) period.
  void _step(AppState s, int dir) {
    final a = parseDay(_anchorOf(s));
    final DateTime next = switch (_mode) {
      _Mode.day => addDays(a, dir),
      _Mode.week => addDays(a, 7 * dir),
      _Mode.month => DateTime(a.year, a.month + dir, 1),
    };
    setState(() {
      _anchor = dayKey(next);
      _selected = null;
    });
  }

  bool _isLatest(AppState s) {
    final (_, end) = _range(s);
    return end.compareTo(s.today) >= 0;
  }

  void _openDayReport(String day) => setState(() {
        _mode = _Mode.day;
        _anchor = day;
        _selected = null;
      });

  Future<Object> _load(AppState s) async {
    final (start, end) = _range(s);
    if (_mode == _Mode.day) {
      final stat = (await s.repo.stats(start, end)).first;
      return _DayData(stat, await s.repo.dayItems(start),
          await s.repo.stepsDoneOn(start), await s.repo.journalOn(start));
    }
    final (ps, pe) = _previousRange(start);
    return _PeriodData(await s.repo.stats(start, end), await s.repo.stats(ps, pe));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final req = s.requestedReportDay;
    if (req != null) {
      s.requestedReportDay = null;
      _mode = _Mode.day;
      _anchor = req;
      _selected = null;
    }
    if (s.today.isNotEmpty) {
      final key = '${s.revision}|${_mode.name}|${_anchor ?? s.today}';
      if (key != _loadedKey) {
        _loadedKey = key;
        _future = _load(s);
      }
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(S.reportsTitle),
        actions: [
          IconButton(
            tooltip: S.habitCalendar,
            onPressed: () => openHabitCalendar(context),
            icon: const Icon(Icons.calendar_month_outlined),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<_Mode>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(value: _Mode.day, label: Text(S.modeDay)),
                  ButtonSegment(value: _Mode.week, label: Text(S.modeWeek)),
                  ButtonSegment(value: _Mode.month, label: Text(S.modeMonth)),
                ],
                selected: {_mode},
                onSelectionChanged: (v) => setState(() {
                  _mode = v.first;
                  _selected = null;
                }),
              ),
            ),
          ),
          _periodHeader(context, s),
          Expanded(
            child: FutureBuilder<Object>(
              future: _future,
              builder: (context, snap) {
                final data = snap.data;
                if (data is _DayData) return _dayBody(context, s, data);
                if (data is _PeriodData) return _periodBody(context, s, data);
                return const Center(child: CircularProgressIndicator());
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _periodHeader(BuildContext context, AppState s) {
    final theme = Theme.of(context);
    final (start, end) = _range(s);
    final String title;
    final String sub;
    switch (_mode) {
      case _Mode.day:
        title = dayTitle(start, s.today);
        sub = formatDayLong(start);
      case _Mode.week:
        final now = parseDay(s.today);
        final thisStart = dayKey(addDays(now, -(now.weekday - 1)));
        final weeksAgo = daysBetween(start, thisStart) ~/ 7;
        title = switch (weeksAgo) {
          0 => S.thisWeek,
          1 => S.lastWeek,
          _ => '${formatDayShort(start)} – ${formatDayShort(end)}',
        };
        sub = '${formatDayShort(start)} – ${formatDayShort(end)}';
      case _Mode.month:
        final isThis = start.substring(0, 7) == s.today.substring(0, 7);
        title = DateFormat('LLLL y', S.dateLocale).format(parseDay(start));
        sub = isThis ? S.thisMonth : '';
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
      child: Row(
        children: [
          IconButton(
            tooltip: S.previousPeriod,
            onPressed: () => _step(s, -1),
            icon: const Icon(Icons.chevron_left),
          ),
          Expanded(
            child: Column(
              children: [
                Text(title, style: theme.textTheme.titleMedium),
                if (sub.isNotEmpty) Text(sub, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
          IconButton(
            tooltip: S.nextPeriod,
            onPressed: _isLatest(s) ? null : () => _step(s, 1),
            icon: const Icon(Icons.chevron_right),
          ),
        ],
      ),
    );
  }

  // ---------- day report ----------

  Widget _dayBody(BuildContext context, AppState s, _DayData d) {
    final theme = Theme.of(context);
    final st = d.stat;
    final muted = theme.colorScheme.onSurfaceVariant;
    final isToday = st.day == s.today;
    final isFuture = st.day.compareTo(s.today) > 0;
    final items = [...d.items]..sort((a, b) {
        final ta = a.task.time, tb = b.task.time;
        if (ta != null && tb != null) return ta.compareTo(tb);
        if (ta != null) return -1;
        if (tb != null) return 1;
        return a.task.id!.compareTo(b.task.id!);
      });
    final done = items.where((i) => i.isDone).toList();
    final missed = items
        .where((i) => i.completion?.status == CompletionStatus.missed)
        .toList();
    final open = items.where((i) => i.completion == null).toList();
    final total = items.length;
    final rate = total == 0 || isFuture ? null : (100 * done.length / total).round();

    // Time and count per difficulty, for the tasks that were done.
    final perDifficulty = <Difficulty, (int, int)>{};
    for (final i in done) {
      final cur = perDifficulty[i.task.difficulty] ?? (0, 0);
      perDifficulty[i.task.difficulty] = (cur.$1 + 1, cur.$2 + i.completion!.minutes);
    }
    final plannedMin = items.fold<int>(
        0, (a, i) => a + (i.isDone ? i.completion!.minutes : i.task.minutes));
    final nothing = items.isEmpty && d.steps.isEmpty && d.notes.isEmpty;

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        Card(
          margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(S.workedTime, style: theme.textTheme.bodySmall),
                const SizedBox(height: 2),
                Text(formatMinutes(st.workedMinutes),
                    style: theme.textTheme.headlineMedium
                        ?.copyWith(fontWeight: FontWeight.w600)),
                if (plannedMin > st.workedMinutes && !isFuture)
                  Text(S.ofPlanned(formatMinutes(plannedMin)),
                      style: theme.textTheme.bodySmall?.copyWith(color: muted)),
                const SizedBox(height: 16),
                Row(children: [
                  _Stat(S.doneTasks, '${done.length} / $total'),
                  _Stat(
                      S.missedStat,
                      missed.isEmpty
                          ? '0'
                          : '${missed.length} · ${formatMinutes(st.missedMinutes)}'),
                ]),
                const SizedBox(height: 12),
                Row(children: [
                  _Stat(S.completionRate, rate == null ? '—' : S.percent(rate)),
                  _Stat(
                      S.longTaskStepsStat,
                      st.stepCount == 0
                          ? '0'
                          : '${st.stepCount} · ${formatMinutes(st.stepMinutes)}'),
                ]),
                const SizedBox(height: 12),
                Row(children: [
                  _Stat(S.creditStat, _creditText(st.earned, st.lost)),
                  _Stat(S.netStat, fmtSigned(st.net)),
                ]),
                if (isToday && open.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(S.dayNotClosed(open.length),
                      style: theme.textTheme.bodySmall?.copyWith(color: muted)),
                ],
              ],
            ),
          ),
        ),
        if (perDifficulty.isNotEmpty) ...[
          _header(context, S.byDifficulty),
          for (final diff in Difficulty.values)
            if (perDifficulty[diff] != null)
              ListTile(
                dense: true,
                leading: Icon(Icons.bolt, color: _barColor, size: 20),
                title: Text(diff.label),
                trailing: Text(
                  '${S.tasksCount(perDifficulty[diff]!.$1)} · ${formatMinutes(perDifficulty[diff]!.$2)}',
                  style: theme.textTheme.bodyMedium?.copyWith(color: muted),
                ),
              ),
        ],
        if (nothing)
          Padding(
            padding: const EdgeInsets.fromLTRB(32, 32, 32, 0),
            child: Text(S.noRecordsThatDayHint,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(color: muted)),
          ),
        if (done.isNotEmpty) _header(context, S.doneHeader, done.length),
        for (final i in done) _taskRow(context, i, _RowKind.done),
        if (missed.isNotEmpty) _header(context, S.notDoneHeader, missed.length),
        for (final i in missed) _taskRow(context, i, _RowKind.missed),
        if (open.isNotEmpty)
          _header(context, isToday || isFuture ? S.toDo : S.unmarkedHeader,
              open.length),
        for (final i in open) _taskRow(context, i, _RowKind.open),
        if (d.steps.isNotEmpty) _header(context, S.longTaskSteps, d.steps.length),
        for (final step in d.steps)
          ListTile(
            leading: Icon(Icons.flag, color: theme.colorScheme.primary),
            title: Text(step.title),
            subtitle: Text('${step.longTaskTitle} · ${formatMinutes(step.minutes)}'),
            trailing: Text(fmtSigned(step.credit),
                style: theme.textTheme.titleMedium?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w600)),
          ),
        if (d.notes.isNotEmpty) _header(context, S.journalNotes, d.notes.length),
        for (final e in d.notes)
          Card(
            margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(e.text),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: OutlinedButton.icon(
            onPressed: () => s.openDay(st.day),
            icon: const Icon(Icons.today),
            label: Text(S.openInToday),
          ),
        ),
      ],
    );
  }

  Widget _taskRow(BuildContext context, DayItem i, _RowKind kind) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final t = i.task;
    final c = i.completion;
    final minutes = kind == _RowKind.done ? c!.minutes : t.minutes;
    final IconData icon = switch (kind) {
      _RowKind.done => Icons.check_circle,
      _RowKind.missed => Icons.cancel,
      _RowKind.open => Icons.radio_button_unchecked,
    };
    final Color color = switch (kind) {
      _RowKind.done => theme.colorScheme.primary,
      _RowKind.missed => MintoColors.danger,
      _RowKind.open => muted,
    };
    final trailing = c != null
        ? fmtSigned(c.creditDelta)
        : fmtCredit(t.credit);
    return ListTile(
      dense: true,
      leading: Icon(icon, color: color),
      title: Text(t.title),
      subtitle: Text(
        [
          if (t.time != null) t.time!,
          t.difficulty.label,
          formatMinutes(minutes),
        ].join(' · '),
        style: TextStyle(color: muted),
      ),
      trailing: Text(trailing,
          style: theme.textTheme.titleMedium
              ?.copyWith(color: color, fontWeight: FontWeight.w600)),
    );
  }

  // ---------- week / month report ----------

  Widget _periodBody(BuildContext context, AppState s, _PeriodData w) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final start = w.days.first.day;
    final end = w.days.last.day;
    final worked = w.days.fold<int>(0, (a, d) => a + d.workedMinutes);
    final prevWorked = w.previous.fold<int>(0, (a, d) => a + d.workedMinutes);
    final done = w.days.fold<int>(0, (a, d) => a + d.doneCount);
    final missed = w.days.fold<int>(0, (a, d) => a + d.missedCount);
    final missedMin = w.days.fold<int>(0, (a, d) => a + d.missedMinutes);
    final steps = w.days.fold<int>(0, (a, d) => a + d.stepCount);
    final earned = w.days.fold<double>(0, (a, d) => a + d.earned);
    final lost = w.days.fold<double>(0, (a, d) => a + d.lost);
    final rate = done + missed == 0 ? null : (100 * done / (done + missed)).round();
    final diff = worked - prevWorked;
    final activeDays = w.days.where((d) => d.workedMinutes > 0).length;
    final selected = _selected != null &&
            _selected!.compareTo(start) >= 0 &&
            _selected!.compareTo(end) <= 0
        ? _selected
        : (s.today.compareTo(start) >= 0 && s.today.compareTo(end) <= 0
            ? s.today
            : null);
    final month = _mode == _Mode.month;

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        Card(
          margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(S.workedTime, style: theme.textTheme.bodySmall),
                const SizedBox(height: 2),
                Text(formatMinutes(worked),
                    style: theme.textTheme.headlineMedium
                        ?.copyWith(fontWeight: FontWeight.w600)),
                if (prevWorked > 0)
                  Text(
                    diff == 0
                        ? S.sameAsPrevious(month)
                        : S.vsPrevious(formatMinutes(diff.abs()), diff > 0, month),
                    style: theme.textTheme.bodySmall?.copyWith(color: muted),
                  ),
                if (activeDays > 0)
                  Text(
                    S.averagePerActiveDay(formatMinutes((worked / activeDays).round()),
                        activeDays),
                    style: theme.textTheme.bodySmall?.copyWith(color: muted),
                  ),
                const SizedBox(height: 16),
                Row(children: [
                  _Stat(S.doneTasks, '$done'),
                  _Stat(S.missedStat,
                      missed == 0 ? '0' : '$missed · ${formatMinutes(missedMin)}'),
                ]),
                const SizedBox(height: 12),
                Row(children: [
                  _Stat(S.completionRate, rate == null ? '—' : S.percent(rate)),
                  _Stat(S.longTaskStepsStat, '$steps'),
                ]),
                const SizedBox(height: 12),
                Row(children: [
                  _Stat(S.creditStat, _creditText(earned, lost)),
                  _Stat(S.netStat, fmtSigned(earned + lost)),
                ]),
              ],
            ),
          ),
        ),
        Card(
          margin: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(S.dailyWorkChart, style: theme.textTheme.titleSmall),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        selected == null
                            ? S.tapADay
                            : _detail(w.days.firstWhere((d) => d.day == selected)),
                        style: theme.textTheme.bodySmall?.copyWith(color: muted),
                      ),
                    ),
                    if (selected != null)
                      TextButton(
                        onPressed: () => _openDayReport(selected),
                        child: Text(S.dayReport),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                _BarChart(
                  days: w.days,
                  today: s.today,
                  selected: selected,
                  month: month,
                  onSelect: (d) => setState(() => _selected = d),
                ),
              ],
            ),
          ),
        ),
        _header(context, S.daysHeader),
        for (final d in w.days.reversed)
          if (d.day.compareTo(s.today) <= 0 && (!month || !d.isEmpty))
            ListTile(
              title: Text(DateFormat('EEEE, d MMMM', S.dateLocale)
                      .format(parseDay(d.day)) +
                  (d.day == s.today ? ' ${S.todayParen}' : '')),
              subtitle: Text(d.isEmpty ? S.noRecords : _detail(d, withDate: false)),
              trailing: Text(
                fmtSigned(d.net),
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: d.net > 0
                      ? theme.colorScheme.primary
                      : d.net < 0
                          ? MintoColors.danger
                          : muted,
                ),
              ),
              onTap: () => _openDayReport(d.day),
            ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
          child: Text(S.reportsFootnote,
              style: theme.textTheme.bodySmall?.copyWith(color: muted)),
        ),
      ],
    );
  }
}

enum _RowKind { done, missed, open }

Widget _header(BuildContext context, String text, [int? count]) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
      child: Text(count == null ? text : '$text ($count)',
          style: Theme.of(context)
              .textTheme
              .titleSmall
              ?.copyWith(color: Theme.of(context).colorScheme.primary)),
    );

/// "+24  −3" — earned and lost credit.
String _creditText(double earned, double lost) =>
    lost < 0 ? '${fmtSigned(earned)}  ${fmtSigned(lost)}' : fmtSigned(earned);

String _detail(DayStat d, {bool withDate = true}) {
  final parts = <String>[
    S.workedShort(formatMinutes(d.workedMinutes)),
    if (d.doneCount > 0) S.tasksCount(d.doneCount),
    if (d.stepCount > 0) S.stepsCount(d.stepCount),
    if (d.missedCount > 0) S.missedCount(d.missedCount),
  ];
  if (!withDate) return parts.join(' · ');
  return '${DateFormat('EEE d MMM', S.dateLocale).format(parseDay(d.day))}: ${parts.join(' · ')}';
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);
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

/// Bar per day for time worked. Single series: no legend, the title says what
/// is shown. Only the longest day is labelled; the others show on tap above
/// the chart and in the day list.
class _BarChart extends StatelessWidget {
  const _BarChart({
    required this.days,
    required this.today,
    required this.selected,
    required this.onSelect,
    this.month = false,
  });

  final List<DayStat> days;
  final String today;
  final String? selected;
  final ValueChanged<String> onSelect;

  /// A month has up to 31 narrow bars labelled by day number.
  final bool month;

  static const _height = 140.0;

  /// Room for the value label above a bar.
  static const _top = 22.0;

  /// Strip below the bars holding the day names.
  static const _labelBand = 30.0;

  /// Width reserved for the scale label on the left.
  static const _axis = 36.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxMin =
        days.fold<int>(0, (a, d) => d.workedMinutes > a ? d.workedMinutes : a);
    // The top line is rounded up to a whole hour (at least 1 h).
    final topHours = maxMin == 0 ? 1 : (maxMin / 60).ceil();
    final top = topHours * 60;
    final maxDay =
        maxMin == 0 ? null : days.firstWhere((d) => d.workedMinutes == maxMin).day;
    final grid = theme.colorScheme.outlineVariant.withValues(alpha: 0.5);
    final labelStyle = theme.textTheme.labelSmall
        ?.copyWith(color: theme.colorScheme.onSurfaceVariant);

    return SizedBox(
      height: _top + _height + _labelBand,
      child: Stack(
        children: [
          Positioned(
              left: 0,
              top: _top - 8,
              child: Text('$topHours ${S.hourUnit}', style: labelStyle)),
          Positioned(
              left: _axis,
              right: 0,
              top: _top,
              height: 1,
              child: ColoredBox(color: grid)),
          Positioned(
              left: _axis,
              right: 0,
              top: _top + _height,
              height: 1,
              child: ColoredBox(color: grid)),
          Positioned.fill(
            left: _axis,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final d in days)
                  Expanded(
                    child: _Column(
                      stat: d,
                      fraction: d.workedMinutes / top,
                      isToday: d.day == today,
                      isFuture: d.day.compareTo(today) > 0,
                      isSelected: d.day == selected,
                      showValue: d.day == maxDay,
                      month: month,
                      chartHeight: _height,
                      onTap: () => onSelect(d.day),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Column extends StatelessWidget {
  const _Column({
    required this.stat,
    required this.fraction,
    required this.isToday,
    required this.isFuture,
    required this.isSelected,
    required this.showValue,
    required this.month,
    required this.chartHeight,
    required this.onTap,
  });

  final DayStat stat;
  final double fraction;
  final bool isToday;
  final bool isFuture;
  final bool isSelected;
  final bool showValue;
  final bool month;
  final double chartHeight;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final barH = stat.workedMinutes == 0
        ? 0.0
        : (fraction * chartHeight).clamp(3.0, chartHeight);
    final date = parseDay(stat.day);
    // Weeks name every day; months label the 1st and every 5th day.
    final label = month
        ? (date.day == 1 || date.day % 5 == 0 ? '${date.day}' : '')
        : S.weekdayShort[date.weekday - 1];
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          if (showValue)
            Text(S.minutesCompact(stat.workedMinutes),
                softWrap: false,
                overflow: TextOverflow.visible,
                style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurface,
                    fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          LayoutBuilder(
            builder: (context, c) => Container(
              width: month ? (c.maxWidth * 0.62).clamp(3.0, 22.0) : 22,
              height: barH,
              decoration: BoxDecoration(
                color: isSelected || barH == 0
                    ? _barColor
                    : _barColor.withValues(alpha: 0.75),
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(4)),
              ),
            ),
          ),
          SizedBox(
            height: _BarChart._labelBand,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Container(
                padding: EdgeInsets.symmetric(
                    horizontal: month ? 0 : 6, vertical: 2),
                decoration: isSelected && !month
                    ? BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(8),
                      )
                    : null,
                child: Text(
                  label,
                  softWrap: false,
                  overflow: TextOverflow.visible,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: isToday || (isSelected && month)
                        ? FontWeight.w700
                        : FontWeight.w400,
                    color: isSelected && month
                        ? theme.colorScheme.onSurface
                        : isFuture
                            ? theme.colorScheme.outline
                            : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
