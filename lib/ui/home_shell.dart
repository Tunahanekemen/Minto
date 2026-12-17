import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../services/reminders.dart';
import '../state/app_state.dart';
import 'journal_page.dart';
import 'long_tasks_page.dart';
import 'pomodoro_page.dart';
import 'reports_page.dart';
import 'settings_page.dart';
import 'today_page.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  late final AppState _state;

  static const _pages = <Widget>[
    TodayPage(),
    LongTasksPage(),
    JournalPage(),
    ReportsPage(),
    SettingsPage(),
  ];

  @override
  void initState() {
    super.initState();
    _state = context.read<AppState>();
    _state.addListener(_showNotices);
    WidgetsBinding.instance.addPostFrameCallback((_) => _showNotices());
  }

  @override
  void dispose() {
    _state.removeListener(_showNotices);
    super.dispose();
  }

  /// Gün kapanışı cezaları ve kısa mesajlar için alt bilgi çubuğu.
  void _showNotices() {
    if (!mounted) return;
    final tab = _state.requestedTab;
    if (tab != null) {
      _state.requestedTab = null;
      if (tab != _index) {
        FocusScope.of(context).unfocus();
        setState(() => _index = tab);
      }
    }
    final messenger = ScaffoldMessenger.of(context);
    final n = _state.pendingNotice;
    if (n != null) {
      _state.pendingNotice = null;
      messenger.showSnackBar(SnackBar(
        content: Text(S.penaltyNotice(
            n.days, n.missed, n.penalty, n.latePenalty)),
        duration: const Duration(seconds: 5),
      ));
    }
    final msg = _state.pendingMessage;
    if (msg != null) {
      _state.pendingMessage = null;
      messenger.showSnackBar(SnackBar(content: Text(msg)));
    }
    if (_state.openPomodoroRequested) {
      _state.openPomodoroRequested = false;
      _showPomodoro();
    }
    if (_state.alarmsWiped) {
      _state.alarmsWiped = false;
      _showWipedDialog();
    }
  }

  /// Pomodoro bildirimine dokunulunca sayfayı açar (zaten açıksa açmaz).
  void _showPomodoro() {
    // Uygulama bildirimden açıldıysa ilk kare henüz çizilmemiş olabilir.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      var open = false;
      Navigator.of(context).popUntil((r) {
        open = r.settings.name == 'pomodoro';
        return open || r.isFirst;
      });
      if (!open) openPomodoroPage(context);
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  Future<void> _showWipedDialog() async {
    final r = _state.reminders;
    if (r == null) return;
    final st = await r.status();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.alarm_off),
        title: Text(S.alarmsWipedTitle),
        content: Text(S.alarmsWipedBody(backgroundTip(st.maker))),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(S.ok),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              r.openAutostart();
            },
            child: Text(S.openSettings),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Rebuild the labels when the language changes.
    context.select<AppState, String>((s) => s.language);
    return Scaffold(
      body: IndexedStack(index: _index, children: _pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) {
          FocusScope.of(context).unfocus();
          // Açıkken tekrar "Bugün"e dokunmak başka günden bugüne döndürür.
          if (i == 0 && _index == 0) _state.showDay(null);
          setState(() => _index = i);
        },
        destinations: [
          NavigationDestination(
              icon: const Icon(Icons.today_outlined),
              selectedIcon: const Icon(Icons.today),
              label: S.navToday),
          NavigationDestination(
              icon: const Icon(Icons.flag_outlined),
              selectedIcon: const Icon(Icons.flag),
              label: S.navLongTerm),
          NavigationDestination(
              icon: const Icon(Icons.menu_book_outlined),
              selectedIcon: const Icon(Icons.menu_book),
              label: S.navJournal),
          NavigationDestination(
              icon: const Icon(Icons.insights_outlined),
              selectedIcon: const Icon(Icons.insights),
              label: S.navReports),
          NavigationDestination(
              icon: const Icon(Icons.settings_outlined),
              selectedIcon: const Icon(Icons.settings),
              label: S.navSettings),
        ],
      ),
    );
  }
}
