import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:minto/core/credit.dart';
import 'package:minto/core/dates.dart';
import 'package:minto/core/pomodoro.dart';
import 'package:minto/core/rewards.dart';
import 'package:minto/data/database.dart';
import 'package:minto/data/models.dart';
import 'package:minto/data/repository.dart';
import 'package:minto/l10n/strings.dart';
import 'package:minto/ui/habit_calendar_page.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const minute = 60 * 1000;

void main() {
  sqfliteFfiInit();

  group('pomodoro', () {
    const s = PomodoroSettings();

    test('varsayılan döngü 25+5+25+5+25+5+25+30', () {
      expect([for (final p in s.phases) s.minutesOf(p)],
          [25, 5, 25, 5, 25, 5, 25, 30]);
    });

    test('kapalıyken geçen süre aşamaları ilerletir', () {
      final run = const PomodoroState().start(s, 0);
      expect(run.resolve(s, 24 * minute).index, 0);
      final later = run.resolve(s, 31 * minute);
      expect(later.index, 2);
      expect(later.remainingMs(s, 31 * minute), 24 * minute);
      // Döngü (145 dk) bitince başa döner.
      expect(run.resolve(s, 145 * minute).fresh, isTrue);
      expect(run.timeline(s).length, 8);
      expect(run.timeline(s).last.end, 145 * minute);
    });

    test('otomatik devam kapalıysa sıradaki aşamada bekler', () {
      final manual = s.copyWith(autoNext: false);
      final run = const PomodoroState().start(manual, 0);
      expect(run.timeline(manual).length, 1);
      final after = run.resolve(manual, 90 * minute);
      expect(after.index, 1);
      expect(after.idle, isTrue);
      expect(after.remainingMs(manual, 90 * minute), 5 * minute);
    });

    test('duraklat, sürdür, atla', () {
      var p = const PomodoroState().start(s, 0).pause(s, 10 * minute);
      expect(p.paused, isTrue);
      expect(p.resolve(s, 500 * minute).remainingMs(s, 500 * minute),
          15 * minute);
      p = p.start(s, 100 * minute);
      expect(p.endsAt, 115 * minute);
      p = p.skip(s, 101 * minute);
      expect(p.index, 1);
      expect(p.endsAt, 106 * minute);
      expect(formatClock(25 * minute), '25:00');
      expect(formatClock(59 * 1000 + 1), '1:00');
    });

    test('ayarlar JSON ile korunur, bozuk değer varsayılana döner', () {
      final custom = s.copyWith(
          work: 50, alert: PomodoroAlert.vibrate, showInSleep: false);
      final back = PomodoroSettings.fromJson(custom.toJson());
      expect(back.work, 50);
      expect(back.alert, PomodoroAlert.vibrate);
      expect(back.showInSleep, isFalse);
      expect(PomodoroSettings.fromJson({'work': 0, 'alert': 'x'}).work, 25);
    });
  });

  group('takvim ve harcama', () {
    late Repo repo;
    late DateTime now;

    setUp(() async {
      setLanguage('tr');
      now = DateTime(2026, 12, 7, 10);
      final db = await openMintoDb(
          factory: databaseFactoryFfi, path: inMemoryDatabasePath);
      repo = Repo(db, clock: () => now);
      await repo.closePastDays();
    });

    tearDown(() => repo.db.close());

    Future<Task> add(String title, {Recurrence r = Recurrence.once}) =>
        repo.addTask(Task(
            title: title,
            difficulty: Difficulty.hard,
            minutes: 60,
            recurrence: r,
            date: repo.today));

    test('günlük görevin yapılan ve kaçan günleri', () async {
      final t = await add('Spor', r: Recurrence.daily);
      await add('Tek');
      expect((await repo.recurringTasks()).map((t) => t.title), ['Spor']);
      await repo.complete(t);
      now = now.add(const Duration(days: 2));
      await repo.closePastDays();
      final h = await repo.history(t.id!);
      HabitDay at(String d) => habitDay(t, h, d, repo.today);
      expect(at('2026-12-06'), HabitDay.off);
      expect(at('2026-12-07'), HabitDay.done);
      expect(at('2026-12-08'), HabitDay.missed);
      expect(at('2026-12-09'), HabitDay.open);
      expect(at(addDaysKey(repo.today, 1)), HabitDay.future);
    });

    test('kredisi yetmeyen tohum dikilemez', () async {
      await expectLater(repo.plantTree(), throwsA(isA<NotEnoughCredit>()));
      expect(await repo.currentTree(), isNull);
    });

    test('ağaç: kredi, süre, sıradaki aşama, orman', () async {
      Future<void> work(int minutes) async {
        now = now.add(const Duration(minutes: 1));
        final t = await repo.addTask(Task(
            title: 'w$minutes-${now.minute}',
            difficulty: Difficulty.hard,
            minutes: minutes,
            recurrence: Recurrence.once,
            date: repo.today));
        await repo.complete(t);
        now = now.add(const Duration(minutes: 1));
      }

      await work(200); // 60 kredi; dikimden önceki süre sayılmaz
      await repo.plantTree(random: Random(1));
      await repo.plantTree(); // tek ağaç
      expect(await repo.balance(), 40);
      var tree = (await repo.currentTree())!;
      expect(tree.stage, 1);
      expect(tree.minutes, 0);
      expect(tree.revealed, isFalse);

      final half = tree.neededMinutes ~/ 2;
      await work(half);
      await repo.advanceTree(); // süre dolmadı
      expect((await repo.currentTree())!.stage, 1);
      await work(half);
      expect((await repo.currentTree())!.ready, isTrue);
      final before = await repo.balance();
      await repo.advanceTree();
      tree = (await repo.currentTree())!;
      expect(tree.stage, 2);
      expect(tree.minutes, 0);
      expect(await repo.balance(), before - tree.kind.stages[1].$1);

      for (var stage = 2; stage <= 5; stage++) {
        await work((await repo.currentTree())!.neededMinutes);
        await repo.advanceTree();
      }
      expect(await repo.currentTree(), isNull);
      final grown = (await repo.forest()).single;
      expect(grown.isFinished, isTrue);
      expect(grown.growth, 5);
      expect((await repo.stats(repo.today, repo.today)).single.lost, 0);
    });

    test('ödül al, geri al; yedek ödülleri taşır', () async {
      await repo.complete(await add('A'));
      await repo.saveReward(const Reward(title: 'Dizi', price: 10));
      await repo.buyReward((await repo.rewards()).single);
      expect(await repo.balance(), 8);
      final bought = (await repo.purchases()).single;
      expect(bought.title, 'Dizi');
      expect(bought.price, 10);

      final backup = await repo.exportData();
      await repo.undoPurchase(bought);
      expect(await repo.balance(), 18);
      await repo.deleteReward((await repo.rewards()).single);
      await repo.importData(backup);
      expect((await repo.rewards()).single.title, 'Dizi');
      expect(await repo.balance(), 8);
    });
  });

  group('başarısız', () {
    late Repo repo;
    late DateTime now;

    setUp(() async {
      setLanguage('tr');
      now = DateTime(2026, 12, 7, 10);
      final db = await openMintoDb(
          factory: databaseFactoryFfi, path: inMemoryDatabasePath);
      repo = Repo(db, clock: () => now);
      await repo.closePastDays();
    });

    tearDown(() => repo.db.close());

    test('görev ceza alır, ertelenmez, geri alınabilir', () async {
      final t = await repo.addTask(Task(
          title: 'A',
          difficulty: Difficulty.medium,
          minutes: 30,
          recurrence: Recurrence.once,
          date: repo.today));
      await repo.fail(t);
      expect(await repo.balance(), -3);
      expect((await repo.itemsOn(repo.today)).single.isFailed, isTrue);
      expect(await repo.streak(), 0);
      await repo.uncomplete(t);
      expect(await repo.balance(), 0);
      await repo.fail(t);
      now = now.add(const Duration(days: 1));
      final r = await repo.closePastDays();
      expect(r.penalty, 0);
      expect(await repo.itemsOn(repo.today), isEmpty);
    });

    test('adım ve uzun görev', () async {
      var t = await repo.addLongTask(LongTask(
          title: 'Tez', deadline: repo.today, createdDate: repo.today));
      Future<Milestone> step() => repo.addMilestone(Milestone(
          longTaskId: t.id!,
          title: 'x',
          difficulty: Difficulty.hard,
          minutes: 60));
      final a = await step(); // 18 kredi
      await step();
      await repo.failMilestone(a);
      expect(await repo.balance(), -9);
      await repo.completeMilestone(a); // başarısız adım tamamlanamaz
      expect(await repo.balance(), -9);

      await repo.failLongTask(t); // açık 18 kredinin yarısı
      expect(await repo.balance(), -18);
      t = (await repo.longTasks()).single.task;
      expect(t.isFailed, isTrue);
      now = now.add(const Duration(days: 3));
      expect((await repo.closePastDays()).latePenalty, 0);

      await repo.reopenLongTask(t);
      expect(await repo.balance(), -9);
      await repo.unfailMilestone(a);
      expect(await repo.balance(), 0);
    });
  });

  test('2. sürüm veritabanı yükseltilir', () async {
    final f = databaseFactoryFfi;
    final path = '${await f.getDatabasesPath()}/minto_v2_to_v3.db';
    await f.deleteDatabase(path);
    var db = await openMintoDb(factory: f, path: path, version: 2);
    await db.close();
    db = await openMintoDb(factory: f, path: path);
    final repo = Repo(db);
    expect(await repo.forest(), isEmpty);
    expect(await repo.rewards(), isEmpty);
    await db.close();
    await f.deleteDatabase(path);
  });

  test('eski bahçeye harcanan kredi geri verilir', () async {
    final f = databaseFactoryFfi;
    final path = '${await f.getDatabasesPath()}/minto_v3_to_v4.db';
    await f.deleteDatabase(path);
    var db = await openMintoDb(factory: f, path: path, version: 3);
    for (final (delta, kind, reason) in [
      (50, 'task', 'Tamamlandı: A'),
      (-15, 'spend', 'Bahçe: Nane'),
      (-10, 'spend', 'Ödül: Dizi'),
    ]) {
      await db.insert('ledger', {
        'date': '2026-12-07',
        'delta': delta,
        'kind': kind,
        'reason': reason,
        'at': '2026-12-07T10:00:00',
      });
    }
    await db.close();
    db = await openMintoDb(factory: f, path: path);
    expect(await Repo(db).balance(), 40);
    await db.close();
    await f.deleteDatabase(path);
  });
}
