import 'package:flutter_test/flutter_test.dart';
import 'package:minto/core/credit.dart';
import 'package:minto/core/dates.dart';
import 'package:minto/data/database.dart';
import 'package:minto/data/models.dart';
import 'package:minto/data/repository.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late Repo repo;
  late DateTime now;

  setUp(() async {
    now = DateTime(2026, 12, 7, 10);
    final db = await openMintoDb(
        factory: databaseFactoryFfi, path: inMemoryDatabasePath);
    repo = Repo(db, clock: () => now);
    await repo.closePastDays();
  });

  tearDown(() => repo.db.close());

  void nextDay([int n = 1]) => now = now.add(Duration(days: n));

  Future<LongTaskView> view(int id) async =>
      (await repo.longTasks()).firstWhere((l) => l.task.id == id);

  test('gece alarmdan tamamlanan görev sabah işlenince ceza almaz', () async {
    final t = await repo.addTask(Task(
      title: 'Kitap oku',
      difficulty: Difficulty.medium,
      minutes: 30,
      recurrence: Recurrence.once,
      date: repo.today,
      time: '23:30',
      reminder: Reminder.alarm,
    ));
    final night = repo.today;
    nextDay();
    // Uygulama sabah açılır: önce bekleyen "Tamamlandı", sonra gün kapanışı.
    await repo.complete(t, onDay: night);
    final r = await repo.closePastDays();
    expect(r.missed, 0);
    expect(await repo.balance(), t.credit);
    expect((await repo.itemsOn(night)).single.isDone, isTrue);
    expect(await repo.tasksOn(repo.today), isEmpty);
    // İkinci kez işlenirse kredi iki kere verilmez.
    await repo.complete(t, onDay: night);
    expect(await repo.balance(), t.credit);
  });

  group('görev saati ve hatırlatma', () {
    test('saat ve hatırlatma kaydedilir, temizlenebilir', () async {
      final t = await repo.addTask(Task(
        title: 'İlaç',
        difficulty: Difficulty.easy,
        minutes: 5,
        recurrence: Recurrence.daily,
        date: repo.today,
        time: '09:30',
        reminder: Reminder.alarm,
      ));
      var loaded = (await repo.tasksOn(repo.today)).single;
      expect(loaded.time, '09:30');
      expect(loaded.reminder, Reminder.alarm);
      expect(loaded.hasReminder, isTrue);
      await repo.updateTask(t.copyWith(time: null, reminder: Reminder.none));
      loaded = (await repo.tasksOn(repo.today)).single;
      expect(loaded.time, isNull);
      expect(loaded.hasReminder, isFalse);
    });
  });

  group('uzun süreli görevler', () {
    test('adım tamamlama kredi verir, geri alınca düşer', () async {
      final lt = await repo.addLongTask(LongTask(
          title: 'Kitabı bitir', deadline: '2026-12-20', createdDate: repo.today));
      await repo.addMilestone(Milestone(
          longTaskId: lt.id!, title: 'Bölüm 1', difficulty: Difficulty.medium, minutes: 60));
      await repo.addMilestone(Milestone(
          longTaskId: lt.id!, title: 'Bölüm 2', difficulty: Difficulty.hard, minutes: 60));
      var v = await view(lt.id!);
      expect(v.milestones.map((m) => m.title), ['Bölüm 1', 'Bölüm 2']);
      expect(v.totalCredit, 12 + 18);
      await repo.completeMilestone(v.milestones.first, minutes: 75);
      await repo.completeMilestone(v.milestones.first); // ikinci kez saymaz
      expect(await repo.balance(), 12);
      v = await view(lt.id!);
      expect(v.doneCount, 1);
      expect(v.milestones.first.doneMinutes, 75);
      expect(v.earned, 12);
      await repo.uncompleteMilestone(v.milestones.first);
      expect(await repo.balance(), 0);
    });

    test('bitirme bonusu ve yeniden açma', () async {
      final lt = await repo.addLongTask(LongTask(
          title: 'Proje', deadline: '2026-12-20', createdDate: repo.today));
      await repo.addMilestone(Milestone(
          longTaskId: lt.id!, title: 'A', difficulty: Difficulty.hard, minutes: 120));
      final v = await view(lt.id!);
      await repo.completeMilestone(v.milestones.single);
      expect(await repo.balance(), 36);
      await repo.finishLongTask(lt);
      await repo.finishLongTask(lt); // ikinci kez bonus yok
      expect(await repo.balance(), 36 + longTaskBonus(36));
      expect((await view(lt.id!)).task.isCompleted, isTrue);
      await repo.reopenLongTask(lt);
      expect(await repo.balance(), 36);
      expect((await view(lt.id!)).task.isCompleted, isFalse);
    });

    test('adımı düzenleme ve silme krediyi günceller', () async {
      final lt = await repo.addLongTask(LongTask(
          title: 'X', deadline: '2026-12-20', createdDate: repo.today));
      await repo.addMilestone(Milestone(
          longTaskId: lt.id!, title: 'A', difficulty: Difficulty.easy, minutes: 30));
      var m = (await view(lt.id!)).milestones.single;
      await repo.completeMilestone(m);
      expect(await repo.balance(), 3);
      await repo.updateMilestone(m.copyWith(difficulty: Difficulty.hard));
      expect(await repo.balance(), 9);
      m = (await view(lt.id!)).milestones.single;
      await repo.deleteMilestone(m);
      expect(await repo.balance(), 0);
    });

    test('süresi geçen görev her gün gecikme cezası alır', () async {
      final lt = await repo.addLongTask(LongTask(
          title: 'Rapor', deadline: '2026-12-08', createdDate: repo.today));
      await repo.addMilestone(Milestone(
          longTaskId: lt.id!, title: 'A', difficulty: Difficulty.hard, minutes: 120)); // 36
      nextDay(4); // 11 Aralık; 9 ve 10 Aralık gecikmeli
      final r = await repo.closePastDays();
      expect(r.latePenalty, 2 * longTaskLatePenalty(36));
      expect(await repo.balance(), -2 * longTaskLatePenalty(36));
      // Bitirilince ceza durur.
      await repo.finishLongTask(lt);
      nextDay(2);
      expect((await repo.closePastDays()).latePenalty, 0);
    });

    test('silinen uzun görevin kredileri korunur', () async {
      final lt = await repo.addLongTask(LongTask(
          title: 'Y', deadline: '2026-12-20', createdDate: repo.today));
      await repo.addMilestone(Milestone(
          longTaskId: lt.id!, title: 'A', difficulty: Difficulty.medium, minutes: 30));
      await repo.completeMilestone((await view(lt.id!)).milestones.single);
      await repo.deleteLongTask(lt);
      expect(await repo.longTasks(), isEmpty);
      expect(await repo.db.query('milestones'), isEmpty);
      expect(await repo.balance(), 6);
    });
  });

  group('günlük', () {
    test('ekle, ara, düzenle, sil', () async {
      await repo.addJournal('Tekrar eden kombinasyon formülü öğrenildi #matematik');
      nextDay();
      await repo.addJournal('Koşuya çıktım');
      var all = await repo.journal();
      expect(all.length, 2);
      expect(all.first.text, 'Koşuya çıktım'); // en yeni önce
      expect(all.last.tags, ['#matematik']);
      expect((await repo.journal(query: 'formül')).single.date, '2026-12-07');
      await repo.updateJournal(all.first, 'Koşuya çıktım, 5 km');
      all = await repo.journal();
      expect(all.first.text, 'Koşuya çıktım, 5 km');
      await repo.deleteJournal(all.first);
      expect((await repo.journal()).length, 1);
    });

    test('Türkçe etiketler', () {
      final e = JournalEntry(
          date: '2026-12-07', text: 'Bugün #çalışma ve #İngilizce', createdAt: '');
      expect(e.tags, ['#çalışma', '#İngilizce']);
    });
  });

  test('gün farkı yaz saatinden etkilenmez', () {
    expect(daysBetween('2026-03-28', '2026-03-30'), 2);
    expect(daysBetween('2026-10-24', '2026-10-26'), 2);
    expect(daysBetween('2026-12-09', '2026-12-07'), -2);
  });

  test('1. sürüm veritabanı veriler kaybolmadan yükseltilir', () async {
    final path = '${DateTime.now().microsecondsSinceEpoch}_v1.db';
    final f = databaseFactoryFfi;
    final dir = await f.getDatabasesPath();
    final full = '$dir/$path';
    var db = await openMintoDb(factory: f, path: full, version: 1);
    await db.insert('tasks', {
      'title': 'Eski görev',
      'difficulty': 1,
      'minutes': 30,
      'credit': 6,
      'recurrence': 'daily',
      'weekdays': '',
      'date': '2026-12-01',
      'created_at': '2026-12-01T10:00:00',
    });
    await db.close();
    db = await openMintoDb(factory: f, path: full);
    final r = Repo(db, clock: () => DateTime(2026, 12, 7));
    final t = (await r.tasksOn('2026-12-07')).single;
    expect(t.title, 'Eski görev');
    expect(t.reminder, Reminder.none);
    expect(t.time, isNull);
    expect(await r.longTasks(), isEmpty);
    expect(await r.journal(), isEmpty);
    await db.close();
    await f.deleteDatabase(full);
  });
}
