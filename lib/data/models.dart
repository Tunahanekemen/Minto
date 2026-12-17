import '../core/credit.dart';
import '../core/dates.dart';
import '../l10n/strings.dart';

enum Recurrence {
  once,
  daily,
  weekly;

  String get label => switch (this) {
        Recurrence.once => S.once,
        Recurrence.daily => S.daily,
        Recurrence.weekly => S.weekly,
      };
}

enum Reminder {
  none,
  notify,
  alarm;

  String get label => switch (this) {
        Reminder.none => S.reminderNone,
        Reminder.notify => S.reminderNotify,
        Reminder.alarm => S.reminderAlarm,
      };
}

const _keep = Object();

class Task {
  Task({
    this.id,
    required this.title,
    required this.difficulty,
    required this.minutes,
    required this.recurrence,
    required this.date,
    this.weekdays = const {},
    this.originalDate,
    this.endDate,
    this.time,
    this.reminder = Reminder.none,
    String? createdAt,
  }) : createdAt = createdAt ?? DateTime.now().toIso8601String();

  /// Görevin saati, `HH:mm` (isteğe bağlı).
  final String? time;

  /// Saat geldiğinde bildirim mi, çalan alarm mı?
  final Reminder reminder;

  bool get hasReminder => time != null && reminder != Reminder.none;

  final int? id;
  final String title;
  final Difficulty difficulty;
  final int minutes;
  final Recurrence recurrence;

  /// Tek seferlik görevde planlandığı gün, tekrarlayanda başlangıç günü.
  final String date;

  /// Haftalık görevlerde aktif günler (1 = Pazartesi ... 7 = Pazar).
  final Set<int> weekdays;

  /// Tek seferlik görev ertelendiyse ilk planlandığı gün.
  final String? originalDate;

  /// Silinen görevin son aktif günü (geçmiş kayıtlar korunur).
  final String? endDate;
  final String createdAt;

  double get credit => calcCredit(difficulty, minutes);
  bool get isCarriedOver => originalDate != null && originalDate != date;

  bool occursOn(String day) {
    if (endDate != null && day.compareTo(endDate!) > 0) return false;
    switch (recurrence) {
      case Recurrence.once:
        return date == day;
      case Recurrence.daily:
        return date.compareTo(day) <= 0;
      case Recurrence.weekly:
        return date.compareTo(day) <= 0 &&
            weekdays.contains(parseDay(day).weekday);
    }
  }

  String get scheduleLabel {
    switch (recurrence) {
      case Recurrence.once:
        return S.once;
      case Recurrence.daily:
        return S.daily;
      case Recurrence.weekly:
        final days = weekdays.toList()..sort();
        return days.map((d) => S.weekdayShort[d - 1]).join(', ');
    }
  }

  Task copyWith({
    String? title,
    Difficulty? difficulty,
    int? minutes,
    Recurrence? recurrence,
    String? date,
    Set<int>? weekdays,
    Object? time = _keep,
    Reminder? reminder,
  }) =>
      Task(
        id: id,
        title: title ?? this.title,
        difficulty: difficulty ?? this.difficulty,
        minutes: minutes ?? this.minutes,
        recurrence: recurrence ?? this.recurrence,
        date: date ?? this.date,
        weekdays: weekdays ?? this.weekdays,
        originalDate: originalDate,
        endDate: endDate,
        time: identical(time, _keep) ? this.time : time as String?,
        reminder: reminder ?? this.reminder,
        createdAt: createdAt,
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'title': title,
        'difficulty': difficulty.index,
        'minutes': minutes,
        'credit': credit,
        'recurrence': recurrence.name,
        'weekdays': (weekdays.toList()..sort()).join(','),
        'date': date,
        'original_date': originalDate,
        'end_date': endDate,
        'time': time,
        'reminder': reminder.name,
        'created_at': createdAt,
      };

  factory Task.fromMap(Map<String, Object?> m) {
    final wd = (m['weekdays'] as String?) ?? '';
    return Task(
      id: m['id'] as int,
      title: m['title'] as String,
      difficulty: Difficulty.values[m['difficulty'] as int],
      minutes: m['minutes'] as int,
      recurrence: Recurrence.values.byName(m['recurrence'] as String),
      weekdays: wd.isEmpty ? {} : wd.split(',').map(int.parse).toSet(),
      date: m['date'] as String,
      originalDate: m['original_date'] as String?,
      endDate: m['end_date'] as String?,
      time: m['time'] as String?,
      reminder: Reminder.values.byName((m['reminder'] as String?) ?? 'none'),
      createdAt: m['created_at'] as String,
    );
  }
}

// ---------- Uzun süreli görevler ----------

class LongTask {
  LongTask({
    this.id,
    required this.title,
    this.note = '',
    required this.deadline,
    required this.createdDate,
    this.completedDate,
    this.failedDate,
  });

  final int? id;
  final String title;
  final String note;
  final String deadline;
  final String createdDate;
  final String? completedDate;

  /// Başarısız sayılıp kapatıldığı gün.
  final String? failedDate;

  bool get isCompleted => completedDate != null;
  bool get isFailed => failedDate != null;
  bool get isClosed => isCompleted || isFailed;

  LongTask copyWith({String? title, String? note, String? deadline}) => LongTask(
        id: id,
        title: title ?? this.title,
        note: note ?? this.note,
        deadline: deadline ?? this.deadline,
        createdDate: createdDate,
        completedDate: completedDate,
        failedDate: failedDate,
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'title': title,
        'note': note,
        'deadline': deadline,
        'created_date': createdDate,
        'completed_date': completedDate,
        'failed_date': failedDate,
      };

  factory LongTask.fromMap(Map<String, Object?> m) => LongTask(
        id: m['id'] as int,
        title: m['title'] as String,
        note: m['note'] as String,
        deadline: m['deadline'] as String,
        createdDate: m['created_date'] as String,
        completedDate: m['completed_date'] as String?,
        failedDate: m['failed_date'] as String?,
      );
}

class Milestone {
  Milestone({
    this.id,
    required this.longTaskId,
    required this.title,
    required this.difficulty,
    required this.minutes,
    this.sort = 0,
    this.doneDate,
    this.doneMinutes,
    this.failedDate,
  });

  final int? id;
  final int longTaskId;
  final String title;
  final Difficulty difficulty;
  final int minutes;
  final int sort;
  final String? doneDate;
  final int? doneMinutes;

  final String? failedDate;

  bool get isDone => doneDate != null;
  bool get isFailed => failedDate != null;
  double get credit => calcCredit(difficulty, minutes);

  Milestone copyWith({String? title, Difficulty? difficulty, int? minutes}) =>
      Milestone(
        id: id,
        longTaskId: longTaskId,
        title: title ?? this.title,
        difficulty: difficulty ?? this.difficulty,
        minutes: minutes ?? this.minutes,
        sort: sort,
        doneDate: doneDate,
        doneMinutes: doneMinutes,
        failedDate: failedDate,
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'long_task_id': longTaskId,
        'title': title,
        'difficulty': difficulty.index,
        'minutes': minutes,
        'sort': sort,
        'done_date': doneDate,
        'done_minutes': doneMinutes,
        'failed_date': failedDate,
      };

  factory Milestone.fromMap(Map<String, Object?> m) => Milestone(
        id: m['id'] as int,
        longTaskId: m['long_task_id'] as int,
        title: m['title'] as String,
        difficulty: Difficulty.values[m['difficulty'] as int],
        minutes: m['minutes'] as int,
        sort: m['sort'] as int,
        doneDate: m['done_date'] as String?,
        doneMinutes: m['done_minutes'] as int?,
        failedDate: m['failed_date'] as String?,
      );
}

/// Uzun süreli görev + adımları + kazandırdığı kredi.
class LongTaskView {
  LongTaskView(this.task, this.milestones, this.earned);
  final LongTask task;
  final List<Milestone> milestones;

  /// Bu görevden şimdiye kadar net kazanılan kredi (cezalar dahil).
  final double earned;

  int get doneCount => milestones.where((m) => m.isDone).length;
  double get totalCredit => milestones.fold(0.0, (s, m) => s + m.credit);
  double get bonus => longTaskBonus(totalCredit);
  double get latePenalty => longTaskLatePenalty(totalCredit);
  /// Görevden şimdi vazgeçilirse düşülecek kredi.
  double get failPenalty => longTaskFailPenalty(milestones
      .where((m) => !m.isDone && !m.isFailed)
      .fold(0.0, (s, m) => s + m.credit));
  double get progress =>
      milestones.isEmpty ? (task.isCompleted ? 1 : 0) : doneCount / milestones.length;
}

// ---------- Günlük ----------

class JournalEntry {
  JournalEntry({
    this.id,
    required this.date,
    required this.text,
    required this.createdAt,
  });

  final int? id;
  final String date;
  final String text;
  final String createdAt;

  static final tagPattern = RegExp(r'#[\wçğıöşüÇĞİÖŞÜ]+');
  List<String> get tags =>
      tagPattern.allMatches(text).map((m) => m.group(0)!).toList();

  /// Tags compared without regard to case (so #Spor and #spor are one tag).
  /// Turkish dotted/dotless i are folded together as well.
  static String tagKey(String tag) => tag
      .replaceAll('İ', 'i')
      .replaceAll('I', 'i')
      .replaceAll('ı', 'i')
      .toLowerCase();

  /// This entry's tags, one per distinct [tagKey], in order of appearance.
  List<String> get uniqueTags {
    final seen = <String>{};
    return [
      for (final t in tags)
        if (seen.add(tagKey(t))) t
    ];
  }

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'date': date,
        'text': text,
        'created_at': createdAt,
      };

  factory JournalEntry.fromMap(Map<String, Object?> m) => JournalEntry(
        id: m['id'] as int,
        date: m['date'] as String,
        text: m['text'] as String,
        createdAt: m['created_at'] as String,
      );
}

enum CompletionStatus { done, missed }

class Completion {
  Completion({
    required this.id,
    required this.taskId,
    required this.date,
    required this.status,
    required this.creditDelta,
    required this.minutes,
  });

  final int id;
  final int taskId;
  final String date;
  final CompletionStatus status;
  final double creditDelta;

  /// Tamamlananda harcanan (gerçek ya da tahmini) süre.
  final int minutes;

  factory Completion.fromMap(Map<String, Object?> m) => Completion(
        id: m['id'] as int,
        taskId: m['task_id'] as int,
        date: m['date'] as String,
        status: CompletionStatus.values.byName(m['status'] as String),
        creditDelta: asCredit(m['credit_delta']),
        minutes: m['minutes'] as int,
      );
}

class DayItem {
  DayItem(this.task, this.completion);
  final Task task;
  final Completion? completion;
  bool get isDone => completion?.status == CompletionStatus.done;
  bool get isFailed => completion?.status == CompletionStatus.missed;
  bool get isOpen => completion == null;
}

class CloseResult {
  const CloseResult(
      {this.days = 0, this.missed = 0, this.penalty = 0.0, this.latePenalty = 0.0});
  final int days;
  final int missed;
  final double penalty;

  /// Süresi geçmiş uzun görevler için düşülen kredi.
  final double latePenalty;

  bool get hasPenalty => penalty > 0 || latePenalty > 0;
}

/// Uzun görevde bir gün tamamlanan adım (gün görünümü için).
class DoneStep {
  DoneStep({
    required this.title,
    required this.longTaskTitle,
    required this.minutes,
    required this.credit,
  });
  final String title;
  final String longTaskTitle;
  final int minutes;
  final double credit;
}

/// Bir günün rapor özeti.
class DayStat {
  DayStat(
    this.day, {
    this.doneCount = 0,
    this.doneMinutes = 0,
    this.missedCount = 0,
    this.missedMinutes = 0,
    this.stepCount = 0,
    this.stepMinutes = 0,
    this.earned = 0.0,
    this.lost = 0.0,
  });

  final String day;
  final int doneCount;
  final int doneMinutes;
  final int missedCount;
  final int missedMinutes;

  /// Uzun görevlerde tamamlanan adımlar.
  final int stepCount;
  final int stepMinutes;

  /// O gün kazanılan (pozitif) ve kaybedilen (negatif) kredi.
  final double earned;
  final double lost;

  double get net => earned + lost;
  int get workedMinutes => doneMinutes + stepMinutes;
  bool get isEmpty =>
      doneCount == 0 && missedCount == 0 && stepCount == 0 && earned == 0 && lost == 0;
}
