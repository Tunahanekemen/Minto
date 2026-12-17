import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';

import '../core/credit.dart';
import '../core/dates.dart';
import '../core/pomodoro.dart';
import '../core/rewards.dart';
import '../core/tree.dart';
import '../data/models.dart';
import '../data/repository.dart';
import '../l10n/strings.dart';
import '../services/reminders.dart';

class AppState extends ChangeNotifier with WidgetsBindingObserver {
  AppState(this.repo, {this.reminders});

  final Repo repo;
  final Reminders? reminders;

  List<DayItem> items = [];
  List<LongTaskView> longTasks = [];
  List<JournalEntry> journal = [];
  double balance = 0;
  int streak = 0;
  String today = '';
  Difficulty defaultDifficulty = Difficulty.medium;
  int defaultMinutes = 30;

  /// Gün kapanışında ceza yazıldıysa arayüz bir kez gösterir.
  CloseResult? pendingNotice;

  /// Arayüzde bir kez gösterilecek kısa mesaj (örn. izin uyarısı).
  String? pendingMessage;

  /// Telefon Minto'yu zorla durdurup kurulu alarmları silmiş (yeniden
  /// kuruldu). Arayüz bir kez açıklama gösterir.
  bool alarmsWiped = false;

  /// Arayüzün geçmesi istenen sekme; ana kabuk bir kez okur.
  int? requestedTab;

  /// Her yenilemede artar; raporlar gibi kendi verisini çeken sayfalar
  /// buna bakarak yeniden yükler.
  int revision = 0;

  bool reportOn = true;
  String reportTime = defaultReportTime;

  PomodoroSettings pomoSettings = const PomodoroSettings();
  PomodoroState _pomo = const PomodoroState();

  /// Pomodoro bildirimine dokunulduysa arayüz sayfayı bir kez açar.
  bool openPomodoroRequested = false;

  int get _nowMs => repo.clock().millisecondsSinceEpoch;

  /// Şu anki pomodoro durumu (süresi dolan aşamalar ilerletilmiş).
  PomodoroState get pomo => _pomo.resolve(pomoSettings, _nowMs);
  int get pomoRemainingMs => pomo.remainingMs(pomoSettings, _nowMs);

  Tree? tree;
  List<Tree> forest = [];
  List<Reward> rewards = [];
  List<Purchase> purchases = [];

  /// Dün bir görev kaçtıysa ve bugün henüz hiçbir şey yapılmadıysa ağacın
  /// yaprakları solar.
  bool treeThirsty = false;

  /// 'system' follows the phone's language; otherwise 'tr' or 'en'.
  String language = 'system';

  /// Day the Reports tab should jump to (set by the end-of-day notification).
  String? requestedReportDay;

  /// Opens the Reports tab on a single day's detailed report.
  void openReport(String day) {
    requestedReportDay = day;
    requestTab(3);
  }

  /// Applies [language] to the app's strings and date formats.
  void _applyLanguage() {
    final code = language == 'system'
        ? WidgetsBinding.instance.platformDispatcher.locale.languageCode
        : language;
    setLanguage(code == 'tr' ? 'tr' : 'en');
  }

  // ---------- başka bir günü görme ----------

  /// Bugün sayfasında gösterilen gün; null ise bugün.
  String? viewDay;
  List<DayItem> viewItems = [];
  List<DoneStep> viewSteps = [];
  List<JournalEntry> viewJournal = [];
  double viewNet = 0;

  String get shownDay => viewDay ?? today;
  bool get viewingPast => viewDay != null && viewDay!.compareTo(today) < 0;
  bool get viewingFuture => viewDay != null && viewDay!.compareTo(today) > 0;

  Future<void> _loadView() async {
    final d = viewDay!;
    viewItems = await repo.dayItems(d);
    viewSteps = await repo.stepsDoneOn(d);
    viewJournal = await repo.journalOn(d);
    viewNet = await repo.netOn(d);
  }

  /// Bugün sayfasında [day] gününü gösterir (null: bugüne dön).
  Future<void> showDay(String? day) async {
    viewDay = (day == null || day == today) ? null : day;
    if (viewDay != null) await _loadView();
    notifyListeners();
  }

  /// Başka bir sayfadan bir güne gider (raporlardan güne dokununca).
  Future<void> openDay(String day) async {
    requestedTab = 0;
    await showDay(day);
  }

  void requestTab(int tab) {
    requestedTab = tab;
    notifyListeners();
  }

  Timer? _midnightTimer;
  Future<void>? _running;
  bool _dirty = false;
  bool _wantClose = false;

  /// Saati olanlar önce (saate göre), sonra eklenme sırası.
  List<DayItem> get pending {
    final list = items.where((i) => i.isOpen).toList();
    list.sort((a, b) {
      final ta = a.task.time, tb = b.task.time;
      if (ta != null && tb != null) return ta.compareTo(tb);
      if (ta != null) return -1;
      if (tb != null) return 1;
      return a.task.id!.compareTo(b.task.id!);
    });
    return list;
  }

  List<DayItem> get done => items.where((i) => i.isDone).toList();
  List<DayItem> get failed => items.where((i) => i.isFailed).toList();
  int get doneMinutes => done.fold(0, (s, i) => s + i.completion!.minutes);
  int get plannedMinutes => items.fold(
      0, (s, i) => s + (i.isDone ? i.completion!.minutes : i.task.minutes));
  double get earnedToday =>
      done.fold(0.0, (s, i) => s + i.completion!.creditDelta);

  List<LongTaskView> get activeLongTasks =>
      longTasks.where((l) => !l.task.isClosed).toList();
  List<LongTaskView> get finishedLongTasks =>
      longTasks.where((l) => l.task.isCompleted).toList();
  List<LongTaskView> get failedLongTasks =>
      longTasks.where((l) => l.task.isFailed).toList();

  LongTaskView? longTask(int id) {
    for (final l in longTasks) {
      if (l.task.id == id) return l;
    }
    return null;
  }

  Future<void> _loadSettings() async {
    final d = await repo.getMeta('default_difficulty');
    final m = await repo.getMeta('default_minutes');
    defaultDifficulty =
        d != null ? Difficulty.values.byName(d) : Difficulty.medium;
    defaultMinutes = m != null ? int.parse(m) : 30;
    reportOn = await repo.getMeta('report_on') != 'off';
    reportTime = await repo.getMeta('report_time') ?? defaultReportTime;
    language = await repo.getMeta('language') ?? 'system';
    _applyLanguage();
    pomoSettings = await repo.pomodoroSettings();
    _pomo = await repo.pomodoroState();
  }

  Future<void> init() async {
    await _loadSettings();
    reminders?.onComplete = _completeFromNotification;
    reminders?.onPendingChanged = refresh;
    reminders?.onOpenReport = () => openReport(repo.today);
    reminders?.onOpenPomodoro = () {
      openPomodoroRequested = true;
      notifyListeners();
    };
    WidgetsBinding.instance.addObserver(this);
    await refresh(close: true);
    reminders?.handleLaunch();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) refresh(close: true);
  }

  /// Yenilemeleri sıraya koyar: çalışırken gelen istek kaybolmaz, bittiğinde
  /// bir tur daha çalıştırılır.
  Future<void> refresh({bool close = false}) {
    _wantClose |= close;
    _dirty = true;
    return _running ??= _run().whenComplete(() => _running = null);
  }

  Future<void> _run() async {
    while (_dirty) {
      _dirty = false;
      final close = _wantClose;
      _wantClose = false;
      // Gün kapanmadan önce: kapanırsa o görev "kaçırıldı" sayılırdı.
      await _applyAlarmCompletions();
      if (close) {
        final r = await repo.closePastDays();
        if (r.hasPenalty) pendingNotice = r;
      }
      today = repo.today;
      items = await repo.itemsOn(today);
      longTasks = await repo.longTasks();
      journal = await repo.journal();
      balance = await repo.balance();
      streak = await repo.streak();
      tree = await repo.currentTree();
      forest = await repo.forest();
      rewards = await repo.rewards();
      purchases = await repo.purchases();
      final earnedNow = items.any((i) => i.isDone);
      treeThirsty = !earnedNow &&
          (failed.isNotEmpty ||
              (await repo.completionsOn(repo.yesterday))
                  .values
                  .any((c) => c.status == CompletionStatus.missed));
      if (viewDay == today) viewDay = null;
      if (viewDay != null) await _loadView();
      revision++;
      _scheduleMidnight();
      notifyListeners();
      if (await reminders?.reschedule(repo) ?? false) {
        alarmsWiped = true;
        notifyListeners();
      }
    }
  }

  void _scheduleMidnight() {
    _midnightTimer?.cancel();
    final now = repo.clock();
    final next = addDays(DateTime(now.year, now.month, now.day), 1);
    _midnightTimer = Timer(next.difference(now) + const Duration(seconds: 2),
        () => refresh(close: true));
  }

  /// Alarm ekranında/bildiriminde basılan "Tamamlandı"ları işler. Uygulama
  /// kapalıyken basılmış olabilirler; o günün kaydı olarak yazılır.
  Future<void> _applyAlarmCompletions() async {
    final list = await reminders?.takePendingCompletions() ?? const <String>[];
    final titles = <String>[];
    var credit = 0.0;
    for (final p in list.toSet()) {
      final parts = p.split('|');
      if (parts.length != 2) continue;
      final id = int.tryParse(parts[0]);
      final day = parts[1];
      if (id == null || day.compareTo(repo.today) > 0) continue;
      for (final i in await repo.itemsOn(day)) {
        if (i.task.id == id && i.completion == null) {
          await repo.complete(i.task, onDay: day);
          titles.add(i.task.title);
          credit += i.task.credit;
        }
      }
    }
    if (titles.isEmpty) return;
    pendingMessage = titles.length == 1
        ? S.taskDoneMsg(titles.first, credit)
        : S.tasksDoneFromAlarmMsg(titles.length, credit);
  }

  Future<void> _completeFromNotification(int taskId, String day) async {
    if (day != repo.today) return;
    await refresh();
    for (final i in items) {
      if (i.task.id == taskId && i.isOpen) {
        await repo.complete(i.task);
        await refresh();
        pendingMessage = S.taskDoneMsg(i.task.title, i.task.credit);
        notifyListeners();
        return;
      }
    }
  }

  Future<void> _checkReminderPermission(Task t) async {
    if (!t.hasReminder || reminders == null) return;
    final ok = await reminders!.ensurePermissions();
    if (!ok) {
      pendingMessage = S.notificationsOffMsg;
      notifyListeners();
    }
  }

  // ---------- günlük görevler ----------

  /// Hızlı ekleme: ileri bir gün açıksa o güne, değilse bugüne.
  Future<void> quickAdd(String title) => addTask(Task(
        title: title.trim(),
        difficulty: defaultDifficulty,
        minutes: defaultMinutes,
        recurrence: Recurrence.once,
        date: viewingFuture ? viewDay! : repo.today,
      ));

  Future<void> addTask(Task t) async {
    await repo.addTask(t);
    await _checkReminderPermission(t);
    await refresh();
  }

  Future<void> updateTask(Task t) async {
    await repo.updateTask(t);
    await _checkReminderPermission(t);
    await refresh();
  }

  Future<void> deleteTask(Task t) async {
    // Kaydırarak silmede satır hemen listeden kalkmalı.
    items = items.where((i) => i.task.id != t.id).toList();
    notifyListeners();
    await repo.deleteTask(t);
    await refresh();
  }

  Future<void> toggle(DayItem item) async {
    if (item.isOpen) {
      await repo.complete(item.task);
    } else {
      await repo.uncomplete(item.task);
    }
    await refresh();
  }

  Future<void> failTask(DayItem item) async {
    await repo.fail(item.task);
    await refresh();
  }

  Future<void> completeWithMinutes(DayItem item, int minutes) async {
    if (!item.isOpen) await repo.uncomplete(item.task);
    await repo.complete(item.task, minutes: minutes);
    await refresh();
  }

  // ---------- uzun süreli görevler ----------

  Future<int> addLongTask(String title, String note, String deadline) async {
    final t = await repo.addLongTask(LongTask(
        title: title.trim(),
        note: note.trim(),
        deadline: deadline,
        createdDate: repo.today));
    await refresh();
    return t.id!;
  }

  Future<void> updateLongTask(LongTask t) async {
    await repo.updateLongTask(t);
    await refresh();
  }

  Future<void> deleteLongTask(LongTask t) async {
    await repo.deleteLongTask(t);
    await refresh();
  }

  Future<void> finishLongTask(LongTask t) async {
    await repo.finishLongTask(t);
    await refresh();
  }

  Future<void> reopenLongTask(LongTask t) async {
    await repo.reopenLongTask(t);
    await refresh();
  }

  Future<void> failLongTask(LongTask t) async {
    await repo.failLongTask(t);
    await refresh();
  }

  Future<void> toggleMilestoneFailed(Milestone m) async {
    if (m.isFailed) {
      await repo.unfailMilestone(m);
    } else {
      await repo.failMilestone(m);
    }
    await refresh();
  }

  Future<void> addMilestone(int longTaskId, String title,
      {Difficulty? difficulty, int? minutes}) async {
    await repo.addMilestone(Milestone(
      longTaskId: longTaskId,
      title: title.trim(),
      difficulty: difficulty ?? defaultDifficulty,
      minutes: minutes ?? defaultMinutes,
    ));
    await refresh();
  }

  Future<void> updateMilestone(Milestone m) async {
    await repo.updateMilestone(m);
    await refresh();
  }

  Future<void> deleteMilestone(Milestone m) async {
    // Kaydırarak silmede satır hemen listeden kalkmalı.
    longTasks = [
      for (final l in longTasks)
        LongTaskView(l.task, l.milestones.where((x) => x.id != m.id).toList(),
            l.earned),
    ];
    notifyListeners();
    await repo.deleteMilestone(m);
    await refresh();
  }

  Future<void> toggleMilestone(Milestone m, {int? minutes}) async {
    if (m.isDone) {
      await repo.uncompleteMilestone(m);
    } else {
      await repo.completeMilestone(m, minutes: minutes);
    }
    await refresh();
  }

  // ---------- günlük (not defteri) ----------

  Future<void> addJournal(String text) async {
    if (text.trim().isEmpty) return;
    await repo.addJournal(text);
    await refresh();
  }

  Future<void> updateJournal(JournalEntry e, String text) async {
    await repo.updateJournal(e, text);
    await refresh();
  }

  Future<void> deleteJournal(JournalEntry e) async {
    await repo.deleteJournal(e);
    await refresh();
  }

  // ---------- pomodoro ----------

  Future<void> _setPomo(PomodoroState next) async {
    _pomo = next;
    notifyListeners();
    await repo.savePomodoroState(next);
    await refresh(); // bildirim ve alarmları yeniden kurar
  }

  Future<void> startPomodoro() async {
    await _setPomo(pomo.start(pomoSettings, _nowMs));
    if (reminders != null && !await reminders!.ensurePermissions()) {
      pendingMessage = S.notificationsOffMsg;
      notifyListeners();
    }
  }

  Future<void> pausePomodoro() => _setPomo(pomo.pause(pomoSettings, _nowMs));
  Future<void> skipPomodoro() => _setPomo(pomo.skip(pomoSettings, _nowMs));
  Future<void> resetPomodoro() => _setPomo(const PomodoroState());

  Future<void> setPomodoroSettings(PomodoroSettings next) async {
    // Önce eski sürelerle şu ana kadar ilerlet, sonra yenisini uygula.
    var state = pomo;
    pomoSettings = next;
    if (state.index >= next.phases.length) state = const PomodoroState();
    await repo.savePomodoroSettings(next);
    await _setPomo(state);
  }

  // ---------- kredi harcama ----------

  /// Krediyle yapılan ağaç işlemi; kredi yetmezse mesaj bırakır.
  Future<bool> _treeAction(Future<void> Function() action) async {
    try {
      await action();
      await refresh();
      return true;
    } on NotEnoughCredit {
      pendingMessage = S.notEnoughCredit;
      notifyListeners();
      return false;
    }
  }

  Future<bool> plantTree() => _treeAction(repo.plantTree);
  Future<bool> advanceTree() => _treeAction(repo.advanceTree);

  Future<void> saveReward(Reward r) async {
    await repo.saveReward(r);
    await refresh();
  }

  Future<void> deleteReward(Reward r) async {
    rewards = rewards.where((x) => x.id != r.id).toList();
    notifyListeners();
    await repo.deleteReward(r);
    await refresh();
  }

  Future<bool> buyReward(Reward r) async {
    try {
      await repo.buyReward(r);
      await refresh();
      return true;
    } on NotEnoughCredit {
      pendingMessage = S.notEnoughCredit;
      notifyListeners();
      return false;
    }
  }

  Future<void> undoPurchase(Purchase p) async {
    await repo.undoPurchase(p);
    await refresh();
  }

  // ---------- ayarlar ----------

  Future<void> setDefaults(Difficulty d, int minutes) async {
    defaultDifficulty = d;
    defaultMinutes = minutes;
    await repo.setMeta('default_difficulty', d.name);
    await repo.setMeta('default_minutes', '$minutes');
    notifyListeners();
  }

  Future<void> setReport({bool? on, String? time}) async {
    if (on != null) {
      reportOn = on;
      await repo.setMeta('report_on', on ? 'on' : 'off');
    }
    if (time != null) {
      reportTime = time;
      await repo.setMeta('report_time', time);
    }
    if (on == true && reminders != null) await reminders!.ensurePermissions();
    await refresh();
  }

  /// Sets the app language: 'system', 'tr' or 'en'.
  Future<void> chooseLanguage(String value) async {
    language = value;
    await repo.setMeta('language', value);
    _applyLanguage();
    await refresh(); // re-schedules reminders with translated text
  }

  Future<void> showReportNow() async {
    final r = reminders;
    if (r == null) return;
    if (!await r.ensurePermissions()) {
      pendingMessage = S.notificationsDeniedMsg;
    } else if (!await r.showReportNow(repo)) {
      pendingMessage = S.noTasksNoReportMsg;
    }
    notifyListeners();
  }

  // ---------- yedekleme ----------

  /// Bütün verinin JSON yedeği.
  Future<String> exportJson() async =>
      const JsonEncoder.withIndent(' ').convert(await repo.exportData());

  /// Yedeği geri yükler; mevcut verinin yerine geçer. Hatalı dosyada
  /// [FormatException] fırlatır ve veriye dokunmaz.
  Future<void> importJson(String text) async {
    final Object? data;
    try {
      data = jsonDecode(text);
    } on FormatException {
      throw FormatException(S.backupUnreadable);
    }
    if (data is! Map<String, Object?>) {
      throw FormatException(S.notABackup);
    }
    await repo.importData(data);
    viewDay = null;
    await _loadSettings();
    await refresh(close: true);
  }

  Future<void> testReminder({required bool alarm}) async {
    if (reminders == null) return;
    final ok = await reminders!.ensurePermissions();
    if (!ok) {
      pendingMessage = S.notificationsDeniedMsg;
      notifyListeners();
      return;
    }
    await reminders!.test(alarm: alarm);
    pendingMessage = alarm ? S.alarmTestMsg : S.notificationTestMsg;
    notifyListeners();
  }

  @override
  void dispose() {
    _midnightTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
