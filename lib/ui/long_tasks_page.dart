import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/credit.dart';
import '../core/dates.dart';
import '../data/models.dart';
import '../l10n/strings.dart';
import '../state/app_state.dart';
import 'theme.dart';
import 'widgets.dart';

class LongTasksPage extends StatelessWidget {
  const LongTasksPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final theme = Theme.of(context);
    final active = s.activeLongTasks;
    final finished = s.finishedLongTasks;
    final failed = s.failedLongTasks;
    return Scaffold(
      appBar: AppBar(title: Text(S.longTermTitle)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final id = await showLongTaskForm(context);
          if (id != null && context.mounted) openLongTask(context, id);
        },
        icon: const Icon(Icons.add),
        label: Text(S.newItem),
      ),
      body: s.longTasks.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.flag_outlined,
                        size: 64, color: theme.colorScheme.outline),
                    const SizedBox(height: 12),
                    Text(S.noLongTasks, style: theme.textTheme.titleMedium),
                    const SizedBox(height: 6),
                    Text(
                      S.noLongTasksHint,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
              children: [
                for (final l in active) _LongTaskCard(view: l),
                if (finished.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
                    child: Text('${S.completedHeader} (${finished.length})',
                        style: theme.textTheme.titleSmall
                            ?.copyWith(color: theme.colorScheme.primary)),
                  ),
                for (final l in finished) _LongTaskCard(view: l),
                if (failed.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
                    child: Text('${S.failedHeader} (${failed.length})',
                        style: theme.textTheme.titleSmall
                            ?.copyWith(color: theme.colorScheme.error)),
                  ),
                for (final l in failed) _LongTaskCard(view: l),
              ],
            ),
    );
  }
}

void openLongTask(BuildContext context, int id) {
  Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => ChangeNotifierProvider.value(
      value: context.read<AppState>(),
      child: LongTaskDetailPage(id: id),
    ),
  ));
}

class _LongTaskCard extends StatelessWidget {
  const _LongTaskCard({required this.view});
  final LongTaskView view;

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    final theme = Theme.of(context);
    final t = view.task;
    final overdue = !t.isClosed && t.deadline.compareTo(s.today) < 0;
    final status = t.isCompleted
        ? '${S.done} · ${formatDayShort(t.completedDate!)}'
        : t.isFailed
            ? '${S.failedHeader} · ${formatDayShort(t.failedDate!)}'
            : deadlineText(t.deadline, s.today);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => openLongTask(context, t.id!),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(t.title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          decoration:
                              t.isCompleted ? TextDecoration.lineThrough : null,
                        )),
                  ),
                  Text(status,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: overdue || t.isFailed
                            ? theme.colorScheme.error
                            : t.isCompleted
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurfaceVariant,
                        fontWeight: overdue ? FontWeight.w600 : null,
                      )),
                ],
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: view.progress,
                  minHeight: 6,
                  backgroundColor: theme.colorScheme.surfaceContainerHighest,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                S.longTaskProgress(view.doneCount, view.milestones.length, view.earned),
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------- Detay ----------

class LongTaskDetailPage extends StatefulWidget {
  const LongTaskDetailPage({super.key, required this.id});
  final int id;

  @override
  State<LongTaskDetailPage> createState() => _LongTaskDetailPageState();
}

class _LongTaskDetailPageState extends State<LongTaskDetailPage> {
  final _quick = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _quick.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _addQuick(int id) async {
    final text = _quick.text.trim();
    if (text.isEmpty) return;
    _quick.clear();
    // Art arda adım yazılabilsin diye klavye açık kalır.
    _focus.requestFocus();
    await context.read<AppState>().addMilestone(id, text);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final view = s.longTask(widget.id);
    final theme = Theme.of(context);
    if (view == null) {
      // Silindi.
      return const Scaffold(body: SizedBox.shrink());
    }
    final t = view.task;
    final overdue = !t.isClosed && t.deadline.compareTo(s.today) < 0;

    return Scaffold(
      appBar: AppBar(
        title: Text(t.title, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: S.edit,
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => showLongTaskForm(context, task: t),
          ),
          IconButton(
            tooltip: S.delete,
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              final nav = Navigator.of(context);
              final ok = await confirmDialog(context,
                  title: S.deleteLongTaskTitle,
                  message: S.deleteLongTaskMsg(t.title));
              if (ok) {
                nav.pop();
                await s.deleteLongTask(t);
              }
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 16),
              children: [
                Card(
                  margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (t.note.isNotEmpty) ...[
                          Text(t.note, style: theme.textTheme.bodyMedium),
                          const SizedBox(height: 12),
                        ],
                        Row(
                          children: [
                            Icon(Icons.event,
                                size: 18,
                                color: overdue
                                    ? theme.colorScheme.error
                                    : theme.colorScheme.primary),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                t.isCompleted
                                    ? S.completedOn(formatDayLong(t.completedDate!))
                                    : t.isFailed
                                        ? S.failedOn(formatDayLong(t.failedDate!))
                                        : S.dueOn(formatDayShort(t.deadline),
                                        deadlineText(t.deadline, s.today)),
                                style: TextStyle(
                                    color: overdue ? theme.colorScheme.error : null),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: view.progress,
                            minHeight: 8,
                            backgroundColor:
                                theme.colorScheme.surfaceContainerHighest,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          S.longTaskStats(view.totalCredit, view.bonus,
                              view.latePenalty, view.earned),
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: t.isClosed
                              ? OutlinedButton.icon(
                                  onPressed: () => s.reopenLongTask(t),
                                  icon: const Icon(Icons.undo),
                                  label: Text(t.isFailed ? S.reopenFailed : S.reopen),
                                )
                              : FilledButton.icon(
                                  onPressed: () async {
                                    final left = view.milestones.length -
                                        view.doneCount;
                                    if (left > 0 &&
                                        !await confirmDialog(context,
                                            title: S.finishTaskTitle,
                                            message: S.finishTaskMsg(left, view.bonus),
                                            confirm: S.finish)) {
                                      return;
                                    }
                                    await s.finishLongTask(t);
                                  },
                                  icon: const Icon(Icons.flag),
                                  label: Text(S.finishTask(view.bonus)),
                                ),
                        ),
                        if (!t.isClosed)
                          Center(
                            child: TextButton.icon(
                              style: TextButton.styleFrom(
                                  foregroundColor: theme.colorScheme.error),
                              onPressed: () async {
                                if (await confirmDialog(context,
                                    title: S.markFailed,
                                    message: S.failTaskMsg(
                                        t.title, view.failPenalty),
                                    confirm: S.markFailed)) {
                                  await s.failLongTask(t);
                                }
                              },
                              icon: const Icon(Icons.close),
                              label: Text(S.markFailed),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
                  child: Text(
                      '${S.steps} (${view.doneCount}/${view.milestones.length})',
                      style: theme.textTheme.titleSmall
                          ?.copyWith(color: theme.colorScheme.primary)),
                ),
                if (view.milestones.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      S.noSteps,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                for (final m in view.milestones)
                  _MilestoneTile(m: m, closed: t.isClosed),
              ],
            ),
          ),
          if (!t.isClosed)
            Material(
              color: theme.colorScheme.surfaceContainerLow,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: S.detailedAdd,
                        icon: const Icon(Icons.tune),
                        onPressed: () {
                          final text = _quick.text.trim();
                          _quick.clear();
                          showMilestoneForm(context, longTaskId: t.id!,
                              initialTitle: text);
                        },
                      ),
                      Expanded(
                        child: TextField(
                          controller: _quick,
                          focusNode: _focus,
                          textCapitalization: TextCapitalization.sentences,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _addQuick(t.id!),
                          decoration: InputDecoration(
                            hintText: S.addStep,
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
                        onPressed: () => _addQuick(t.id!),
                        icon: const Icon(Icons.add),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MilestoneTile extends StatelessWidget {
  const _MilestoneTile({required this.m, required this.closed});
  final Milestone m;

  /// Uzun görev bitmiş ya da başarısız sayılmışsa.
  final bool closed;

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final minutes = m.doneMinutes ?? m.minutes;
    return Dismissible(
      key: ValueKey('ms-${m.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        color: theme.colorScheme.errorContainer,
        child: Icon(Icons.delete_outline,
            color: theme.colorScheme.onErrorContainer),
      ),
      confirmDismiss: (_) => confirmDialog(context,
          title: S.deleteStepTitle,
          message: m.isDone
              ? S.deleteStepDoneMsg(m.title, m.credit)
              : S.deleteStepMsg(m.title)),
      onDismissed: (_) => s.deleteMilestone(m),
      child: ListTile(
        leading: m.isFailed
            ? IconButton(
                tooltip: S.undo,
                onPressed: () => s.toggleMilestoneFailed(m),
                icon: const Icon(Icons.cancel, color: MintoColors.danger),
              )
            : Checkbox(
                value: m.isDone, onChanged: (_) => s.toggleMilestone(m)),
        title: Text(m.title,
            style: m.isDone
                ? TextStyle(decoration: TextDecoration.lineThrough, color: muted)
                : null),
        subtitle: Text(
          [
            m.difficulty.label,
            formatMinutes(minutes),
            if (m.isDone) formatDayShort(m.doneDate!),
            if (m.isFailed)
              '${S.failedHeader} ${formatDayShort(m.failedDate!)}',
          ].join(' · '),
          style: TextStyle(color: muted),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
                m.isDone
                    ? fmtSigned(m.credit)
                    : m.isFailed
                        ? fmtSigned(-missPenalty(m.credit))
                        : fmtCredit(m.credit),
                style: theme.textTheme.titleMedium?.copyWith(
                    color: m.isDone
                        ? MintoColors.mint
                        : m.isFailed
                            ? MintoColors.danger
                            : muted,
                    fontWeight: FontWeight.w600)),
            if (!m.isDone && !m.isFailed && !closed)
              IconButton(
                tooltip: S.markFailed,
                visualDensity: VisualDensity.compact,
                onPressed: () => s.toggleMilestoneFailed(m),
                icon: Icon(Icons.close, size: 20, color: muted),
              ),
          ],
        ),
        onTap: () => showMilestoneForm(context,
            longTaskId: m.longTaskId, milestone: m),
        onLongPress: m.isDone || m.isFailed
            ? null
            : () async {
                final min = await askActualMinutes(context, m.title, m.minutes);
                if (min != null) await s.toggleMilestone(m, minutes: min);
              },
      ),
    );
  }
}

// ---------- Formlar ----------

/// Yeni uzun görev ekler (id döner) ya da var olanı düzenler.
Future<int?> showLongTaskForm(BuildContext context, {LongTask? task}) {
  FocusManager.instance.primaryFocus?.unfocus();
  return showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => ChangeNotifierProvider.value(
      value: context.read<AppState>(),
      child: _LongTaskForm(task: task),
    ),
  );
}

class _LongTaskForm extends StatefulWidget {
  const _LongTaskForm({this.task});
  final LongTask? task;

  @override
  State<_LongTaskForm> createState() => _LongTaskFormState();
}

class _LongTaskFormState extends State<_LongTaskForm> {
  late final _title = TextEditingController(text: widget.task?.title ?? '');
  late final _note = TextEditingController(text: widget.task?.note ?? '');
  late String _deadline;
  String? _error;

  @override
  void initState() {
    super.initState();
    _deadline = widget.task?.deadline ??
        addDaysKey(context.read<AppState>().today, 7);
  }

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickDeadline() async {
    final today = parseDay(context.read<AppState>().today);
    final current = parseDay(_deadline);
    final picked = await showDatePicker(
      context: context,
      firstDate: current.isBefore(today) ? current : today,
      lastDate: addDays(today, 365 * 5),
      initialDate: current,
      helpText: S.deadline,
    );
    if (picked != null) setState(() => _deadline = dayKey(picked));
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _error = S.errTitleEmpty);
      return;
    }
    final s = context.read<AppState>();
    final nav = Navigator.of(context);
    if (widget.task == null) {
      final id = await s.addLongTask(title, _note.text, _deadline);
      nav.pop(id);
    } else {
      await s.updateLongTask(
          widget.task!.copyWith(title: title, note: _note.text.trim(), deadline: _deadline));
      nav.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final theme = Theme.of(context);
    return Padding(
      padding: sheetPadding(context),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.task == null ? S.newLongTask : S.editLongTask,
                style: theme.textTheme.titleLarge),
            const SizedBox(height: 16),
            TextField(
              controller: _title,
              autofocus: widget.task == null,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: S.taskLabel,
                hintText: S.longTaskHint,
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              minLines: 1,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: S.noteOptional,
                border: const OutlineInputBorder(),
              ),
            ),
            SectionLabel(S.deadline),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final (label, days) in [
                  (S.oneWeek, 7),
                  (S.twoWeeks, 14),
                  (S.oneMonth, 30),
                  (S.threeMonths, 90),
                ])
                  ChoiceChip(
                    label: Text(label),
                    showCheckmark: false,
                    selected: _deadline == addDaysKey(s.today, days),
                    onSelected: (_) =>
                        setState(() => _deadline = addDaysKey(s.today, days)),
                  ),
                ActionChip(
                  avatar: const Icon(Icons.calendar_today, size: 18),
                  label: Text(formatDayShort(_deadline)),
                  onPressed: _pickDeadline,
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(deadlineText(_deadline, s.today),
                style: theme.textTheme.bodySmall),
            const SizedBox(height: 16),
            CreditBanner(S.longTaskFormBanner),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            ],
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(
                onPressed: _save,
                child: Text(widget.task == null ? S.create : S.save),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showMilestoneForm(BuildContext context,
    {required int longTaskId, Milestone? milestone, String initialTitle = ''}) {
  FocusManager.instance.primaryFocus?.unfocus();
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    builder: (_) => ChangeNotifierProvider.value(
      value: context.read<AppState>(),
      child: _MilestoneForm(
          longTaskId: longTaskId, milestone: milestone, initialTitle: initialTitle),
    ),
  );
}

class _MilestoneForm extends StatefulWidget {
  const _MilestoneForm(
      {required this.longTaskId, this.milestone, this.initialTitle = ''});
  final int longTaskId;
  final Milestone? milestone;
  final String initialTitle;

  @override
  State<_MilestoneForm> createState() => _MilestoneFormState();
}

class _MilestoneFormState extends State<_MilestoneForm> {
  late final TextEditingController _title;
  late final TextEditingController _minutes;
  late Difficulty _difficulty;
  String? _error;

  @override
  void initState() {
    super.initState();
    final s = context.read<AppState>();
    final m = widget.milestone;
    _title = TextEditingController(text: m?.title ?? widget.initialTitle);
    _minutes = TextEditingController(text: '${m?.minutes ?? s.defaultMinutes}');
    _difficulty = m?.difficulty ?? s.defaultDifficulty;
  }

  @override
  void dispose() {
    _title.dispose();
    _minutes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    final parsed = int.tryParse(_minutes.text.trim());
    final minutes = parsed ?? 0;
    if (title.isEmpty || parsed == null || parsed < 0 || parsed > 1440) {
      setState(() => _error = title.isEmpty ? S.errStepEmpty : S.errMinutesRange);
      return;
    }
    final s = context.read<AppState>();
    Navigator.of(context).pop();
    if (widget.milestone == null) {
      await s.addMilestone(widget.longTaskId, title,
          difficulty: _difficulty, minutes: minutes);
    } else {
      await s.updateMilestone(widget.milestone!
          .copyWith(title: title, difficulty: _difficulty, minutes: minutes));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final credit = calcCredit(_difficulty, int.tryParse(_minutes.text) ?? 0);
    return Padding(
      padding: sheetPadding(context),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.milestone == null ? S.newStep : S.editStep,
                style: theme.textTheme.titleLarge),
            const SizedBox(height: 16),
            TextField(
              controller: _title,
              autofocus: widget.milestone == null && widget.initialTitle.isEmpty,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: S.stepLabel,
                hintText: S.stepHint,
                border: const OutlineInputBorder(),
              ),
            ),
            SectionLabel(S.difficulty),
            DifficultyPicker(
                value: _difficulty,
                onChanged: (d) => setState(() => _difficulty = d)),
            SectionLabel(S.estimatedTime),
            MinutesPicker(controller: _minutes, onChanged: () => setState(() {})),
            const SizedBox(height: 20),
            CreditBanner(S.creditOnly(credit)),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            ],
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(
                onPressed: _save,
                child: Text(widget.milestone == null ? S.add : S.save),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
