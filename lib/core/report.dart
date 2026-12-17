import '../data/models.dart';
import '../l10n/strings.dart';
import 'credit.dart';

/// "A, B, C and 2 more" — at most [max] names.
String _names(List<String> names, {int max = 4}) {
  final shown = names.take(max).join(', ');
  return names.length > max ? '$shown ${S.andMore(names.length - max)}' : shown;
}

/// Title and text of the end-of-day notification; null when the day has no
/// tasks.
///
/// [current] false writes a generic text instead of the current state (the
/// notification can arrive without the app having been opened that day).
/// [steps] are long-task steps finished that day, [notes] the journal entries
/// written that day.
(String, String)? dailyReportText(
  List<DayItem> items, {
  List<DoneStep> steps = const [],
  int notes = 0,
  bool current = true,
}) {
  if (items.isEmpty) return null;
  final total = items.length;
  if (!current) return (S.reportPlannedTitle(total), S.reportPlannedBody);

  final done = items.where((i) => i.isDone).toList();
  final left = items.where((i) => i.isOpen).toList();
  final failed = items.where((i) => i.isFailed).toList();
  final minutes = done.fold<int>(0, (s, i) => s + i.completion!.minutes) +
      steps.fold<int>(0, (s, st) => s + st.minutes);
  final earned = done.fold<double>(0, (s, i) => s + i.completion!.creditDelta) +
      steps.fold<double>(0, (s, st) => s + st.credit);
  final loss = left.fold<double>(0, (s, i) => s + missPenalty(i.task.credit));

  final title = done.length == total
      ? S.reportAllDoneTitle(total, minutes, earned)
      : S.reportPartialTitle(done.length, total, minutes, earned);
  final lines = <String>[
    if (done.isNotEmpty)
      S.reportDoneLine(done.length, _names([for (final i in done) i.task.title])),
    if (failed.isNotEmpty)
      S.reportFailedLine(
          failed.length, _names([for (final i in failed) i.task.title])),
    if (left.isNotEmpty)
      S.reportLeftLine(
          left.length, _names([for (final i in left) i.task.title]), loss),
    if (done.isEmpty && failed.isEmpty && left.isNotEmpty) S.reportNothingYet,
    if (steps.isNotEmpty)
      S.reportStepsLine(steps.length, steps.fold<int>(0, (s, x) => s + x.minutes)),
    if (notes > 0) S.reportNotesLine(notes),
  ];
  return (title, lines.join('\n'));
}
