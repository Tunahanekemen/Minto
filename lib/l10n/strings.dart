import 'package:intl/intl.dart';

import '../core/pomodoro.dart';

/// All user-visible text, in Turkish and English side by side.
///
/// Use the global [S] anywhere (widgets, notifications, reports). The language
/// is switched with [setLanguage]; the app rebuilds because the app state
/// notifies its listeners afterwards.
class Strings {
  const Strings(this.code);

  /// 'tr' or 'en'.
  final String code;

  bool get tr => code == 'tr';

  /// Locale used for date formatting.
  String get dateLocale => tr ? 'tr_TR' : 'en_US';

  /// Turkish writes 1,5 and English 1.5.
  bool get decimalComma => tr;

  String _t(String turkish, String english) => tr ? turkish : english;

  // ---------- general ----------
  String get appName => 'Minto';
  String get cancel => _t('Vazgeç', 'Cancel');
  String get save => _t('Kaydet', 'Save');
  String get delete => _t('Sil', 'Delete');
  String get ok => _t('Tamam', 'OK');
  String get today => _t('Bugün', 'Today');
  String get tomorrow => _t('Yarın', 'Tomorrow');
  String get yesterday => _t('Dün', 'Yesterday');
  String get close => _t('Kapat', 'Close');
  String get done => _t('Tamamlandı', 'Done');

  List<String> get weekdayShort => tr
      ? const ['Pzt', 'Sal', 'Çar', 'Per', 'Cum', 'Cmt', 'Paz']
      : const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  String get minuteUnit => _t('dk', 'min');
  String get hourUnit => _t('sa', 'h');

  /// "45 dk" / "2 sa" / "2 sa 30 dk"; English "45 min" / "2 h" / "2 h 30 min".
  String minutesText(int minutes) {
    if (minutes < 60) return '$minutes $minuteUnit';
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return m == 0 ? '$h $hourUnit' : '$h $hourUnit $m $minuteUnit';
  }

  /// Compact form for chart labels: "45 dk", "2 sa", "2,5 sa".
  String minutesCompact(int minutes) {
    if (minutes < 60) return '$minutes $minuteUnit';
    final h = minutes / 60;
    if (minutes % 60 == 0) return '${h.round()} $hourUnit';
    final text = h.toStringAsFixed(1);
    return '${decimalComma ? text.replaceAll('.', ',') : text} $hourUnit';
  }

  // ---------- difficulty / schedule ----------
  String get easy => _t('Kolay', 'Easy');
  String get medium => _t('Orta', 'Medium');
  String get hard => _t('Zor', 'Hard');
  String get once => _t('Tek sefer', 'One-off');
  String get daily => _t('Her gün', 'Every day');
  String get weekly => _t('Haftalık', 'Weekly');
  String get reminderNone => _t('Yok', 'None');
  String get reminderNotify => _t('Bildirim', 'Notification');
  String get reminderAlarm => _t('Alarm', 'Alarm');

  // ---------- messages from the app state ----------
  String taskDoneMsg(String title, double credit) => _t(
      '"$title" tamamlandı: ${_c(credit)} kredi',
      '"$title" done: ${_c(credit)} credits');
  String tasksDoneFromAlarmMsg(int n, double credit) => _t(
      '$n görev alarmdan tamamlandı: ${_c(credit)} kredi',
      '$n tasks completed from alarms: ${_c(credit)} credits');
  String get notificationsOffMsg => _t(
      'Bildirim izni kapalı. Hatırlatma için telefon ayarlarından Minto bildirimlerini aç.',
      'Notifications are off. Turn on Minto notifications in the phone settings to get reminders.');
  String get notificationsDeniedMsg =>
      _t('Bildirim izni verilmedi.', 'Notification permission was not granted.');
  String get noTasksNoReportMsg => _t('Bugün için görev yok; rapor gönderilmedi.',
      'No tasks today, so no report was sent.');
  String get alarmTestMsg => _t(
      'Alarm 5 saniye sonra çalacak. Ekranı kilitleyip ya da sessize alıp deneyebilirsin.',
      'The alarm will ring in 5 seconds. Try locking the screen or switching to silent.');
  String get notificationTestMsg => _t('Bildirim 5 saniye sonra gelecek.',
      'The notification will arrive in 5 seconds.');

  /// "+6" / "−3" / "1,5" with a sign for credits.
  String _c(double v) {
    String plain(double x) {
      final t = x == x.roundToDouble() ? x.round().toString() : x.toStringAsFixed(1);
      return decimalComma ? t.replaceAll('.', ',') : t;
    }

    if (v > 0) return '+${plain(v)}';
    if (v < 0) return '−${plain(-v)}';
    return '0';
  }

  // ---------- backup ----------
  String get notABackup => _t('Bu dosya bir Minto yedeği değil.',
      'This file is not a Minto backup.');
  String get backupTooNew => _t(
      'Yedek, uygulamanın daha yeni bir sürümünden. Önce Minto\'yu güncelle.',
      'This backup comes from a newer version of the app. Update Minto first.');
  String get backupUnreadable => _t('Dosya okunamadı: geçerli bir yedek değil.',
      'Could not read the file: it is not a valid backup.');

  // ---------- pomodoro ----------
  String phaseName(PhaseKind k) => switch (k) {
        PhaseKind.work => _t('Çalışma', 'Focus'),
        PhaseKind.shortBreak => _t('Kısa mola', 'Short break'),
        PhaseKind.longBreak => _t('Uzun mola', 'Long break'),
      };
  String get start => _t('Başlat', 'Start');
  String get pause => _t('Duraklat', 'Pause');
  String get resume => _t('Sürdür', 'Resume');
  String get reset => _t('Sıfırla', 'Reset');
  String get skipPhase => _t('Aşamayı atla', 'Skip phase');
  String get pomoPaused => _t('duraklatıldı', 'paused');
  String pomoCardIdle(int work, int rest) => _t(
      '$work dk çalışma · $rest dk mola', '$work min focus · $rest min break');
  String pomoRound(int n, int of) => _t('$n. tur / $of', 'Round $n of $of');
  String get pomoDurations => _t('Süreler', 'Durations');
  String get pomoRounds => _t('Uzun molaya kadar tur', 'Rounds before long break');
  String get pomoAutoNext => _t('Otomatik devam et', 'Continue automatically');
  String get pomoAutoNextHint => _t('Aşama bitince sıradaki kendiliğinden başlar.',
      'The next phase starts on its own.');
  String get pomoAlertLabel => _t('Süre bitince', 'When time is up');
  String pomoAlert(PomodoroAlert a) => switch (a) {
        PomodoroAlert.alarm => reminderAlarm,
        PomodoroAlert.sound => reminderNotify,
        PomodoroAlert.vibrate => _t('Titreşim', 'Vibrate'),
        PomodoroAlert.silent => _t('Sessiz', 'Silent'),
      };
  String pomoAlertHint(PomodoroAlert a) => switch (a) {
        PomodoroAlert.alarm => _t(
            'Telefon sessizdeyken de çalar; kapatmazsan 1 dakika sürer.',
            'Rings even on silent; stops by itself after 1 minute.'),
        PomodoroAlert.sound => _t('Kısa bir bildirim sesi ve titreşim.',
            'A short notification sound and vibration.'),
        PomodoroAlert.vibrate =>
          _t('Ses yok, yalnızca titreşim.', 'No sound, vibration only.'),
        PomodoroAlert.silent => _t('Yalnızca sessiz bir bildirim.',
            'Just a silent notification.'),
      };
  String get pomoSleepMode => _t('Uyku modu', 'Sleep mode');
  String get pomoShowInSleep =>
      _t('Sayaç ekranda görünsün', 'Keep the timer on screen');
  String get pomoShowInSleepOn => _t(
      'Sayaç sayfası açıkken ekran kapanmaz; 30 saniye sonra kararıp yalnızca sayaç kalır. Kilit ekranında da görünür.',
      'While this page is open the screen stays on; after 30 seconds it goes dark with only the timer. Also shown on the lock screen.');
  String get pomoShowInSleepOff => _t(
      'Ekran her zamanki gibi kapanır, sayaç kilit ekranında görünmez. Süre arka planda işler.',
      'The screen turns off as usual and the timer is hidden on the lock screen. It keeps running in the background.');
  String get sleepNow => _t('Uyku ekranına geç', 'Sleep screen');
  String pomoRunningBody(int index, int count) =>
      _t('Pomodoro · ${index + 1}/$count', 'Pomodoro · ${index + 1}/$count');
  String phaseEnded(PhaseKind k) => _t(
      '${phaseName(k)} bitti', '${phaseName(k)} is over');
  String pomoNext(PhaseKind k, int minutes) => _t(
      'Sırada: ${phaseName(k)} (${minutesText(minutes)})',
      'Next: ${phaseName(k)} (${minutesText(minutes)})');
  String get pomoCycleDone =>
      _t('Pomodoro turu tamamlandı 🎉', 'Pomodoro cycle complete 🎉');
  String get channelPomoTimer => _t('Pomodoro sayacı', 'Pomodoro timer');
  String get channelPomoTimerDesc =>
      _t('Süren sayacı gösterir.', 'Shows the running timer.');
  String channelPomoEnd(PomodoroAlert a) =>
      '${_t('Pomodoro uyarısı', 'Pomodoro alert')} (${pomoAlert(a)})';
  String get channelPomoEndDesc =>
      _t('Bir aşama bitince.', 'When a phase ends.');

  // ---------- habit calendar ----------
  String get habitCalendar => _t('Görev takvimi', 'Task calendar');
  String get noRecurringTasks => _t(
      'Henüz her gün ya da haftalık tekrarlayan bir görevin yok.',
      'You have no daily or weekly repeating tasks yet.');
  String habitSummary(int done, int total) => total == 0
      ? _t('Bu ayda henüz kayıt yok', 'No records this month yet')
      : _t('Bu ay $total günün $done tanesinde yaptın',
          'Done on $done of $total days this month');
  String habitStreak(int n) => _t('Üst üste yapılan: ${daysCount(n)}',
      'Current run: ${daysCount(n)}');

  // ---------- shop: garden and rewards ----------
  String get shopTitle => _t('Kredi mağazası', 'Credit shop');
  String get treeTab => _t('Ağacım', 'My tree');
  String get rewardsTab => _t('Ödüllerim', 'My rewards');
  String get notEnoughCredit => _t('Yeterli kredin yok.', 'Not enough credits.');
  String get treeInfo => _t('Ağaç bilgisi', 'Tree guide');
  String growingNow(String name) =>
      _t('Büyüyen: $name', 'Growing now: $name');
  String treeTotal(int cost, int hours) => _t(
      'Toplam $cost kredi · $hours saat', '$cost credits · $hours h in total');
  String treeInfoRow(int stage, int cost, int hours) => _t(
      '$stage. aşama: $cost kredi · $hours saat',
      'Stage $stage: $cost credits · $hours h');
  String get mysteryTree => _t('Gizemli fidan', 'Mystery sapling');
  String goldenTree(String name) => _t('Altın $name', 'Golden $name');
  String treeStage(int n) => _t('$n. aşama / 5', 'Stage $n of 5');
  String get noTree => _t(
      'Bir tohum dik. Her aşama önce kredi, sonra görev süresi ister. Türü üçüncü aşamada belli olur.',
      'Plant a seed. Each stage takes credits first, then time spent on tasks. You learn its kind at stage three.');
  String plantSeed(int cost) =>
      _t('Tohum dik · $cost kredi', 'Plant a seed · $cost credits');
  String treeWorked(int done, int need) => _t(
      '${minutesText(done)} / ${minutesText(need)} görev',
      '${minutesText(done)} / ${minutesText(need)} of tasks');
  String treeNeeds(int left) => _t(
      'Büyümesi için ${minutesText(left)} daha görev tamamla.',
      'Complete ${minutesText(left)} more of tasks to grow it.');
  String get treeReady => _t('Süre doldu, ağacın büyümeye hazır!',
      'Time is up, your tree is ready to grow!');
  String growTree(int cost) =>
      _t('Büyüt · $cost kredi', 'Grow · $cost credits');
  String get addToForest => _t('Ormana ekle', 'Add to the forest');
  String nextNeeds(int cost, int minutes) => _t(
      'Sonraki aşama: $cost kredi, sonra ${minutesText(minutes)} görev.',
      'Next stage: $cost credits, then ${minutesText(minutes)} of tasks.');
  String get treeThirsty => _t(
      'Yaprakları soldu: dün bir görev kaçtı. Bugün bir görev tamamla.',
      'Its leaves are fading: a task was missed yesterday. Finish one today.');
  String forestTitle(int n) => _t('Ormanım ($n)', 'My forest ($n)');
  String get forestEmpty => _t('Yetiştirdiğin ağaçlar burada birikecek.',
      'The trees you grow will collect here.');
  String treeAddedMsg(String name) =>
      _t('$name ormanına eklendi 🎉', '$name joined your forest 🎉');
  String treeDates(String from, String to) =>
      _t('Dikildi: $from\nYetişti: $to', 'Planted: $from\nGrown: $to');
  String get rewardsEmpty => _t(
      'Kendine ödül belirle: "1 bölüm dizi", "sevdiğin bir tatlı", "1 saat oyun"… Kredin yetince al ve keyfini çıkar.',
      'Set your own rewards: "one episode", "a favourite dessert", "an hour of games"… Buy them when you have the credits and enjoy.');
  String get addReward => _t('Ödül ekle', 'Add a reward');
  String get editReward => _t('Ödülü düzenle', 'Edit reward');
  String get rewardName => _t('Ödül', 'Reward');
  String get rewardNameHint => _t('1 bölüm dizi', 'One episode');
  String get rewardPrice => _t('Fiyatı (kredi)', 'Price (credits)');
  String rewardMissing(int price, double missing) => _t(
      '${creditsChip(price.toDouble())} · ${_p(missing)} kredi daha lazım',
      '${creditsChip(price.toDouble())} · ${_p(missing)} more needed');
  String get buy => _t('Al', 'Buy');
  String buyRewardConfirm(int price) => _t(
      '$price kredi harcanacak.', 'This will spend $price credits.');
  String rewardBought(String title) =>
      _t('"$title" senin. Keyfini çıkar! 🎉', '"$title" is yours. Enjoy! 🎉');
  String get purchaseHistory => _t('Aldıklarım', 'Bought');
  String get undo => _t('Geri al', 'Undo');
  String deleteRewardConfirm(String title) =>
      _t('"$title" ödülü silinsin mi?', 'Delete the reward "$title"?');

  // ---------- failed ----------
  String get reopenFailed => _t('Yeniden aç (ceza geri verilir)',
      'Reopen (the penalty is returned)');
  String get markFailed => _t('Başarısız', 'Failed');
  String get failedHeader => _t('Başarısız', 'Failed');
  String failedOn(String date) =>
      _t('Başarısız sayıldı: $date', 'Marked as failed on $date');
  String failTaskMsg(String title, double penalty) => _t(
      '"$title" başarısız sayılıp kapatılacak ve ${_p(penalty)} kredi düşecek. İstersen sonra yeniden açabilirsin.',
      '"$title" will be closed as failed and ${_p(penalty)} credits will be taken. You can reopen it later.');
  String reportFailedLine(int count, String names) =>
      _t('Başarısız ($count): $names', 'Failed ($count): $names');

  // ---------- helpers ----------
  String _p(double x) {
    final t = x == x.roundToDouble() ? x.round().toString() : x.toStringAsFixed(1);
    return decimalComma ? t.replaceAll('.', ',') : t;
  }

  String _n(int n, String one, String many) => n == 1 ? one : many;

  String tasksCount(int n) => _t('$n görev', '$n ${_n(n, 'task', 'tasks')}');
  String stepsCount(int n) => _t('$n adım', '$n ${_n(n, 'step', 'steps')}');
  String missedCount(int n) => _t('$n kaçırıldı', '$n missed');
  String workedShort(String m) => _t('$m çalışma', '$m worked');
  String daysCount(int n) => _t('$n gün', '$n ${_n(n, 'day', 'days')}');
  String percent(int v) => _t('%$v', '$v%');
  String andMore(int n) => _t('ve $n tane daha', 'and $n more');

  // ---------- navigation ----------
  String get navToday => _t('Bugün', 'Today');
  String get navLongTerm => _t('Uzun Süreli', 'Long-term');
  String get navJournal => _t('Günlük', 'Journal');
  String get navReports => _t('Raporlar', 'Reports');
  String get navSettings => _t('Ayarlar', 'Settings');

  // ---------- today page ----------
  String get pickDay => _t('Gün seç', 'Pick a day');
  String get previousDay => _t('Önceki gün', 'Previous day');
  String get nextDay => _t('Sonraki gün', 'Next day');
  String creditsChip(double v) => _t('${_p(v)} kredi', '${_p(v)} credits');
  String addFor(String day) => _t('$day için ekle', 'Add for $day');
  String quickAddHint(String difficulty, String minutes) =>
      _t('Hızlı ekle ($difficulty, $minutes)', 'Quick add ($difficulty, $minutes)');
  String get completed => _t('Tamamlanan', 'Completed');
  String get duration => _t('Süre', 'Time');
  String get earnedToday => _t('Bugün kazanılan', 'Earned today');
  String get streak => _t('Seri', 'Streak');
  String get noTasksToday => _t('Bugün için görev yok', 'No tasks for today');
  String get noTasksTodayHint => _t(
      'Aşağıya yazıp hızlıca ekle ya da ayar simgesiyle zorluk, süre, saat ve tekrar belirle. Üstteki oklarla yarını ve geçmiş günleri görebilirsin.',
      'Type below to add a task quickly, or use the sliders icon to set difficulty, time, hour and repeat. The arrows at the top show tomorrow and past days.');
  String get toDo => _t('Yapılacaklar', 'To do');
  String get completedHeader => _t('Tamamlananlar', 'Completed');
  String get planned => _t('Planlanan', 'Planned');
  String get earnable => _t('Kazanılabilir', 'Can earn');
  String get ifNotDone => _t('Yapılmazsa', 'If not done');
  String get noTasksThatDay => _t('Bu gün için görev yok', 'No tasks for this day');
  String get noTasksThatDayHint => _t(
      'Aşağıdan yazıp bu güne görev ekleyebilirsin. Her gün ya da haftalık tekrarlayan görevler de burada görünür.',
      'Type below to add a task for this day. Daily and weekly repeating tasks show up here too.');
  String get plannedHeader => _t('Planlananlar', 'Planned');
  String get doneLabel => _t('Yapılan', 'Done');
  String get timeWorked => _t('Çalışılan süre', 'Time worked');
  String get netThatDay => _t('O gün net kredi', 'Net credit that day');
  String get missedLabel => _t('Kaçırılan', 'Missed');
  String get noRecordsThatDay => _t('Bu gün için kayıt yok', 'No records for this day');
  String get noRecordsThatDayHint => _t(
      'O gün yapılan görev, uzun görev adımı ya da günlük notu yok.',
      'No tasks, long-task steps or journal notes that day.');
  String get doneHeader => _t('Yapılanlar', 'Done');
  String get notDoneHeader => _t('Yapılmayanlar', 'Not done');
  String get unmarkedHeader => _t('İşaretlenmemiş', 'Not marked');
  String get longTaskSteps => _t('Uzun görev adımları', 'Long-task steps');
  String get journalNotes => _t('Günlük notları', 'Journal notes');
  String get postponed => _t('Ertelendi', 'Postponed');
  String get detailedAdd => _t('Detaylı ekle', 'Add with details');
  String get add => _t('Ekle', 'Add');
  String get create => _t('Oluştur', 'Create');
  String get edit => _t('Düzenle', 'Edit');
  String get complete => _t('Tamamla', 'Complete');
  String get finish => _t('Bitir', 'Finish');
  String get remove => _t('Kısıtlamayı kaldır', 'Lift limit');
  String get allow => _t('İzin ver', 'Allow');

  // ---------- task form ----------
  String get taskTime => _t('Görev saati', 'Task time');
  String get errTitleEmpty => _t('Görev adı boş olamaz.', 'The task name cannot be empty.');
  String get errStepEmpty => _t('Adım adı boş olamaz.', 'The step name cannot be empty.');
  String get errMinutesRange => _t('Süre 0 ile 1440 dakika arasında olmalı.',
      'Time must be between 0 and 1440 minutes.');
  String get errPickDay => _t('En az bir gün seç.', 'Pick at least one day.');
  String get editTask => _t('Görevi düzenle', 'Edit task');
  String get newTask => _t('Yeni görev', 'New task');
  String get taskLabel => _t('Görev', 'Task');
  String get taskHint => _t('örn. Telefonu güncelle', 'e.g. Update the phone');
  String get difficulty => _t('Zorluk', 'Difficulty');
  String get estimatedTime => _t('Tahmini süre', 'Estimated time');
  String get repeat => _t('Tekrar', 'Repeat');
  String get pickDate => _t('Tarih seç', 'Pick a date');
  String get timeAndReminder => _t('Saat ve hatırlatma', 'Time and reminder');
  String get addTime => _t('Saat ekle', 'Add time');
  String get removeTime => _t('Saati kaldır', 'Remove time');
  String get reminderNoneHint =>
      _t('Sadece listede saati görünür.', 'The time only shows in the list.');
  String get reminderNotifyHint =>
      _t('Saat gelince bildirim gelir.', 'You get a notification at that time.');
  String get reminderAlarmHint => _t(
      'Saat gelince telefon kapatana kadar alarm gibi çalar.',
      'At that time the phone rings like an alarm until you dismiss it.');
  String creditBanner(double credit, double penalty) => penalty == 0
      ? _t('Kredi: ${_p(credit)}', 'Credits: ${_p(credit)}')
      : _t('Kredi: ${_p(credit)}  ·  yapılmazsa −${_p(penalty)}',
          'Credits: ${_p(credit)}  ·  −${_p(penalty)} if not done');
  String get zeroCreditHint => _t(
      '0 dakika = 0 kredi. Görevi kendine bir hatırlatıcı gibi kullanabilirsin.',
      '0 minutes = 0 credits. Use the task as a plain reminder for yourself.');
  String get deleteTaskTitle => _t('Görev silinsin mi?', 'Delete this task?');
  String deleteRecurringMsg(String title) => _t(
      '"$title" bugünden itibaren listeden kalkar. Geçmiş günlerin kayıtları korunur.',
      '"$title" is removed from today on. Records of past days are kept.');
  String deleteTaskMsg(String title) => _t(
      '"$title" silinecek. Bugün kazandığın kredi geri alınır.',
      '"$title" will be deleted. Credit earned from it today is taken back.');
  String get minutesLabel => _t('Dakika', 'Minutes');
  String get actualMinutesQuestion =>
      _t('Gerçekte kaç dakika sürdü?', 'How many minutes did it really take?');
  String daysLeft(int n) => _t('$n gün kaldı', '$n days left');
  String get lastDayTomorrow => _t('Yarın son gün', 'Last day is tomorrow');
  String get lastDayToday => _t('Bugün son gün', 'Last day is today');
  String daysLate(int n) => _t('$n gün gecikti', '$n ${_n(n, 'day', 'days')} late');
  String creditOnly(double credit) => _t('Kredi: ${_p(credit)}', 'Credits: ${_p(credit)}');

  // ---------- long-term tasks ----------
  String get longTermTitle => _t('Uzun Süreli', 'Long-term');
  String get newItem => _t('Yeni', 'New');
  String get noLongTasks => _t('Uzun süreli görev yok', 'No long-term tasks');
  String get noLongTasksHint => _t(
      'Bitiş tarihi olan büyük işleri (örn. "Kitabı bitir") ekle, adımlara böl. Her adım kredi kazandırır, bitirince bonus alırsın.',
      'Add big jobs with a deadline (e.g. "Finish the book") and split them into steps. Each step earns credit, and finishing earns a bonus.');
  String longTaskProgress(int done, int total, double earned) => _t(
      '$done/$total adım  ·  ${_c(earned)} kredi kazanıldı',
      '$done/$total steps  ·  ${_c(earned)} credits earned');
  String get deleteLongTaskTitle => _t('Uzun görev silinsin mi?', 'Delete this long-term task?');
  String deleteLongTaskMsg(String title) => _t(
      '"$title" ve adımları silinecek. Şimdiye kadar kazandığın krediler korunur.',
      '"$title" and its steps will be deleted. Credits you already earned are kept.');
  String completedOn(String date) => _t('Tamamlandı: $date', 'Completed: $date');
  String dueOn(String date, String left) => _t('Bitiş: $date · $left', 'Due: $date · $left');
  String longTaskStats(double total, double bonus, double late, double earned) => _t(
      'Adımlar toplamı ${_p(total)} kredi  ·  bitirme bonusu +${_p(bonus)}\nSüre geçerse her gün −${_p(late)}  ·  şu ana kadar ${_c(earned)}',
      'Steps total ${_p(total)} credits  ·  finishing bonus +${_p(bonus)}\nAfter the deadline −${_p(late)} per day  ·  so far ${_c(earned)}');
  String get reopen => _t('Yeniden aç (bonus geri alınır)', 'Reopen (the bonus is taken back)');
  String get finishTaskTitle => _t('Görevi bitir?', 'Finish the task?');
  String finishTaskMsg(int left, double bonus) => _t(
      '$left adım hâlâ yapılmadı. Yine de bitirip +${_p(bonus)} bonus alınsın mı?',
      '$left ${_n(left, 'step is', 'steps are')} still not done. Finish anyway and take the +${_p(bonus)} bonus?');
  String finishTask(double bonus) => _t('Görevi bitir  (+${_p(bonus)})', 'Finish task  (+${_p(bonus)})');
  String get steps => _t('Adımlar', 'Steps');
  String get noSteps => _t('Henüz adım yok. Aşağıdan ekle (örn. "Bölüm 1").',
      'No steps yet. Add some below (e.g. "Chapter 1").');
  String get addStep => _t('Adım ekle', 'Add a step');
  String get deleteStepTitle => _t('Adım silinsin mi?', 'Delete this step?');
  String deleteStepDoneMsg(String title, double credit) => _t(
      '"$title" silinecek ve kazandırdığı ${_p(credit)} kredi geri alınacak.',
      '"$title" will be deleted and the ${_p(credit)} credits it earned are taken back.');
  String deleteStepMsg(String title) => _t('"$title" silinecek.', '"$title" will be deleted.');
  String get deadline => _t('Bitiş tarihi', 'Deadline');
  String get newLongTask => _t('Yeni uzun görev', 'New long-term task');
  String get editLongTask => _t('Uzun görevi düzenle', 'Edit long-term task');
  String get longTaskHint => _t('örn. Kitabı bitir', 'e.g. Finish the book');
  String get noteOptional => _t('Not (isteğe bağlı)', 'Note (optional)');
  String get oneWeek => _t('1 hafta', '1 week');
  String get twoWeeks => _t('2 hafta', '2 weeks');
  String get oneMonth => _t('1 ay', '1 month');
  String get threeMonths => _t('3 ay', '3 months');
  String get longTaskFormBanner => _t(
      'Adımları sonra ekleyeceksin. Her adım kendi kredisini verir, bitirince %25 bonus alırsın.',
      'You will add the steps next. Each step gives its own credit, and finishing gives a 25% bonus.');
  String get newStep => _t('Yeni adım', 'New step');
  String get editStep => _t('Adımı düzenle', 'Edit step');
  String get stepLabel => _t('Adım', 'Step');
  String get stepHint => _t('örn. Bölüm 1', 'e.g. Chapter 1');

  // ---------- journal ----------
  String get journalTitle => _t('Günlük', 'Journal');
  String get searchNotes => _t('Notlarda ara…', 'Search notes…');
  String get search => _t('Ara', 'Search');
  String get closeSearch => _t('Aramayı kapat', 'Close search');
  String get noNotes => _t('Henüz not yok', 'No notes yet');
  String get noResults => _t('Sonuç bulunamadı', 'No results');
  String get noNotesHint => _t(
      'Görev olmayan şeyleri buraya kısa kısa yaz.\nörn. "Tekrar eden kombinasyon formülü öğrenildi #matematik"',
      'Jot down things that are not tasks.\ne.g. "Learned the combination formula #math"');
  String get journalInputHint =>
      _t('Bugün ne oldu, ne öğrendin? (#etiket)', 'What happened, what did you learn? (#tag)');
  String get deleteNoteTitle => _t('Not silinsin mi?', 'Delete this note?');
  String get deleteNoteMsg =>
      _t('Bu not kalıcı olarak silinecek.', 'This note will be deleted for good.');

  // ---------- reports ----------
  String get reportsTitle => _t('Raporlar', 'Reports');
  String get modeDay => _t('Gün', 'Day');
  String get modeWeek => _t('Hafta', 'Week');
  String get modeMonth => _t('Ay', 'Month');
  String get thisWeek => _t('Bu hafta', 'This week');
  String get lastWeek => _t('Geçen hafta', 'Last week');
  String get thisMonth => _t('Bu ay', 'This month');
  String get previousPeriod => _t('Önceki', 'Previous');
  String get nextPeriod => _t('Sonraki', 'Next');
  String get workedTime => _t('Çalışılan süre', 'Time worked');
  String ofPlanned(String planned) => _t('Planlanan: $planned', 'Planned: $planned');
  String get doneTasks => _t('Yapılan görev', 'Tasks done');
  String get missedStat => _t('Kaçırılan', 'Missed');
  String get completionRate => _t('Tamamlama', 'Completion');
  String get longTaskStepsStat => _t('Uzun görev adımı', 'Long-task steps');
  String get creditStat => _t('Kredi', 'Credits');
  String get netStat => _t('Net', 'Net');
  String dayNotClosed(int n) => _t(
      '$n görev açık; gün bitince yapılmayanlardan kredi düşer.',
      '$n still open; unfinished tasks lose credit when the day ends.');
  String get byDifficulty => _t('Zorluğa göre', 'By difficulty');
  String get openInToday => _t('Bugün sekmesinde aç', 'Open in the Today tab');
  String sameAsPrevious(bool month) => _t(
      'Önceki ${month ? 'ayla' : 'haftayla'} aynı',
      'Same as last ${month ? 'month' : 'week'}');
  String vsPrevious(String time, bool more, bool month) => _t(
      'Önceki ${month ? 'aydan' : 'haftadan'} $time ${more ? 'fazla' : 'az'}',
      '$time ${more ? 'more' : 'less'} than last ${month ? 'month' : 'week'}');
  String averagePerActiveDay(String avg, int days) => _t(
      'Çalışılan $days günde ortalama $avg',
      'Average $avg over $days active ${_n(days, 'day', 'days')}');
  String get dailyWorkChart => _t('Günlük çalışma süresi', 'Time worked per day');
  String get tapADay =>
      _t('Bir güne dokun, ayrıntısı burada görünsün.', 'Tap a day to see its details here.');
  String get dayReport => _t('Gün raporu', 'Day report');
  String get daysHeader => _t('Günler', 'Days');
  String get todayParen => _t('(bugün)', '(today)');
  String get noRecords => _t('Kayıt yok', 'No records');
  String get reportsFootnote => _t(
      'Süreler, tamamlarken girdiğin gerçek süreyi (girmediysen tahmini süreyi) toplar. Bugünün yapılmamış görevleri gün bitince sayılır.',
      'Time adds up the real time you entered when completing (or the estimate if you did not). Today\'s unfinished tasks count once the day ends.');

  // ---------- settings ----------
  String get language => _t('Dil', 'Language');
  String get languageSystem => _t('Telefon', 'System');
  String get quickAddDefaults => _t('Hızlı ekleme varsayılanları', 'Quick-add defaults');
  String get quickAddDefaultsHint => _t(
      'Sadece başlık yazıp eklediğin görev ve adımlar bu değerleri alır.',
      'Tasks and steps you add with just a title get these values.');
  String defaultCredit(double v) =>
      _t('Varsayılan görev kredisi: ${_p(v)}', 'Default task credit: ${_p(v)}');
  String get remindersTitle => _t('Hatırlatmalar', 'Reminders');
  String get remindersHelp => _t(
      'Göreve saat ekleyip "Bildirim" ya da "Alarm" seçersen o saatte telefonun kendisi uyarır; uygulama kapalı olsa da çalışır.\nAlarm, saat uygulaması gibi alarm sesinden çalar: telefon sessizdeyken de duyulur, kilit ekranında tam sayfa açılır. "Kapat" deyince susar ve görev bildirim olarak kalır. "Tamamlandı" görevi işaretler.',
      'Add a time to a task and pick "Notification" or "Alarm" and the phone itself alerts you then, even when the app is closed.\nThe alarm rings on the alarm volume like a clock app: it is audible on silent and opens full screen on the lock screen. "Dismiss" silences it and the task stays as a notification. "Done" marks the task.');
  String get testNotification => _t('Bildirimi dene', 'Try a notification');
  String get testAlarm => _t('Alarmı dene', 'Try an alarm');
  String get endOfDayReport => _t('Gün sonu raporu', 'End-of-day report');
  String get endOfDayReportHelp => _t(
      'Seçtiğin saatte günün özetini bildirim olarak gönderir: kaç görev yaptın, ne kadar çalıştın, kalanlar ve düşecek kredi.',
      'At the time you pick, sends a notification summarising the day: tasks done, time worked, what is left and the credit at risk.');
  String get sendReport => _t('Raporu gönder', 'Send the report');
  String get reportTimeHelp => _t('Rapor saati', 'Report time');
  String timeAt(String t) => _t('Saat $t', 'At $t');
  String get showNow => _t('Şimdi göster', 'Show now');
  String get backupTitle => _t('Yedekleme', 'Backup');
  String get backupHelp => _t(
      'Bütün görevler, krediler, uzun görevler ve günlük tek bir dosyaya kaydedilir. Dosyayı Drive\'a ya da bilgisayara koyabilirsin; telefon değişince ya da uygulama silinince geri yüklersin.',
      'All tasks, credits, long-term tasks and journal are saved to a single file. Put it on Drive or your computer and restore it when you change phones or reinstall the app.');
  String get saveBackup => _t('Yedeği kaydet', 'Save backup');
  String get restoreBackup => _t('Yedekten yükle', 'Restore backup');
  String get howCreditsWork => _t('Kredi nasıl hesaplanır?', 'How credits work');
  String get creditExplainer => _t(
      '• Kredi = (süre ÷ 10 dk) × zorluk çarpanı\n   Kolay ×1, Orta ×2, Zor ×3 (0,5\'lik adımlarla)\n• Süreye 0 yazarsan kredi 0 olur: görevi kendi hatırlatıcın gibi kullanabilirsin\n• Örnek: Orta + 30 dk = 6 kredi\n• Gün biterken yapılmamış görev: kredisinin yarısı düşer\n• Yapılmamış tek seferlik görev ertesi güne taşınır\n• Uzun görev: her adım kendi kredisini verir, bitirince adımların\n   %25\'i kadar bonus; süre geçerse her gün %5 ceza\n• Göreve uzun basarak gerçek süresini girip tamamlayabilirsin',
      '• Credits = (minutes ÷ 10) × difficulty multiplier\n   Easy ×1, Medium ×2, Hard ×3 (in steps of 0.5)\n• Enter 0 minutes and the task is worth 0 credits: use it as a plain reminder\n• Example: Medium + 30 min = 6 credits\n• A task left undone at day end loses half its credit\n• An unfinished one-off task moves to the next day\n• Long-term task: each step gives its own credit, and finishing gives\n   a bonus of 25% of the steps; past the deadline it costs 5% per day\n• Long-press a task to enter the real time and complete it');
  String get aboutText => _t(
      'Veriler sadece bu telefonda. Sunucu ve internet kullanılmaz. Telefon değiştirirken "Yedeği kaydet" ile taşıyabilirsin.',
      'Your data stays on this phone. No server, no internet. Use "Save backup" to move it to a new phone.');
  String backupSaved(String name) => _t('Yedek kaydedildi: $name', 'Backup saved: $name');
  String backupSaveFailed(String e) =>
      _t('Yedek kaydedilemedi: $e', 'Could not save the backup: $e');
  String get restoreTitle => _t('Yedekten yüklensin mi?', 'Restore from a backup?');
  String get restoreMsg => _t(
      'Seçeceğin yedek, telefondaki bütün Minto verisinin yerine geçer. Şu anki veriler silinir. İstersen önce "Yedeği kaydet" ile şimdikini sakla.',
      'The backup you pick replaces all Minto data on this phone. Current data is deleted. If you like, save the current data first with "Save backup".');
  String get chooseFile => _t('Dosya seç', 'Choose file');
  String backupLoaded(double balance, int tasks) => _t(
      'Yedek yüklendi: ${_p(balance)} kredi, bugün $tasks görev.',
      'Backup restored: ${_p(balance)} credits, $tasks ${_n(tasks, 'task', 'tasks')} today.');
  String backupLoadFailed(String e) =>
      _t('Yedek yüklenemedi: $e', 'Could not restore the backup: $e');
  String get alarmVolumeOff => _t(
      'Telefonun alarm sesi kapalı (0). Ses tuşlarıyla ya da telefon ayarlarından alarm sesini aç.',
      'The phone\'s alarm volume is off (0). Turn it up with the volume keys or in the phone settings.');
  String get fullScreenOff => _t(
      'Kilit ekranında alarm sayfası açılamıyor. "Tam ekran bildirimler" iznini aç.',
      'The alarm screen cannot open on the lock screen. Allow "Full-screen notifications".');
  String get batteryRestricted => _t(
      'Pil kısıtlaması açık: telefon Minto\'yu kapatırsa alarm çalmayabilir.',
      'Battery restriction is on: the phone may stop Minto and the alarm might not ring.');
  String get alarmReady => _t('Alarm hazır: sessizde de çalar, kilit ekranında açılır.',
      'Alarm is ready: it rings on silent and opens on the lock screen.');
  String swipeAwayTip(String tip) =>
      _t('Son kullanılanlardan atınca: $tip', 'When you swipe the app away: $tip');
  String get openSettings => _t('Ayarı aç', 'Open settings');

  // ---------- home shell ----------
  String penaltyNotice(int days, int missed, double penalty, double late) {
    final parts = <String>[
      if (missed > 0)
        _t('$missed görev yapılmadı: −${_p(penalty)}',
            '$missed ${_n(missed, 'task', 'tasks')} not done: −${_p(penalty)}'),
      if (late > 0) _t('gecikme cezası: −${_p(late)}', 'late penalty: −${_p(late)}'),
    ];
    final when = days == 1
        ? _t('Dün', 'Yesterday')
        : _t('Son $days günde', 'In the last $days days');
    return _t('$when ${parts.join(', ')} kredi', '$when ${parts.join(', ')} credits');
  }

  String get alarmsWipedTitle => _t('Telefon alarmları sildi', 'The phone cleared your alarms');
  String alarmsWipedBody(String tip) => _t(
      'Minto kapalıyken telefonun onu zorla durdurdu; Android bu durumda uygulamanın kurduğu alarmları siler. Alarmları şimdi yeniden kurdum.\n\nTekrar olmaması için: $tip',
      'The phone force-stopped Minto while it was closed, and Android deletes the alarms an app has set when that happens. I have set your alarms again.\n\nTo stop this from happening: $tip');

  // ---------- notifications ----------
  String get channelReminders => _t('Görev hatırlatmaları', 'Task reminders');
  String get channelRemindersDesc =>
      _t('Görev saati gelince bildirim gönderir', 'Sends a notification at the task time');
  String get channelReport => _t('Gün sonu raporu', 'End-of-day report');
  String get channelReportDesc => _t('Akşam günün özetini ve kalan görevleri gösterir',
      'Shows the day\'s summary and the remaining tasks in the evening');
  String reminderBody(String time, int minutes, double credit) => _t(
      'Saat $time · ${minutesText(minutes)} · ${_p(credit)} kredi',
      'At $time · ${minutesText(minutes)} · ${_p(credit)} credits');
  String get alarmTestTitle => _t('Minto alarm testi', 'Minto alarm test');
  String get alarmTestBody => _t('Sessizde de çalar. Kapat deyince bildirim olarak kalır.',
      'It rings on silent too. After you dismiss it, it stays as a notification.');
  String get notificationTestTitle => _t('Minto bildirim testi', 'Minto notification test');
  String get notificationTestBody =>
      _t('Görev saatinde bildirim böyle gelir.', 'This is how a task notification looks.');

  /// Texts for the native alarm screen and its notifications.
  Map<String, String> get nativeLabels => {
        'done': done,
        'dismiss': close,
        'hint': _t('Kapat\'a basınca alarm susar, görev bildirimde kalır.',
            'Dismiss stops the alarm; the task stays in your notifications.'),
        'ringName': _t('Çalan alarm', 'Ringing alarm'),
        'ringDesc': _t('Alarm çalarken gösterilir. Sesi uygulama alarm sesinden çalar.',
            'Shown while an alarm is ringing. It plays on the alarm volume.'),
        'afterName': _t('Kapatılan alarmlar', 'Dismissed alarms'),
        'afterDesc': _t('Alarm susunca görev bildirim olarak kalır.',
            'After an alarm stops, the task stays as a notification.'),
        'fallbackName': _t('Alarm (yedek)', 'Alarm (backup)'),
        'fallbackDesc': _t('Alarm servisi başlatılamazsa kullanılır.',
            'Used when the alarm service cannot start.'),
        'missed': _t('Alarm cevapsız kaldı', 'Alarm missed'),
        'dismissed': _t('Alarm kapatıldı', 'Alarm dismissed'),
      };

  /// Brand-specific steps that keep the phone from wiping alarms when the app
  /// is swiped out of the recents list.
  String backgroundTip(String maker) {
    final lock = _t(
        'Ayrıca son kullanılanlarda Minto kartını basılı tutup kilit simgesine basarsan telefon onu kapatmaz.',
        'You can also long-press the Minto card in recents and tap the lock icon so the phone keeps it.');
    switch (maker) {
      case 'xiaomi':
      case 'redmi':
      case 'poco':
        return _t(
            'Xiaomi: Ayarlar › Uygulamalar › Minto içinde "Otomatik başlatma"yı aç ve "Pil tasarrufu"nu "Kısıtlama yok" yap. $lock',
            'Xiaomi: Settings › Apps › Minto: turn on "Autostart" and set "Battery saver" to "No restrictions". $lock');
      case 'oppo':
      case 'realme':
      case 'oneplus':
        return _t(
            'Minto uygulama bilgisi › Pil kullanımı içinde "Otomatik başlatmaya izin ver" ve "Arka planda etkinliğe izin ver"i aç. $lock',
            'In Minto\'s app info › Battery usage, turn on "Allow auto-launch" and "Allow background activity". $lock');
      case 'vivo':
      case 'iqoo':
        return _t(
            'Vivo: Ayarlar › Pil › Arka planda güç tüketimi içinde Minto\'ya izin ver ve "Otomatik başlatma"yı aç. $lock',
            'Vivo: Settings › Battery › Background power consumption: allow Minto and turn on "Autostart". $lock');
      case 'huawei':
      case 'honor':
        return _t(
            'Ayarlar › Pil › Uygulama başlatma içinde Minto\'yu "Elle yönet" yap ve üç seçeneği de aç. $lock',
            'Settings › Battery › App launch: set Minto to "Manage manually" and turn on all three options. $lock');
      case 'samsung':
        return _t(
            'Samsung: Ayarlar › Pil › Arka plan kullanım sınırları içinde Minto "Uyuyan" ya da "Derin uyuyan" listesinde olmasın; "Hiç uyumayan uygulamalar"a ekle.',
            'Samsung: Settings › Battery › Background usage limits: keep Minto out of the "Sleeping" and "Deep sleeping" lists and add it to "Never sleeping apps".');
      default:
        return _t(
            'Bazı telefonlar uygulamayı son kullanılanlardan atınca zorla durdurur ve alarmlarını siler. Telefon ayarlarında Minto için "Otomatik başlatma" ya da "Arka planda çalışma" iznini aç. $lock',
            'Some phones force-stop an app when you swipe it out of recents and delete its alarms. In the phone settings, allow "Autostart" or "Background activity" for Minto. $lock');
    }
  }

  // ---------- end-of-day report notification ----------
  String reportPlannedTitle(int total) =>
      _t('Gün sonu: $total görev planlıydı', 'Day summary: $total tasks planned');
  String get reportPlannedBody => _t(
      'Yaptıklarını Minto\'da işaretle; gün bitince yapılmayanlardan kredi düşer.',
      'Mark what you did in Minto; unfinished tasks lose credit when the day ends.');

  String _titleTail(int minutes, double earned) => [
        if (minutes > 0) minutesText(minutes),
        if (earned != 0) _c(earned),
      ].join(' · ');

  String reportAllDoneTitle(int total, int minutes, double earned) {
    final tail = _titleTail(minutes, earned);
    return _t('Gün tamam: $total/$total görev', 'All done: $total/$total tasks') +
        (tail.isEmpty ? '' : ' · $tail');
  }

  String reportPartialTitle(int done, int total, int minutes, double earned) {
    final tail = _titleTail(minutes, earned);
    return _t('Gün sonu: $done/$total görev', 'Day summary: $done/$total tasks') +
        (tail.isEmpty ? '' : ' · $tail');
  }

  String reportDoneLine(int count, String names) =>
      _t('Yapılan ($count): $names', 'Done ($count): $names');
  String reportLeftLine(int count, String names, double loss) => _t(
      'Kalan ($count): $names — yapılmazsa −${_p(loss)} kredi',
      'Left ($count): $names — −${_p(loss)} credits if not done');
  String get reportNothingYet => _t('Henüz hiçbirini işaretlemedin.',
      'You have not marked anything yet.');
  String reportStepsLine(int n, int minutes) => _t(
      'Uzun görev adımı: $n (${minutesText(minutes)})',
      'Long-task steps: $n (${minutesText(minutes)})');
  String reportNotesLine(int n) =>
      _t('Günlük: $n not', 'Journal: $n ${_n(n, 'note', 'notes')}');

}

/// The active strings. Set with [setLanguage].
Strings S = const Strings('en');

/// Switches the app language ('tr' or 'en') and the date format locale.
void setLanguage(String code) {
  S = Strings(code == 'tr' ? 'tr' : 'en');
  Intl.defaultLocale = S.dateLocale;
}
