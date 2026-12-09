import 'package:flutter_test/flutter_test.dart';
import 'package:minto/core/credit.dart';
import 'package:minto/data/database.dart';
import 'package:minto/data/models.dart';
import 'package:minto/data/repository.dart';
import 'package:minto/l10n/strings.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late Repo repo;
  late DateTime now;

  setUp(() async {
    setLanguage('tr');
    now = DateTime(2026, 12, 7, 10); // Pazartesi
    final db = await openMintoDb(
        factory: databaseFactoryFfi, path: inMemoryDatabasePath);
    repo = Repo(db, clock: () => now);
    await repo.closePastDays(); // ilk açılış
  });

  tearDown(() => repo.db.close());

  Task task(String title,
          {Recurrence r = Recurrence.once,
          Difficulty d = Difficulty.medium,
          int m = 30,
          Set<int> wd = const {},
          String? date}) =>
      Task(
          title: title,
          difficulty: d,
          minutes: m,
          recurrence: r,
          weekdays: wd,
          date: date ?? repo.today);

  void nextDay([int n = 1]) => now = now.add(Duration(days: n));

  test('kredi formülü', () {
    expect(calcCredit(Difficulty.medium, 30), 6);
    expect(calcCredit(Difficulty.hard, 60), 18);
    expect(calcCredit(Difficulty.easy, 5), 0.5);
    expect(calcCredit(Difficulty.easy, 1), 0.5);
    expect(calcCredit(Difficulty.easy, 15), 1.5);
    expect(calcCredit(Difficulty.medium, 25), 5);
    expect(missPenalty(6), 3);
    expect(missPenalty(5), 2.5);
    expect(missPenalty(1.5), 1);
    expect(missPenalty(0.5), 0.5);
  });

  test('0 dakikalık görev 0 kredidir ve hatırlatıcı gibi çalışır', () async {
    expect(calcCredit(Difficulty.hard, 0), 0);
    expect(missPenalty(0), 0);
    final t = await repo.addTask(task('Su iç', d: Difficulty.hard, m: 0));
    expect(t.credit, 0);
    await repo.complete(t);
    expect(await repo.balance(), 0);
    nextDay();
    final r = await repo.closePastDays();
    expect(r.penalty, 0);
  });

  test('yarım kredi toplanır ve gösterilir', () async {
    final a = await repo.addTask(task('A', d: Difficulty.easy, m: 15));
    final b = await repo.addTask(task('B', d: Difficulty.easy, m: 5));
    await repo.complete(a);
    await repo.complete(b);
    expect(await repo.balance(), 2);
    expect(fmtCredit(1.5), '1,5');
    expect(fmtCredit(6), '6');
    expect(fmtSigned(-0.5), '−0,5');
    expect(fmtSigned(2.5), '+2,5');
    setLanguage('en');
    expect(fmtCredit(1.5), '1.5');
    setLanguage('tr');
  });

  test('ilk açılışta ceza yok', () async {
    final r = await repo.closePastDays();
    expect(r.missed, 0);
    expect(await repo.balance(), 0);
  });

  test('tamamla ve geri al krediyi doğru değiştirir', () async {
    final t = await repo.addTask(task('Telefonu güncelle'));
    await repo.complete(t);
    expect(await repo.balance(), 6);
    await repo.complete(t); // çift tıklama iki kez saymaz
    expect(await repo.balance(), 6);
    await repo.uncomplete(t);
    expect(await repo.balance(), 0);
  });

  test('gerçek süre kaydedilir', () async {
    final t = await repo.addTask(task('Kitap oku'));
    await repo.complete(t, minutes: 50);
    final items = await repo.itemsOn(repo.today);
    expect(items.single.completion!.minutes, 50);
    expect(items.single.completion!.creditDelta, 6);
  });

  test('yapılmayan günlük görev ertesi gün ceza alır', () async {
    await repo.addTask(task('Su iç', r: Recurrence.daily, d: Difficulty.easy, m: 10));
    nextDay();
    final r = await repo.closePastDays();
    expect(r.missed, 1);
    expect(r.penalty, 0.5);
    expect(await repo.balance(), -0.5);
    // Tekrar kapatmak iki kez ceza yazmaz.
    expect((await repo.closePastDays()).missed, 0);
    expect(await repo.balance(), -0.5);
    // Görev bugün yine listede.
    expect((await repo.itemsOn(repo.today)).length, 1);
  });

  test('tek seferlik görev ertelenir ve her kaçırılan gün ceza alır', () async {
    final t = await repo.addTask(task('Fatura öde'));
    nextDay(3);
    final r = await repo.closePastDays();
    expect(r.days, 3);
    expect(r.missed, 3);
    expect(await repo.balance(), -9);
    final items = await repo.itemsOn(repo.today);
    expect(items.single.task.id, t.id);
    expect(items.single.task.isCarriedOver, isTrue);
    expect(items.single.task.originalDate, '2026-12-07');
  });

  test('haftalık görev sadece seçili günlerde görünür', () async {
    // Pazartesi ve Çarşamba
    await repo.addTask(task('Spor', r: Recurrence.weekly, wd: {1, 3}));
    expect((await repo.itemsOn('2026-12-07')).length, 1); // Pzt
    expect((await repo.itemsOn('2026-12-08')).length, 0); // Sal
    expect((await repo.itemsOn('2026-12-09')).length, 1); // Çar
    nextDay(3); // Perşembe; Pzt ve Çar kaçırıldı
    final r = await repo.closePastDays();
    expect(r.missed, 2);
  });

  test('tekrarlayan görevi silmek geçmişi korur', () async {
    final t = await repo.addTask(task('Su iç', r: Recurrence.daily));
    await repo.complete(t);
    nextDay();
    await repo.closePastDays();
    expect(await repo.balance(), 6);
    final today = (await repo.itemsOn(repo.today)).single.task;
    await repo.deleteTask(today);
    expect(await repo.itemsOn(repo.today), isEmpty);
    expect(await repo.balance(), 6);
    nextDay();
    expect((await repo.closePastDays()).missed, 0);
  });

  test('geçmişi olmayan görev tamamen silinir', () async {
    final t = await repo.addTask(task('Deneme'));
    await repo.complete(t);
    await repo.deleteTask(t);
    expect(await repo.balance(), 0);
    expect(await repo.db.query('tasks'), isEmpty);
  });

  test('düzenleme bugünkü kazancı günceller', () async {
    final t = await repo.addTask(task('Ders'));
    await repo.complete(t);
    await repo.updateTask(t.copyWith(difficulty: Difficulty.hard, minutes: 60));
    expect(await repo.balance(), 18);
    // Yarına taşınırsa bugünkü kazanç geri alınır.
    final moved = (await repo.tasksOn(repo.today)).single;
    await repo.updateTask(moved.copyWith(date: '2026-12-08'));
    expect(await repo.balance(), 0);
  });

  test('seri hesaplaması', () async {
    final t = await repo.addTask(task('Su iç', r: Recurrence.daily));
    await repo.complete(t);
    expect(await repo.streak(), 1);
    nextDay();
    await repo.closePastDays();
    await repo.complete(t);
    expect(await repo.streak(), 2);
    nextDay();
    await repo.closePastDays(); // dün tamamlandı
    expect(await repo.streak(), 2); // bugün henüz bitmedi
    nextDay();
    await repo.closePastDays(); // dün kaçırıldı
    expect(await repo.streak(), 0);
  });
}
