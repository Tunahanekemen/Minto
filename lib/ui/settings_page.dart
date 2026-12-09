import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/credit.dart';
import '../core/dates.dart';
import '../l10n/strings.dart';
import '../services/files.dart';
import '../services/reminders.dart';
import '../state/app_state.dart';
import 'theme.dart';
import 'widgets.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(S.navSettings)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(S.language, style: theme.textTheme.titleMedium),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<String>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: 'system', label: Text(S.languageSystem)),
                const ButtonSegment(value: 'tr', label: Text('Türkçe')),
                const ButtonSegment(value: 'en', label: Text('English')),
              ],
              selected: {s.language},
              onSelectionChanged: (v) => s.chooseLanguage(v.first),
            ),
          ),
          const Divider(height: 40),
          Text(S.quickAddDefaults, style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(S.quickAddDefaultsHint, style: theme.textTheme.bodySmall),
          const SizedBox(height: 12),
          DifficultyPicker(
            value: s.defaultDifficulty,
            onChanged: (d) => s.setDefaults(d, s.defaultMinutes),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final m in minutePresets)
                ChoiceChip(
                  label: Text(formatMinutes(m)),
                  showCheckmark: false,
                  selected: s.defaultMinutes == m,
                  onSelected: (_) => s.setDefaults(s.defaultDifficulty, m),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(S.defaultCredit(
              calcCredit(s.defaultDifficulty, s.defaultMinutes))),
          const Divider(height: 40),
          Text(S.remindersTitle, style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(S.remindersHelp, style: theme.textTheme.bodySmall),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => s.testReminder(alarm: false),
                icon: const Icon(Icons.notifications_outlined),
                label: Text(S.testNotification),
              ),
              OutlinedButton.icon(
                onPressed: () => s.testReminder(alarm: true),
                icon: const Icon(Icons.alarm),
                label: Text(S.testAlarm),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const _AlarmHealth(),
          const Divider(height: 40),
          Text(S.endOfDayReport, style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(S.endOfDayReportHelp, style: theme.textTheme.bodySmall),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(S.sendReport),
            value: s.reportOn,
            onChanged: (v) => s.setReport(on: v),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: s.reportOn
                    ? () async {
                        final hm = s.reportTime.split(':');
                        final t = await showTimePicker(
                          context: context,
                          helpText: S.reportTimeHelp,
                          initialTime: TimeOfDay(
                              hour: int.parse(hm[0]), minute: int.parse(hm[1])),
                        );
                        if (t != null) {
                          await s.setReport(
                              time: '${t.hour.toString().padLeft(2, '0')}:'
                                  '${t.minute.toString().padLeft(2, '0')}');
                        }
                      }
                    : null,
                icon: const Icon(Icons.schedule),
                label: Text(S.timeAt(s.reportTime)),
              ),
              OutlinedButton.icon(
                onPressed: s.showReportNow,
                icon: const Icon(Icons.summarize_outlined),
                label: Text(S.showNow),
              ),
            ],
          ),
          const Divider(height: 40),
          Text(S.backupTitle, style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(S.backupHelp, style: theme.textTheme.bodySmall),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                onPressed: () => _backup(context),
                icon: const Icon(Icons.save_alt),
                label: Text(S.saveBackup),
              ),
              OutlinedButton.icon(
                onPressed: () => _restore(context),
                icon: const Icon(Icons.restore),
                label: Text(S.restoreBackup),
              ),
            ],
          ),
          const Divider(height: 40),
          Text(S.howCreditsWork, style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Text(S.creditExplainer),
          const Divider(height: 40),
          Row(
            children: [
              const MintoLogo(size: 48),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Minto', style: theme.textTheme.titleMedium),
                    Text(S.aboutText, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

void _snack(BuildContext context, String text) => ScaffoldMessenger.of(context)
    .showSnackBar(SnackBar(content: Text(text)));

Future<void> _backup(BuildContext context) async {
  final s = context.read<AppState>();
  final name = 'minto-yedek-${s.today}.json';
  try {
    final ok = await Files.saveText(name, await s.exportJson());
    if (ok && context.mounted) _snack(context, S.backupSaved(name));
  } catch (e) {
    if (context.mounted) _snack(context, S.backupSaveFailed('$e'));
  }
}

Future<void> _restore(BuildContext context) async {
  final s = context.read<AppState>();
  final ok = await confirmDialog(
    context,
    title: S.restoreTitle,
    message: S.restoreMsg,
    confirm: S.chooseFile,
  );
  if (!ok) return;
  try {
    final text = await Files.openText();
    if (text == null) return;
    await s.importJson(text);
    if (context.mounted) {
      _snack(context, S.backupLoaded(s.balance, s.items.length));
    }
  } on FormatException catch (e) {
    if (context.mounted) _snack(context, e.message);
  } catch (e) {
    if (context.mounted) _snack(context, S.backupLoadFailed('$e'));
  }
}

/// Alarmın bu telefonda düzgün çalışması için gerekenleri gösterir; eksik
/// olanlar için ayarı açan bir düğme verir. Uygulamaya dönünce yenilenir.
class _AlarmHealth extends StatefulWidget {
  const _AlarmHealth();

  @override
  State<_AlarmHealth> createState() => _AlarmHealthState();
}

class _AlarmHealthState extends State<_AlarmHealth>
    with WidgetsBindingObserver {
  AlarmStatus? _status;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _load();
  }

  Future<void> _load() async {
    final r = context.read<AppState>().reminders;
    if (r == null) return;
    final st = await r.status();
    if (mounted) setState(() => _status = st);
  }

  @override
  Widget build(BuildContext context) {
    context.select<AppState, String>((s) => s.language); // rebuild on language change
    final st = _status;
    final r = context.read<AppState>().reminders;
    if (st == null || r == null) return const SizedBox.shrink();
    final rows = <Widget>[
      if (st.alarmVolume == 0)
        _HealthRow(text: S.alarmVolumeOff),
      if (!st.fullScreen)
        _HealthRow(
          text: S.fullScreenOff,
          action: S.allow,
          onTap: r.openFullScreenSettings,
        ),
      if (!st.battery)
        _HealthRow(
          text: S.batteryRestricted,
          action: S.remove,
          onTap: r.requestBatteryExemption,
        ),
    ];
    if (rows.isEmpty) {
      rows.add(_HealthRow(ok: true, text: S.alarmReady));
    }
    rows.add(_HealthRow(
      info: true,
      text: S.swipeAwayTip(backgroundTip(st.maker)),
      action: S.openSettings,
      onTap: r.openAutostart,
    ));
    return Column(children: rows);
  }
}

class _HealthRow extends StatelessWidget {
  const _HealthRow(
      {required this.text,
      this.action,
      this.onTap,
      this.ok = false,
      this.info = false});
  final String text;
  final String? action;
  final Future<void> Function()? onTap;
  final bool ok;
  final bool info;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = ok || info ? theme.colorScheme.primary : MintoColors.warning;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
        child: Row(
          children: [
            Icon(
                info
                    ? Icons.info_outline
                    : ok
                        ? Icons.check_circle_outline
                        : Icons.warning_amber_rounded,
                color: color),
            const SizedBox(width: 12),
            Expanded(child: Text(text, style: theme.textTheme.bodySmall)),
            if (action != null)
              TextButton(onPressed: () => onTap?.call(), child: Text(action!)),
          ],
        ),
      ),
    );
  }
}
