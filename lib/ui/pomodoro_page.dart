import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/pomodoro.dart';
import '../l10n/strings.dart';
import '../services/reminders.dart';
import '../state/app_state.dart';
import 'theme.dart';
import 'widgets.dart';

/// Saniyede bir yeniden çizer (geri sayım için).
class _Ticker extends StatefulWidget {
  const _Ticker({required this.builder});
  final WidgetBuilder builder;

  @override
  State<_Ticker> createState() => _TickerState();
}

class _TickerState extends State<_Ticker> {
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(
      const Duration(milliseconds: 500),
      (_) => setState(() {}),
    );
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context);
}

Future<void> openPomodoroPage(BuildContext context) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: 'pomodoro'),
        builder: (_) => const PomodoroPage(),
      ),
    );

/// Bugün sayfasının en üstündeki kart.
class PomodoroCard extends StatelessWidget {
  const PomodoroCard({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => openPomodoroPage(context),
        child: _Ticker(
          builder: (_) {
            final p = s.pomo;
            final phases = s.pomoSettings.phases;
            final total = s.pomoSettings.durationMs(p.index);
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
              child: Row(
                children: [
                  SizedBox(
                    width: 36,
                    height: 36,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        CircularProgressIndicator(
                          value: p.idle ? 0 : 1 - s.pomoRemainingMs / total,
                          strokeWidth: 3,
                          backgroundColor:
                              theme.colorScheme.surfaceContainerHighest,
                        ),
                        Icon(
                          Icons.timer_outlined,
                          size: 18,
                          color: theme.colorScheme.primary,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Pomodoro'),
                        Text(
                          p.fresh
                              ? S.pomoCardIdle(
                                  s.pomoSettings.work,
                                  s.pomoSettings.shortBreak,
                                )
                              : '${S.phaseName(phases[p.index])}'
                                    '${p.paused ? ' · ${S.pomoPaused}' : ''}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  Text(
                    formatClock(s.pomoRemainingMs),
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: p.running ? theme.colorScheme.primary : null,
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton.filledTonal(
                    tooltip: p.running ? S.pause : S.start,
                    onPressed: p.running ? s.pausePomodoro : s.startPomodoro,
                    icon: Icon(p.running ? Icons.pause : Icons.play_arrow),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class PomodoroPage extends StatefulWidget {
  const PomodoroPage({super.key});

  @override
  State<PomodoroPage> createState() => _PomodoroPageState();
}

class _PomodoroPageState extends State<PomodoroPage>
    with WidgetsBindingObserver {
  /// Dokunulmadan bu kadar geçince uyku ekranına geçilir.
  static const _idleBeforeSleep = Duration(seconds: 30);

  late final AppState _state;
  Reminders? get _reminders => _state.reminders;
  Timer? _timer;
  DateTime _touched = DateTime.now();
  bool _asleep = false;
  bool _keepOn = false;

  @override
  void initState() {
    super.initState();
    _state = context.read<AppState>();
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) => _tick());
    WidgetsBinding.instance.addPostFrameCallback((_) => _tick());
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _reminders?.setScreen(keepOn: false);
    _showSystemBars();
    super.dispose();
  }

  /// Tam ekrandan sonra yalnızca edgeToEdge demek çubukları geri getirmiyor.
  static Future<void> _showSystemBars() async {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.manual,
        overlays: SystemUiOverlay.values);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _wake();
  }

  bool get _sleepAllowed =>
      _state.pomoSettings.showInSleep && _state.pomo.running;

  void _tick() {
    if (!mounted) return;
    // Üstte başka bir pencere (ayar diyaloğu) varken uyuma.
    final onTop = ModalRoute.of(context)?.isCurrent ?? true;
    if (!_asleep &&
        onTop &&
        _sleepAllowed &&
        DateTime.now().difference(_touched) >= _idleBeforeSleep) {
      _sleep();
    } else if (_asleep && !_sleepAllowed) {
      _wake();
    }
    _applyScreen();
    setState(() {});
  }

  void _applyScreen() {
    final keep = _sleepAllowed;
    if (keep == _keepOn) return;
    _keepOn = keep;
    _reminders?.setScreen(keepOn: keep, dim: keep && _asleep);
  }

  void _sleep() {
    _asleep = true;
    _keepOn = true;
    _reminders?.setScreen(keepOn: true, dim: true);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    setState(() {});
  }

  void _wake() {
    _touched = DateTime.now();
    if (!_asleep) return;
    _asleep = false;
    _keepOn = _sleepAllowed;
    _reminders?.setScreen(keepOn: _keepOn);
    _showSystemBars();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    if (_asleep) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (_, _) => _wake(),
        child: _SleepScreen(state: s, onTap: _wake),
      );
    }
    final theme = Theme.of(context);
    final p = s.pomo;
    final set = s.pomoSettings;
    final phases = set.phases;
    final left = s.pomoRemainingMs;
    final isWork = phases[p.index] == PhaseKind.work;
    final accent = isWork ? theme.colorScheme.primary : MintoColors.warning;

    return Listener(
      onPointerDown: (_) => _touched = DateTime.now(),
      onPointerMove: (_) => _touched = DateTime.now(),
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Pomodoro'),
          actions: [
            if (set.showInSleep && p.running)
              IconButton(
                tooltip: S.sleepNow,
                onPressed: _sleep,
                icon: const Icon(Icons.bedtime_outlined),
              ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              Center(
                child: SizedBox(
                  width: 240,
                  height: 240,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CircularProgressIndicator(
                        value: p.idle ? 0 : 1 - left / set.durationMs(p.index),
                        strokeWidth: 10,
                        strokeCap: StrokeCap.round,
                        color: accent,
                        backgroundColor:
                            theme.colorScheme.surfaceContainerHighest,
                      ),
                      Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            S.phaseName(phases[p.index]),
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: accent,
                            ),
                          ),
                          Text(
                            formatClock(left),
                            style: theme.textTheme.displayLarge?.copyWith(
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          Text(
                            S.pomoRound(p.index ~/ 2 + 1, set.rounds),
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (var i = 0; i < phases.length; i++)
                    _PhaseChip(
                      minutes: set.minutesOf(phases[i]),
                      work: phases[i] == PhaseKind.work,
                      current: i == p.index,
                      passed: i < p.index,
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton.outlined(
                    tooltip: S.reset,
                    onPressed: p.fresh ? null : s.resetPomodoro,
                    icon: const Icon(Icons.replay),
                  ),
                  const SizedBox(width: 20),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(160, 56),
                    ),
                    onPressed: p.running ? s.pausePomodoro : s.startPomodoro,
                    icon: Icon(p.running ? Icons.pause : Icons.play_arrow),
                    label: Text(
                      p.running
                          ? S.pause
                          : p.paused
                          ? S.resume
                          : S.start,
                    ),
                  ),
                  const SizedBox(width: 20),
                  IconButton.outlined(
                    tooltip: S.skipPhase,
                    onPressed: p.fresh ? null : s.skipPomodoro,
                    icon: const Icon(Icons.skip_next),
                  ),
                ],
              ),
              SectionLabel(S.pomoDurations),
              _Stepper(
                label: S.phaseName(PhaseKind.work),
                value: set.work,
                step: 5,
                max: 180,
                suffix: S.minuteUnit,
                onChanged: (v) => s.setPomodoroSettings(set.copyWith(work: v)),
              ),
              _Stepper(
                label: S.phaseName(PhaseKind.shortBreak),
                value: set.shortBreak,
                step: 1,
                max: 180,
                suffix: S.minuteUnit,
                onChanged: (v) =>
                    s.setPomodoroSettings(set.copyWith(shortBreak: v)),
              ),
              _Stepper(
                label: S.phaseName(PhaseKind.longBreak),
                value: set.longBreak,
                step: 5,
                max: 180,
                suffix: S.minuteUnit,
                onChanged: (v) =>
                    s.setPomodoroSettings(set.copyWith(longBreak: v)),
              ),
              _Stepper(
                label: S.pomoRounds,
                value: set.rounds,
                step: 1,
                max: 8,
                onChanged: (v) =>
                    s.setPomodoroSettings(set.copyWith(rounds: v)),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(S.pomoAutoNext),
                subtitle: Text(S.pomoAutoNextHint),
                value: set.autoNext,
                onChanged: (v) =>
                    s.setPomodoroSettings(set.copyWith(autoNext: v)),
              ),
              SectionLabel(S.pomoAlertLabel),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final a in PomodoroAlert.values)
                    ChoiceChip(
                      label: Text(S.pomoAlert(a)),
                      selected: set.alert == a,
                      onSelected: (_) =>
                          s.setPomodoroSettings(set.copyWith(alert: a)),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                S.pomoAlertHint(set.alert),
                style: theme.textTheme.bodySmall,
              ),
              SectionLabel(S.pomoSleepMode),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(S.pomoShowInSleep),
                subtitle: Text(
                  set.showInSleep ? S.pomoShowInSleepOn : S.pomoShowInSleepOff,
                ),
                value: set.showInSleep,
                onChanged: (v) {
                  _touched = DateTime.now();
                  s.setPomodoroSettings(set.copyWith(showInSleep: v));
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Siyah zemin üstünde kısık sayaç. Dokununca uyanır.
class _SleepScreen extends StatelessWidget {
  const _SleepScreen({required this.state, required this.onTap});
  final AppState state;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = state.pomo;
    const color = Color(0xFF4C8F6E);
    // Ekran yanmasın diye yazı her dakika biraz yer değiştirir.
    final shift = (DateTime.now().minute % 5 - 2) * 0.12;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Align(
          alignment: Alignment(0, shift),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                formatClock(state.pomoRemainingMs),
                style: const TextStyle(
                  color: color,
                  fontSize: 84,
                  fontWeight: FontWeight.w200,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              Text(
                S.phaseName(state.pomoSettings.phases[p.index]),
                style: const TextStyle(color: color, fontSize: 18),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PhaseChip extends StatelessWidget {
  const _PhaseChip({
    required this.minutes,
    required this.work,
    required this.current,
    required this.passed,
  });
  final int minutes;
  final bool work;
  final bool current;
  final bool passed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = work ? scheme.primary : MintoColors.warning;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: current ? color.withValues(alpha: 0.22) : null,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: current ? color : scheme.outlineVariant,
          width: current ? 1.5 : 1,
        ),
      ),
      child: Text(
        '$minutes',
        style: TextStyle(
          color: passed ? scheme.outline : color,
          fontWeight: current ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
    );
  }
}

/// "Etiket  − 25 dk +". Değere dokununca elle yazılabilir.
class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.label,
    required this.value,
    required this.step,
    required this.max,
    required this.onChanged,
    this.suffix = '',
  });
  final String label;
  final int value;
  final int step;
  final int max;
  final String suffix;
  final ValueChanged<int> onChanged;

  void _set(int v) {
    final next = v.clamp(1, max);
    if (next != value) onChanged(next);
  }

  Future<void> _type(BuildContext context) async {
    final v = await askActualMinutes(
      context,
      label,
      value,
      label: S.minutesLabel,
      confirm: S.save,
    );
    if (v != null) _set(v);
  }

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: Text(label)),
      IconButton(
        // 5'er adımda 1'den 5'e, 10'a… yuvarlanır.
        onPressed: value <= 1 ? null : () => _set((value - 1) ~/ step * step),
        icon: const Icon(Icons.remove_circle_outline),
      ),
      InkWell(
        onTap: suffix.isEmpty ? null : () => _type(context),
        borderRadius: BorderRadius.circular(8),
        child: SizedBox(
          width: 64,
          height: 40,
          child: Center(
            child: Text(
              '$value $suffix'.trim(),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
        ),
      ),
      IconButton(
        onPressed: value >= max ? null : () => _set((value ~/ step + 1) * step),
        icon: const Icon(Icons.add_circle_outline),
      ),
    ],
  );
}
