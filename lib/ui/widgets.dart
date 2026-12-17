import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../core/credit.dart';
import '../core/dates.dart';
import '../l10n/strings.dart';

const minutePresets = [5, 10, 15, 30, 45, 60, 90, 120];

/// Alt sayfa içeriği için: klavye ya da Android'in alt tuşları (3 tuşlu
/// gezinme) içeriğin üstüne binmesin.
EdgeInsets sheetPadding(BuildContext context) {
  final mq = MediaQuery.of(context);
  return EdgeInsets.only(
    left: 20,
    right: 20,
    bottom: max(mq.viewInsets.bottom, mq.viewPadding.bottom) + 16,
  );
}

class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 8),
        child: Text(text, style: Theme.of(context).textTheme.titleSmall),
      );
}

class DifficultyPicker extends StatelessWidget {
  const DifficultyPicker(
      {super.key, required this.value, required this.onChanged});
  final Difficulty value;
  final ValueChanged<Difficulty> onChanged;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        child: SegmentedButton<Difficulty>(
          showSelectedIcon: false,
          segments: [
            for (final d in Difficulty.values)
              ButtonSegment(value: d, label: Text(d.label)),
          ],
          selected: {value},
          onSelectionChanged: (v) => onChanged(v.first),
        ),
      );
}

/// Hazır süre seçenekleri + elle dakika girişi.
class MinutesPicker extends StatelessWidget {
  const MinutesPicker(
      {super.key, required this.controller, required this.onChanged});
  final TextEditingController controller;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final current = int.tryParse(controller.text);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final m in [0, ...minutePresets])
              ChoiceChip(
                label: Text(formatMinutes(m)),
                selected: current == m,
                showCheckmark: false,
                onSelected: (_) {
                  controller.text = '$m';
                  onChanged();
                },
              ),
          ],
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: 150,
          child: TextField(
            controller: controller,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(4),
            ],
            onChanged: (_) => onChanged(),
            decoration: InputDecoration(
              labelText: S.minutesLabel,
              suffixText: S.minuteUnit,
              isDense: true,
              border: const OutlineInputBorder(),
            ),
          ),
        ),
      ],
    );
  }
}

class CreditBanner extends StatelessWidget {
  const CreditBanner(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(text,
          style: theme.textTheme.titleMedium
              ?.copyWith(color: theme.colorScheme.onPrimaryContainer)),
    );
  }
}

Future<bool> confirmDialog(BuildContext context,
    {required String title,
    required String message,
    String? confirm}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(S.cancel)),
        FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(confirm ?? S.delete)),
      ],
    ),
  );
  return r ?? false;
}

/// "Gerçekte kaç dakika sürdü?" sorusu.
/// [label] ve [confirm] verilirse aynı pencere başka bir dakika sorusu için
/// kullanılır.
Future<int?> askActualMinutes(BuildContext context, String title, int initial,
    {String? label, String? confirm}) {
  return showDialog<int>(
    context: context,
    builder: (ctx) => _ActualMinutesDialog(
        title: title, initial: initial, label: label, confirm: confirm),
  );
}

class _ActualMinutesDialog extends StatefulWidget {
  const _ActualMinutesDialog(
      {required this.title, required this.initial, this.label, this.confirm});
  final String? label;
  final String? confirm;
  final String title;
  final int initial;

  @override
  State<_ActualMinutesDialog> createState() => _ActualMinutesDialogState();
}

class _ActualMinutesDialogState extends State<_ActualMinutesDialog> {
  late final _ctl = TextEditingController(text: '${widget.initial}');

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  void _submit() {
    final m = int.tryParse(_ctl.text.trim());
    if (m != null && m >= 0 && m <= 1440) Navigator.pop(context, m);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(widget.title),
        content: TextField(
          controller: _ctl,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(4),
          ],
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            labelText: widget.label ?? S.actualMinutesQuestion,
            suffixText: S.minuteUnit,
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(S.cancel)),
          FilledButton(
              onPressed: _submit,
              child: Text(widget.confirm ?? S.complete)),
        ],
      );
}

String formatDayLong(String day) =>
    DateFormat('d MMMM y, EEEE', S.dateLocale).format(parseDay(day));

String formatDayShort(String day) =>
    DateFormat('d MMMM', S.dateLocale).format(parseDay(day));

/// Bitiş tarihine göre "5 gün kaldı", "Bugün son gün", "3 gün gecikti".
String deadlineText(String deadline, String today) {
  final diff = daysBetween(today, deadline);
  if (diff > 1) return S.daysLeft(diff);
  if (diff == 1) return S.lastDayTomorrow;
  if (diff == 0) return S.lastDayToday;
  return S.daysLate(-diff);
}
