import 'package:flutter_test/flutter_test.dart';
import 'package:minto/core/credit.dart';
import 'package:minto/core/dates.dart';
import 'package:minto/core/report.dart';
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
    await repo.closePastDays();
  });

  tearDown(() => repo.db.close());

  void nextDay([int n = 1]) => now = now.add(Duration(days: n));

  Task task(String title,
          {Recurrence r = Recurrence.once, int m = 30, String? date}) =>
      Task(
          title: title,
          difficulty: Difficulty.medium,
          minutes: m,
          recurrence: r,
          date: date ?? repo.today);

  group('başka günleri görme', () {
    test('yarına eklenen görev yarın görünür, bugün görünmez', () async {
      final tomorrow = addDaysKey(repo.today, 1);
      await repo.addTask(task('Yarınki', date: tomorrow));
      expect(await repo.dayItems(repo.today), isEmpty);
      final items = await repo.dayItems(tomorrow);
      expect(items.single.task.title, 'Yarınki');
      expect(items.single.completion, isNull);
    });

    test('dün yapılan ve kaçırılan görevler dün görünür', () async {
      final a = await repo.addTask(task('Yapıldı'));
      await repo.addTask(task('Kaçtı'));
      await repo.addTask(task('Her gün', r: Recurrence.daily));
      await repo.complete(a, minutes: 45);
      final day = repo.today;
      nextDay();
      await repo.closePastDays();
      final items = await repo.dayItems(day);
      expect(items.map((i) => i.task.title),
          ['Yapıldı', 'Kaçtı', 'Her gün']);
      expect(items[0].isDone, isTrue);
      expect(items[0].completion!.minutes, 45);
      // Tek seferlik kaçırılan görev bugüne taşındı ama dünkü kaydı duruyor.
      expect(items[1].completion!.status, CompletionStatus.missed);
      expect(items[2].completion!.status, CompletionStatus.missed);
      expect(await repo.netOn(day), 6 - 3 - 3);
      expect((await repo.dayItems(repo.today)).map((i) => i.task.title),
          containsAll(['Kaçtı', 'Her gün']));
    });

    test('günün adımları ve notları', () async {
      final lt = await repo.addLongTask(LongTask(
          title: 'Kitap', deadline: '2026-12-20', createdDate: repo.today));
      await repo.addMilestone(Milestone(
          longTaskId: lt.id!,
          title: 'Bölüm 1',
          difficulty: Difficulty.hard,
          minutes: 60));
      final m = (await repo.longTasks()).single.milestones.single;
      await repo.completeMilestone(m, minutes: 80);
      await repo.addJournal('Bugün 40 sayfa');
      final steps = await repo.stepsDoneOn(repo.today);
      expect(steps.single.longTaskTitle, 'Kitap');
      expect(steps.single.minutes, 80);
      expect(steps.single.credit, 18);
      expect((await repo.journalOn(repo.today)).single.text, 'Bugün 40 sayfa');
      expect(await repo.journalOn('2026-12-06'), isEmpty);
    });
  });

  test('haftalık rapor süreleri ve kredileri toplar', () async {
    final a = await repo.addTask(task('A', m: 60)); // 12 kredi
    await repo.addTask(task('B', m: 30)); // 6 kredi, kaçacak
    await repo.complete(a, minutes: 90);
    final monday = repo.today;
    nextDay();
    await repo.closePastDays(); // B kaçırıldı: -3, yarına taşındı
    final stats = await repo.stats(monday, '2026-12-13');
    expect(stats.length, 7);
    final mon = stats.first;
    expect(mon.doneCount, 1);
    expect(mon.doneMinutes, 90);
    expect(mon.missedCount, 1);
    expect(mon.missedMinutes, 30);
    expect(mon.earned, 12);
    expect(mon.lost, -missPenalty(6));
    expect(mon.net, 12 - 3);
    expect(stats[1].isEmpty, isTrue);
    expect(stats.last.day, '2026-12-13');
  });

  group('gün sonu bildirimi', () {
    test('görev yoksa bildirim yok', () {
      expect(dailyReportText(const []), isNull);
    });

    test('kalan görevleri ve olası cezayı yazar', () async {
      final a = await repo.addTask(task('Koşu', m: 60));
      await repo.addTask(task('Kitap'));
      await repo.addTask(task('İngilizce', m: 20));
      await repo.complete(a, minutes: 50);
      final r = dailyReportText(await repo.itemsOn(repo.today))!;
      expect(r.$1, 'Gün sonu: 1/3 görev · 50 dk · +12');
      expect(r.$2,
          'Yapılan (1): Koşu\nKalan (2): Kitap, İngilizce — yapılmazsa −5 kredi');
    });

    test('hepsi bittiyse tebrik eder', () async {
      final a = await repo.addTask(task('Koşu', m: 90));
      await repo.complete(a);
      final r = dailyReportText(await repo.itemsOn(repo.today))!;
      expect(r.$1, 'Gün tamam: 1/1 görev · 1 sa 30 dk · +18');
      expect(r.$2, 'Yapılan (1): Koşu');
    });

    test('hiç işaretlenmediyse ve ileri günler için', () async {
      await repo.addTask(task('Kitap'));
      final items = await repo.itemsOn(repo.today);
      expect(dailyReportText(items)!.$2,
          'Kalan (1): Kitap — yapılmazsa −3 kredi\nHenüz hiçbirini işaretlemedin.');
      expect(dailyReportText(items, current: false)!.$1,
          'Gün sonu: 1 görev planlıydı');
    });
  });

  group('günlük etiketleri', () {
    JournalEntry note(String text) =>
        JournalEntry(date: '2026-12-07', text: text, createdAt: '2026-12-07T10:00:00');

    test('büyük küçük harf ayrı etiket sayılmaz', () {
      expect(JournalEntry.tagKey('#Spor'), JournalEntry.tagKey('#spor'));
      expect(JournalEntry.tagKey('#IŞIK'), JournalEntry.tagKey('#ışık'));
      expect(JournalEntry.tagKey('#İdea'), JournalEntry.tagKey('#idea'));
      expect(JournalEntry.tagKey('#Spor'), isNot(JournalEntry.tagKey('#sporcu')));
    });

    test('bir notta aynı etiket bir kez görünür', () {
      expect(note('Koşu #Spor sonra #spor ve #SPOR #kitap').uniqueTags,
          ['#Spor', '#kitap']);
    });
  });

  test('gün sonu bildirimi İngilizce yazılır', () async {
    final a = await repo.addTask(task('Run', m: 60));
    await repo.addTask(task('Read'));
    await repo.complete(a, minutes: 45);
    setLanguage('en');
    final r = dailyReportText(await repo.itemsOn(repo.today))!;
    expect(r.$1, 'Day summary: 1/2 tasks · 45 min · +12');
    expect(r.$2, 'Done (1): Run\nLeft (1): Read — −3 credits if not done');
    setLanguage('tr');
  });

  test('gün sonu bildirimi adım ve notları da sayar', () async {
    final a = await repo.addTask(task('Koşu', m: 30));
    await repo.complete(a);
    final r = dailyReportText(
      await repo.itemsOn(repo.today),
      steps: [DoneStep(title: 'Bölüm 1', longTaskTitle: 'Kitap', minutes: 40, credit: 8)],
      notes: 2,
    )!;
    expect(r.$1, 'Gün tamam: 1/1 görev · 1 sa 10 dk · +14');
    expect(r.$2,
        'Yapılan (1): Koşu\nUzun görev adımı: 1 (40 dk)\nGünlük: 2 not');
  });

  group('yedekleme', () {
    test('dışa aktarılan veri geri yüklenince aynısı olur', () async {
      final a = await repo.addTask(task('Koşu', r: Recurrence.daily));
      await repo.complete(a);
      await repo.addJournal('Not #etiket');
      final lt = await repo.addLongTask(LongTask(
          title: 'Proje', deadline: '2026-12-20', createdDate: repo.today));
      await repo.addMilestone(Milestone(
          longTaskId: lt.id!,
          title: 'Adım',
          difficulty: Difficulty.easy,
          minutes: 30));
      final backup = await repo.exportData();
      final balance = await repo.balance();

      // Veri değişir, sonra yedek geri yüklenir.
      await repo.deleteJournal((await repo.journal()).single);
      await repo.addTask(task('Sonradan'));
      await repo.importData(backup);

      expect(await repo.balance(), balance);
      expect((await repo.journal()).single.text, 'Not #etiket');
      expect((await repo.tasksOn(repo.today)).map((t) => t.title), ['Koşu']);
      expect((await repo.itemsOn(repo.today)).single.isDone, isTrue);
      expect((await repo.longTasks()).single.milestones.single.title, 'Adım');
      // Geri yüklenen veriyle çalışmaya devam edilebilir.
      final b = await repo.addTask(task('Yeni'));
      expect(b.id, greaterThan(a.id!));
    });

    test('bozuk ya da yeni sürüm yedek reddedilir, veri bozulmaz', () async {
      await repo.addTask(task('Kalsın'));
      expect(() => repo.importData({'app': 'baska'}), throwsFormatException);
      expect(
          () => repo.importData(
              {'app': 'minto', 'version': dbVersion + 1, 'tables': {}}),
          throwsFormatException);
      expect((await repo.tasksOn(repo.today)).single.title, 'Kalsın');
    });
  });
}
