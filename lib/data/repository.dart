import 'dart:convert';
import 'dart:math';

import 'package:sqflite/sqflite.dart';

import '../core/credit.dart';
import '../core/dates.dart';
import '../core/pomodoro.dart';
import '../core/rewards.dart';
import '../core/tree.dart';
import '../l10n/strings.dart';
import 'database.dart' show dbVersion, refundGarden;
import 'models.dart';

/// Harcamak için yeterli kredi yok.
class NotEnoughCredit implements Exception {
  const NotEnoughCredit();
}

class Repo {
  Repo(this.db, {DateTime Function()? clock}) : clock = clock ?? DateTime.now;

  final Database db;
  final DateTime Function() clock;

  String get today => dayKey(clock());
  String get yesterday => addDaysKey(today, -1);
  String get _now => clock().toIso8601String();

  // ---------- meta ----------

  Future<String?> getMeta(String key, [DatabaseExecutor? ex]) async {
    final rows = await (ex ?? db)
        .query('meta', where: 'key = ?', whereArgs: [key], limit: 1);
    return rows.isEmpty ? null : rows.first['value'] as String;
  }

  Future<void> setMeta(String key, String value, [DatabaseExecutor? ex]) =>
      (ex ?? db).insert('meta', {'key': key, 'value': value},
          conflictAlgorithm: ConflictAlgorithm.replace);

  // ---------- pomodoro ----------

  Future<Map<String, Object?>> _jsonMeta(String key) async {
    final v = await getMeta(key);
    if (v == null) return const {};
    try {
      return Map<String, Object?>.from(jsonDecode(v) as Map);
    } catch (_) {
      return const {};
    }
  }

  Future<PomodoroSettings> pomodoroSettings() async =>
      PomodoroSettings.fromJson(await _jsonMeta('pomo_settings'));

  Future<PomodoroState> pomodoroState() async =>
      PomodoroState.fromJson(await _jsonMeta('pomo_state'));

  Future<void> savePomodoroSettings(PomodoroSettings s) =>
      setMeta('pomo_settings', jsonEncode(s.toJson()));

  Future<void> savePomodoroState(PomodoroState s) =>
      setMeta('pomo_state', jsonEncode(s.toJson()));

  // ---------- görevler ----------

  Future<Task> addTask(Task t) async {
    final id = await db.insert('tasks', t.toMap()..remove('id'));
    return Task.fromMap({...t.toMap(), 'id': id});
  }

  /// Görevi günceller. Bugün tamamlandıysa bugünkü kazancı yeni krediyle eşitler.
  Future<void> updateTask(Task t) async {
    await db.transaction((txn) async {
      await txn.update('tasks', t.toMap(), where: 'id = ?', whereArgs: [t.id]);
      final rows = await txn.query('completions',
          where: 'task_id = ? AND date = ? AND status = ?',
          whereArgs: [t.id, today, CompletionStatus.done.name]);
      if (rows.isNotEmpty && !t.occursOn(today)) {
        // Görev artık bugüne ait değil (örn. yarına taşındı): kazancı geri al.
        await txn.delete('completions',
            where: 'id = ?', whereArgs: [rows.first['id']]);
      } else if (rows.isNotEmpty) {
        final c = Completion.fromMap(rows.first);
        await txn.update('completions', {'credit_delta': t.credit},
            where: 'id = ?', whereArgs: [c.id]);
        await txn.update('ledger', {'delta': t.credit, 'reason': 'Tamamlandı: ${t.title}'},
            where: 'completion_id = ?', whereArgs: [c.id]);
      }
    });
  }

  /// Görevi bugünden itibaren kaldırır. Geçmiş günlerin kayıtları (kazanç ve
  /// cezalar) korunur; hiç geçmişi yoksa tamamen silinir.
  Future<void> deleteTask(Task t) async {
    await db.transaction((txn) async {
      await txn.delete('completions',
          where: 'task_id = ? AND date >= ?', whereArgs: [t.id, today]);
      final left = Sqflite.firstIntValue(await txn.rawQuery(
              'SELECT COUNT(*) FROM completions WHERE task_id = ?', [t.id])) ??
          0;
      if (left == 0) {
        await txn.delete('tasks', where: 'id = ?', whereArgs: [t.id]);
      } else {
        await txn.update('tasks', {'end_date': yesterday},
            where: 'id = ?', whereArgs: [t.id]);
      }
    });
  }

  Future<List<Task>> tasksOn(String day, [DatabaseExecutor? ex]) async {
    final rows = await (ex ?? db).query('tasks',
        where: 'date <= ? AND (end_date IS NULL OR end_date >= ?)',
        whereArgs: [day, day],
        orderBy: 'id');
    return rows.map(Task.fromMap).where((t) => t.occursOn(day)).toList();
  }

  Future<Map<int, Completion>> completionsOn(String day,
      [DatabaseExecutor? ex]) async {
    final rows = await (ex ?? db)
        .query('completions', where: 'date = ?', whereArgs: [day]);
    return {for (final r in rows) r['task_id'] as int: Completion.fromMap(r)};
  }

  Future<List<DayItem>> itemsOn(String day) async {
    final tasks = await tasksOn(day);
    final comps = await completionsOn(day);
    return [for (final t in tasks) DayItem(t, comps[t.id])];
  }

  // ---------- tamamlama ----------

  /// [onDay] verilmezse bugün. Geçmiş gün yalnızca gün henüz kapanmamışsa
  /// anlamlıdır (alarmdan gece basılan "Tamamlandı" sabah işlenirken).
  /// O gün için zaten kayıt (yapıldı/kaçırıldı) varsa bir şey yapmaz.
  Future<void> complete(Task t, {int? minutes, String? onDay}) async {
    final day = onDay ?? today;
    await db.transaction((txn) async {
      final existing = await txn.query('completions',
          where: 'task_id = ? AND date = ?', whereArgs: [t.id, day]);
      if (existing.isNotEmpty) return;
      final cid = await txn.insert('completions', {
        'task_id': t.id,
        'date': day,
        'status': CompletionStatus.done.name,
        'credit_delta': t.credit,
        'minutes': minutes ?? t.minutes,
        'at': _now,
      });
      await txn.insert('ledger', {
        'date': day,
        'delta': t.credit,
        'reason': 'Tamamlandı: ${t.title}',
        'kind': 'task',
        'task_id': t.id,
        'completion_id': cid,
        'at': _now,
      });
    });
  }

  /// Bugünkü görevi gün bitmeden "başarısız" sayar: kaçırılmış gibi ceza
  /// yazılır. Tek seferlik görev ertesi güne taşınmaz.
  Future<void> fail(Task t) async {
    final p = missPenalty(t.credit);
    await db.transaction((txn) async {
      final existing = await txn.query('completions',
          where: 'task_id = ? AND date = ?', whereArgs: [t.id, today]);
      if (existing.isNotEmpty) return;
      final cid = await txn.insert('completions', {
        'task_id': t.id,
        'date': today,
        'status': CompletionStatus.missed.name,
        'credit_delta': -p,
        'minutes': t.minutes,
        'at': _now,
      });
      await txn.insert('ledger', {
        'date': today,
        'delta': -p,
        'reason': 'Başarısız: ${t.title}',
        'kind': 'miss',
        'task_id': t.id,
        'completion_id': cid,
        'at': _now,
      });
    });
  }

  /// Bugünkü işareti (tamamlandı ya da başarısız) geri alır; kredi hareketi
  /// de geri alınır (ledger cascade).
  Future<void> uncomplete(Task t) => db.delete('completions',
      where: 'task_id = ? AND date = ?', whereArgs: [t.id, today]);

  Future<double> balance() async => asCredit(
      (await db.rawQuery('SELECT COALESCE(SUM(delta), 0) AS s FROM ledger'))
          .first['s']);

  // ---------- gün kapanışı ----------

  /// Kapatılmamış geçmiş günleri kapatır: yapılmayan her görev için ceza yazar,
  /// tek seferlik görevleri ertesi güne taşır. Uygulama kaç gün açılmamış
  /// olursa olsun her günü sırayla işler.
  Future<CloseResult> closePastDays() async {
    final todayKey = today;
    final yest = yesterday;
    return db.transaction((txn) async {
      final last = await getMeta('last_closed', txn);
      if (last == null) {
        // İlk açılış: geçmişte kapatılacak bir şey yok.
        await setMeta('last_closed', yest, txn);
        return const CloseResult();
      }
      var day = addDaysKey(last, 1);
      var days = 0, missed = 0;
      var penalty = 0.0, latePenalty = 0.0;
      while (day.compareTo(todayKey) < 0) {
        final tasks = await tasksOn(day, txn);
        final comps = await completionsOn(day, txn);
        for (final t in tasks) {
          if (comps.containsKey(t.id)) continue;
          final p = missPenalty(t.credit);
          final cid = await txn.insert('completions', {
            'task_id': t.id,
            'date': day,
            'status': CompletionStatus.missed.name,
            'credit_delta': -p,
            'minutes': t.minutes,
            'at': _now,
          });
          await txn.insert('ledger', {
            'date': day,
            'delta': -p,
            'reason': 'Kaçırıldı: ${t.title}',
            'kind': 'miss',
            'task_id': t.id,
            'completion_id': cid,
            'at': _now,
          });
          if (t.recurrence == Recurrence.once) {
            await txn.update(
                'tasks',
                {
                  'date': addDaysKey(day, 1),
                  'original_date': t.originalDate ?? t.date,
                },
                where: 'id = ?',
                whereArgs: [t.id]);
          }
          missed++;
          penalty += p;
        }
        // Bitiş tarihi geçmiş ve bitirilmemiş uzun görevler için günlük ceza.
        final overdue = await txn.rawQuery('''
          SELECT lt.id, lt.title FROM long_tasks lt
          WHERE lt.deadline < ? AND lt.created_date <= ?
            AND (lt.completed_date IS NULL OR lt.completed_date > ?)
            AND (lt.failed_date IS NULL OR lt.failed_date > ?)''',
            [day, day, day, day]);
        for (final r in overdue) {
          final ms = await _milestonesOf(r['id'] as int, txn);
          final p = longTaskLatePenalty(ms.fold(0.0, (s, m) => s + m.credit));
          await txn.insert('ledger', {
            'date': day,
            'delta': -p,
            'reason': 'Gecikme: ${r['title']}',
            'kind': 'late',
            'long_task_id': r['id'],
            'at': _now,
          });
          latePenalty += p;
        }
        days++;
        day = addDaysKey(day, 1);
      }
      if (yest.compareTo(last) > 0) await setMeta('last_closed', yest, txn);
      return CloseResult(
          days: days, missed: missed, penalty: penalty, latePenalty: latePenalty);
    });
  }

  // ---------- uzun süreli görevler ----------

  Future<List<Milestone>> _milestonesOf(int longTaskId,
      [DatabaseExecutor? ex]) async {
    final rows = await (ex ?? db).query('milestones',
        where: 'long_task_id = ?', whereArgs: [longTaskId], orderBy: 'sort, id');
    return rows.map(Milestone.fromMap).toList();
  }

  /// Aktif olanlar bitiş tarihine göre, bitenler en yeni önce.
  Future<List<LongTaskView>> longTasks() async {
    final rows = await db.query('long_tasks',
        orderBy: 'COALESCE(completed_date, failed_date) IS NOT NULL, '
            'CASE WHEN COALESCE(completed_date, failed_date) IS NULL '
            'THEN deadline END, '
            'COALESCE(completed_date, failed_date) DESC, id');
    final earnedRows = await db.rawQuery(
        'SELECT long_task_id, SUM(delta) AS s FROM ledger '
        'WHERE long_task_id IS NOT NULL GROUP BY long_task_id');
    final earned = {
      for (final r in earnedRows) r['long_task_id'] as int: asCredit(r['s'])
    };
    final result = <LongTaskView>[];
    for (final r in rows) {
      final t = LongTask.fromMap(r);
      result.add(
          LongTaskView(t, await _milestonesOf(t.id!), earned[t.id] ?? 0));
    }
    return result;
  }

  Future<LongTask> addLongTask(LongTask t) async {
    final id = await db.insert('long_tasks', t.toMap()..remove('id'));
    return LongTask.fromMap({...t.toMap(), 'id': id});
  }

  Future<void> updateLongTask(LongTask t) => db.update(
      'long_tasks', {'title': t.title, 'note': t.note, 'deadline': t.deadline},
      where: 'id = ?', whereArgs: [t.id]);

  /// Görevi ve adımlarını siler. Daha önce kazanılan krediler kalır.
  Future<void> deleteLongTask(LongTask t) =>
      db.delete('long_tasks', where: 'id = ?', whereArgs: [t.id]);

  Future<Milestone> addMilestone(Milestone m) async {
    final maxSort = Sqflite.firstIntValue(await db.rawQuery(
            'SELECT COALESCE(MAX(sort), 0) FROM milestones WHERE long_task_id = ?',
            [m.longTaskId])) ??
        0;
    final map = m.toMap()
      ..remove('id')
      ..['sort'] = maxSort + 1;
    final id = await db.insert('milestones', map);
    return Milestone.fromMap({...map, 'id': id});
  }

  /// Adımı günceller; tamamlanmışsa kazandırdığı krediyi de günceller.
  Future<void> updateMilestone(Milestone m) async {
    await db.transaction((txn) async {
      await txn.update('milestones',
          {'title': m.title, 'difficulty': m.difficulty.index, 'minutes': m.minutes},
          where: 'id = ?', whereArgs: [m.id]);
      await txn.update('ledger', {'delta': m.credit, 'reason': 'Adım: ${m.title}'},
          where: "milestone_id = ? AND kind = 'milestone'", whereArgs: [m.id]);
    });
  }

  /// Adımı siler; tamamlanmışsa kazandırdığı kredi geri alınır.
  Future<void> deleteMilestone(Milestone m) async {
    await db.transaction((txn) async {
      await txn.delete('ledger',
          where: "milestone_id = ? AND kind = 'milestone'", whereArgs: [m.id]);
      await txn.delete('milestones', where: 'id = ?', whereArgs: [m.id]);
    });
  }

  Future<void> completeMilestone(Milestone m, {int? minutes}) async {
    await db.transaction((txn) async {
      final changed = await txn.update(
          'milestones', {'done_date': today, 'done_minutes': minutes ?? m.minutes},
          where: 'id = ? AND done_date IS NULL AND failed_date IS NULL',
          whereArgs: [m.id]);
      if (changed == 0) return;
      await txn.insert('ledger', {
        'date': today,
        'delta': m.credit,
        'reason': 'Adım: ${m.title}',
        'kind': 'milestone',
        'long_task_id': m.longTaskId,
        'milestone_id': m.id,
        'at': _now,
      });
    });
  }

  Future<void> uncompleteMilestone(Milestone m) async {
    await db.transaction((txn) async {
      await txn.update('milestones', {'done_date': null, 'done_minutes': null},
          where: 'id = ?', whereArgs: [m.id]);
      await txn.delete('ledger',
          where: "milestone_id = ? AND kind = 'milestone'", whereArgs: [m.id]);
    });
  }

  /// Adımı başarısız sayar; kaçırılan görev gibi kredi düşer.
  Future<void> failMilestone(Milestone m) async {
    await db.transaction((txn) async {
      final changed = await txn.update('milestones', {'failed_date': today},
          where: 'id = ? AND done_date IS NULL AND failed_date IS NULL',
          whereArgs: [m.id]);
      if (changed == 0) return;
      await txn.insert('ledger', {
        'date': today,
        'delta': -missPenalty(m.credit),
        'reason': 'Başarısız adım: ${m.title}',
        'kind': 'miss',
        'long_task_id': m.longTaskId,
        'milestone_id': m.id,
        'at': _now,
      });
    });
  }

  Future<void> unfailMilestone(Milestone m) async {
    await db.transaction((txn) async {
      await txn.update('milestones', {'failed_date': null},
          where: 'id = ?', whereArgs: [m.id]);
      await txn.delete('ledger',
          where: "milestone_id = ? AND kind = 'miss'", whereArgs: [m.id]);
    });
  }

  /// Uzun görevi başarısız sayıp kapatır: ceza yazılır, gecikme cezaları durur.
  Future<void> failLongTask(LongTask t) async {
    await db.transaction((txn) async {
      final open = (await _milestonesOf(t.id!, txn))
          .where((m) => !m.isDone && !m.isFailed);
      final p = longTaskFailPenalty(open.fold(0.0, (s, m) => s + m.credit));
      final changed = await txn.update('long_tasks', {'failed_date': today},
          where: 'id = ? AND completed_date IS NULL AND failed_date IS NULL',
          whereArgs: [t.id]);
      if (changed == 0) return;
      await txn.insert('ledger', {
        'date': today,
        'delta': -p,
        'reason': 'Başarısız: ${t.title}',
        'kind': 'fail',
        'long_task_id': t.id,
        'at': _now,
      });
    });
  }

  /// Uzun görevi bitirir ve bonus kredi verir.
  Future<void> finishLongTask(LongTask t) async {
    final ms = await _milestonesOf(t.id!);
    final bonus = longTaskBonus(ms.fold(0.0, (s, m) => s + m.credit));
    await db.transaction((txn) async {
      final changed = await txn.update('long_tasks', {'completed_date': today},
          where: 'id = ? AND completed_date IS NULL AND failed_date IS NULL',
          whereArgs: [t.id]);
      if (changed == 0) return;
      await txn.insert('ledger', {
        'date': today,
        'delta': bonus,
        'reason': 'Bitirildi: ${t.title}',
        'kind': 'bonus',
        'long_task_id': t.id,
        'at': _now,
      });
    });
  }

  /// Kapanmış görevi yeniden açar; bonus ya da başarısızlık cezası geri alınır.
  Future<void> reopenLongTask(LongTask t) async {
    await db.transaction((txn) async {
      await txn.update(
          'long_tasks', {'completed_date': null, 'failed_date': null},
          where: 'id = ?', whereArgs: [t.id]);
      await txn.delete('ledger',
          where: "long_task_id = ? AND kind IN ('bonus', 'fail')",
          whereArgs: [t.id]);
    });
  }

  // ---------- günlük ----------

  Future<List<JournalEntry>> journal({String query = ''}) async {
    final q = query.trim();
    final rows = await db.query('journal',
        where: q.isEmpty ? null : 'text LIKE ?',
        whereArgs: q.isEmpty ? null : ['%$q%'],
        orderBy: 'date DESC, created_at DESC');
    return rows.map(JournalEntry.fromMap).toList();
  }

  Future<void> addJournal(String text) => db.insert('journal', {
        'date': today,
        'text': text.trim(),
        'created_at': _now,
      });

  Future<void> updateJournal(JournalEntry e, String text) => db.update(
      'journal', {'text': text.trim()},
      where: 'id = ?', whereArgs: [e.id]);

  Future<void> deleteJournal(JournalEntry e) =>
      db.delete('journal', where: 'id = ?', whereArgs: [e.id]);

  // ---------- başka günler ----------

  /// Bir günün görevleri. Bugün ve sonrası için planlananlar; geçmiş günler
  /// için o gün kaydı olanlar (sonradan ertelenen ya da silinen görevler
  /// dahil) ve kapanmamış günün işaretlenmemiş görevleri.
  Future<List<DayItem>> dayItems(String day) async {
    if (day.compareTo(today) >= 0) return itemsOn(day);
    final comps = await completionsOn(day);
    final tasks = {for (final t in await tasksOn(day)) t.id!: t};
    final missing = comps.keys.where((id) => !tasks.containsKey(id)).toList();
    if (missing.isNotEmpty) {
      final rows = await db.query('tasks',
          where: 'id IN (${List.filled(missing.length, '?').join(',')})',
          whereArgs: missing);
      for (final r in rows) {
        final t = Task.fromMap(r);
        tasks[t.id!] = t;
      }
    }
    final ids = tasks.keys.toList()..sort();
    return [for (final id in ids) DayItem(tasks[id]!, comps[id])];
  }

  /// O gün tamamlanan uzun görev adımları.
  Future<List<DoneStep>> stepsDoneOn(String day) async {
    final rows = await db.rawQuery('''
      SELECT m.title, m.difficulty, m.minutes, m.done_minutes, lt.title AS lt
      FROM milestones m JOIN long_tasks lt ON lt.id = m.long_task_id
      WHERE m.done_date = ? ORDER BY m.id''', [day]);
    return [
      for (final r in rows)
        DoneStep(
          title: r['title'] as String,
          longTaskTitle: r['lt'] as String,
          minutes: (r['done_minutes'] ?? r['minutes']) as int,
          credit: calcCredit(
              Difficulty.values[r['difficulty'] as int], r['minutes'] as int),
        ),
    ];
  }

  Future<List<JournalEntry>> journalOn(String day) async {
    final rows = await db.query('journal',
        where: 'date = ?', whereArgs: [day], orderBy: 'created_at');
    return rows.map(JournalEntry.fromMap).toList();
  }

  /// O günün net kredi hareketi (harcamalar kazanç/kayıp sayılmaz).
  Future<double> netOn(String day) async => asCredit((await db.rawQuery(
          'SELECT COALESCE(SUM(delta), 0) AS s FROM ledger '
          "WHERE date = ? AND COALESCE(kind, '') != 'spend'",
          [day]))
      .first['s']);

  // ---------- tekrarlayan görev takvimi ----------

  /// Takvimi gösterilebilecek (silinmemiş) tekrarlayan görevler.
  Future<List<Task>> recurringTasks() async {
    final rows = await db.query('tasks',
        where: 'recurrence != ? AND end_date IS NULL',
        whereArgs: [Recurrence.once.name],
        orderBy: 'id');
    return rows.map(Task.fromMap).toList();
  }

  /// Bir görevin bütün günleri: gün → yapıldı / kaçırıldı.
  Future<Map<String, CompletionStatus>> history(int taskId) async {
    final rows = await db
        .query('completions', where: 'task_id = ?', whereArgs: [taskId]);
    return {
      for (final r in rows)
        r['date'] as String:
            CompletionStatus.values.byName(r['status'] as String)
    };
  }

  // ---------- kredi harcama ----------

  Future<void> _spend(
      DatabaseExecutor ex, int price, String reason) async {
    final s = await ex.rawQuery('SELECT COALESCE(SUM(delta), 0) AS s FROM ledger');
    if (asCredit(s.first['s']) < price) throw const NotEnoughCredit();
    await ex.insert('ledger', {
      'date': today,
      'delta': -price,
      'reason': reason,
      'kind': 'spend',
      'at': _now,
    });
  }

  /// Ağaçlar; süre, aşama ödemesinden sonra tamamlanan görev ve adımlardan
  /// gelir (işaret geri alınırsa süre de düşer).
  Future<List<Tree>> _trees(String where, [DatabaseExecutor? ex]) async {
    final rows = await (ex ?? db).rawQuery('''
      SELECT t.*,
        (SELECT COALESCE(SUM(COALESCE(c.minutes, m.done_minutes, m.minutes)), 0)
           FROM ledger l
           LEFT JOIN completions c ON c.id = l.completion_id
           LEFT JOIN milestones m ON m.id = l.milestone_id
          WHERE l.kind IN ('task', 'milestone') AND l.at > t.paid_at) AS worked
      FROM trees t WHERE $where ORDER BY t.id DESC''');
    return [
      for (final r in rows)
        Tree(
          id: r['id'] as int,
          kind: TreeKind.values.byName(r['kind'] as String),
          seed: r['seed'] as int,
          golden: r['golden'] == 1,
          stage: r['stage'] as int,
          plantedDate: r['planted_date'] as String,
          finishedDate: r['finished_date'] as String?,
          minutes: r['worked'] as int,
        )
    ];
  }

  /// Şu an büyüyen ağaç.
  Future<Tree?> currentTree([DatabaseExecutor? ex]) async =>
      (await _trees('t.finished_date IS NULL', ex)).firstOrNull;

  /// Yetişmiş ağaçlar, en yenisi önce.
  Future<List<Tree>> forest() => _trees('t.finished_date IS NOT NULL');

  /// Yeni tohum diker (birinci aşamanın kredisiyle). Büyüyen ağaç varken
  /// bir şey yapmaz.
  Future<void> plantTree({Random? random}) async {
    final r = random ?? Random();
    await db.transaction((txn) async {
      if (await currentTree(txn) != null) return;
      await _spend(txn, seedCost, 'Ağaç: tohum');
      await txn.insert('trees', {
        'kind': TreeKind.values[r.nextInt(TreeKind.values.length)].name,
        'seed': r.nextInt(1 << 30),
        'golden': r.nextInt(goldenOdds) == 0 ? 1 : 0,
        'stage': 1,
        'paid_at': _now,
        'planted_date': today,
      });
    });
  }

  /// Süresi dolan ağacı ilerletir: sıradaki aşamanın kredisini öder, son
  /// aşamadaysa ağacı ormana ekler.
  Future<void> advanceTree() async {
    await db.transaction((txn) async {
      final t = await currentTree(txn);
      if (t == null || !t.ready) return;
      if (t.isLastStage) {
        await txn.update('trees', {'finished_date': today},
            where: 'id = ?', whereArgs: [t.id]);
        return;
      }
      await _spend(txn, t.nextCost!, 'Ağaç: ${t.stage + 1}. aşama');
      await txn.update('trees', {'stage': t.stage + 1, 'paid_at': _now},
          where: 'id = ?', whereArgs: [t.id]);
    });
  }

  Future<List<Reward>> rewards() async {
    final rows = await db.query('rewards', orderBy: 'price, id');
    return rows.map(Reward.fromMap).toList();
  }

  Future<void> saveReward(Reward r) async {
    if (r.id == null) {
      await db.insert('rewards', r.toMap());
    } else {
      await db.update('rewards', r.toMap(), where: 'id = ?', whereArgs: [r.id]);
    }
  }

  Future<void> deleteReward(Reward r) =>
      db.delete('rewards', where: 'id = ?', whereArgs: [r.id]);

  Future<void> buyReward(Reward r) =>
      db.transaction((txn) => _spend(txn, r.price, 'Ödül: ${r.title}'));

  /// Son alınan ödüller, en yenisi önce.
  Future<List<Purchase>> purchases({int limit = 20}) async {
    final rows = await db.query('ledger',
        where: "kind = 'spend' AND reason LIKE 'Ödül: %'",
        orderBy: 'id DESC',
        limit: limit);
    return [
      for (final r in rows)
        Purchase(
          ledgerId: r['id'] as int,
          date: r['date'] as String,
          title: (r['reason'] as String).substring('Ödül: '.length),
          price: -asCredit(r['delta']),
        )
    ];
  }

  /// Yanlışlıkla alınan ödülü geri alır; kredi iade edilir.
  Future<void> undoPurchase(Purchase p) => db.delete('ledger',
      where: "id = ? AND kind = 'spend'", whereArgs: [p.ledgerId]);

  // ---------- raporlar ----------

  /// [from]..[to] (dahil) arasındaki her gün için özet.
  Future<List<DayStat>> stats(String from, String to) async {
    final comps = await db.rawQuery('''
      SELECT date, status, COUNT(*) AS c, SUM(minutes) AS m FROM completions
      WHERE date BETWEEN ? AND ? GROUP BY date, status''', [from, to]);
    final steps = await db.rawQuery('''
      SELECT done_date AS date, COUNT(*) AS c,
             SUM(COALESCE(done_minutes, minutes)) AS m
      FROM milestones WHERE done_date BETWEEN ? AND ? GROUP BY done_date''',
        [from, to]);
    final led = await db.rawQuery('''
      SELECT date, SUM(CASE WHEN delta > 0 THEN delta ELSE 0 END) AS e,
                   SUM(CASE WHEN delta < 0 THEN delta ELSE 0 END) AS l
      FROM ledger WHERE date BETWEEN ? AND ? AND COALESCE(kind, '') != 'spend'
      GROUP BY date''', [from, to]);

    final result = <DayStat>[];
    for (var d = from; d.compareTo(to) <= 0; d = addDaysKey(d, 1)) {
      double pickD(List<Map<String, Object?>> rows, String col,
          [String? status]) {
        for (final r in rows) {
          if (r['date'] == d && (status == null || r['status'] == status)) {
            return asCredit(r[col]);
          }
        }
        return 0;
      }

      int pick(List<Map<String, Object?>> rows, String col, [String? status]) =>
          pickD(rows, col, status).round();

      result.add(DayStat(
        d,
        doneCount: pick(comps, 'c', 'done'),
        doneMinutes: pick(comps, 'm', 'done'),
        missedCount: pick(comps, 'c', 'missed'),
        missedMinutes: pick(comps, 'm', 'missed'),
        stepCount: pick(steps, 'c'),
        stepMinutes: pick(steps, 'm'),
        earned: pickD(led, 'e'),
        lost: pickD(led, 'l'),
      ));
    }
    return result;
  }

  // ---------- yedekleme ----------

  /// Silme sırası tersten; ekleme sırası yabancı anahtarlara uygun.
  static const backupTables = [
    'tasks',
    'completions',
    'ledger',
    'long_tasks',
    'milestones',
    'journal',
    'trees',
    'rewards',
    'meta',
  ];

  /// Bütün veriyi tek bir JSON'a çevrilebilir haritaya yazar.
  Future<Map<String, Object?>> exportData() async => {
        'app': 'minto',
        'version': dbVersion,
        'exportedAt': _now,
        'tables': {for (final t in backupTables) t: await db.query(t)},
      };

  /// Yedeği geri yükler: mevcut verinin yerine geçer. Bozuk ya da daha yeni
  /// sürümden bir yedekse hiçbir şeye dokunmadan [FormatException] fırlatır.
  Future<void> importData(Map<String, Object?> data) async {
    if (data['app'] != 'minto' || data['tables'] is! Map) {
      throw FormatException(S.notABackup);
    }
    final version = data['version'];
    if (version is! int || version > dbVersion) {
      throw FormatException(S.backupTooNew);
    }
    final tables = data['tables'] as Map;
    await db.transaction((txn) async {
      for (final t in backupTables.reversed) {
        await txn.delete(t);
      }
      for (final t in backupTables) {
        final rows = tables[t];
        if (rows is! List) continue;
        for (final r in rows) {
          await txn.insert(t, Map<String, Object?>.from(r as Map));
        }
      }
      await refundGarden(txn);
    });
  }

  /// Üst üste hiç görev kaçırılmayan gün sayısı. Görevsiz günler seriyi
  /// bozmaz. Bugün tüm görevler bittiyse bugün de sayılır.
  Future<int> streak() async {
    final rows = await db.rawQuery('''
      SELECT date, SUM(CASE WHEN status = 'missed' THEN 1 ELSE 0 END) AS missed
      FROM completions WHERE date < ? GROUP BY date ORDER BY date DESC''',
        [today]);
    var s = 0;
    for (final r in rows) {
      if ((r['missed'] as int) > 0) break;
      s++;
    }
    final items = await itemsOn(today);
    if (items.any((i) => i.isFailed)) return 0;
    if (items.isNotEmpty && items.every((i) => i.isDone)) s++;
    return s;
  }
}
