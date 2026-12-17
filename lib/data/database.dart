import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

const dbVersion = 4;

/// Telefon içindeki yerel SQLite dosyasını açar. Sunucu yoktur.
/// [version] sadece testlerde eski sürümden yükseltmeyi denemek için verilir.
Future<Database> openMintoDb(
    {DatabaseFactory? factory, String? path, int version = dbVersion}) async {
  final f = factory ?? databaseFactory;
  final dbPath = path ?? p.join(await f.getDatabasesPath(), 'minto.db');
  return f.openDatabase(
    dbPath,
    options: OpenDatabaseOptions(
      version: version,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, version) async {
        await _createV1(db);
        if (version >= 2) await _upgradeToV2(db);
        if (version >= 3) await _upgradeToV3(db);
        if (version >= 4) await _upgradeToV4(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) await _upgradeToV2(db);
        if (oldVersion < 3 && newVersion >= 3) await _upgradeToV3(db);
        if (oldVersion < 4 && newVersion >= 4) await _upgradeToV4(db);
      },
    ),
  );
}

Future<void> _createV1(Database db) async {
  await db.execute('''
    CREATE TABLE tasks (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      title TEXT NOT NULL,
      difficulty INTEGER NOT NULL,
      minutes INTEGER NOT NULL,
      credit INTEGER NOT NULL,
      recurrence TEXT NOT NULL,
      weekdays TEXT NOT NULL DEFAULT '',
      date TEXT NOT NULL,
      original_date TEXT,
      end_date TEXT,
      created_at TEXT NOT NULL
    )''');
  await db.execute('''
    CREATE TABLE completions (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      task_id INTEGER NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
      date TEXT NOT NULL,
      status TEXT NOT NULL,
      credit_delta INTEGER NOT NULL,
      minutes INTEGER NOT NULL,
      at TEXT NOT NULL,
      UNIQUE(task_id, date)
    )''');
  await db.execute('CREATE INDEX idx_completions_date ON completions(date)');
  // Her kredi hareketi nedeniyle birlikte burada tutulur.
  await db.execute('''
    CREATE TABLE ledger (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      date TEXT NOT NULL,
      delta INTEGER NOT NULL,
      reason TEXT NOT NULL,
      task_id INTEGER,
      completion_id INTEGER REFERENCES completions(id) ON DELETE CASCADE,
      at TEXT NOT NULL
    )''');
  await db.execute(
      'CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT NOT NULL)');
}

/// 2. sürüm: görev saati ve hatırlatma, uzun süreli görevler, günlük.
Future<void> _upgradeToV2(Database db) async {
  await db.execute('ALTER TABLE tasks ADD COLUMN time TEXT');
  await db.execute(
      "ALTER TABLE tasks ADD COLUMN reminder TEXT NOT NULL DEFAULT 'none'");
  await db.execute('ALTER TABLE ledger ADD COLUMN kind TEXT');
  await db.execute('ALTER TABLE ledger ADD COLUMN long_task_id INTEGER');
  await db.execute('ALTER TABLE ledger ADD COLUMN milestone_id INTEGER');
  await db.execute('''
    CREATE TABLE long_tasks (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      title TEXT NOT NULL,
      note TEXT NOT NULL DEFAULT '',
      deadline TEXT NOT NULL,
      created_date TEXT NOT NULL,
      completed_date TEXT
    )''');
  await db.execute('''
    CREATE TABLE milestones (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      long_task_id INTEGER NOT NULL REFERENCES long_tasks(id) ON DELETE CASCADE,
      title TEXT NOT NULL,
      difficulty INTEGER NOT NULL,
      minutes INTEGER NOT NULL,
      sort INTEGER NOT NULL DEFAULT 0,
      done_date TEXT,
      done_minutes INTEGER
    )''');
  await db.execute('''
    CREATE TABLE journal (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      date TEXT NOT NULL,
      text TEXT NOT NULL,
      created_at TEXT NOT NULL
    )''');
  await db.execute('CREATE INDEX idx_journal_date ON journal(date)');
}

/// 3. sürüm: kredi ile alınan bahçe bitkileri ve kendi ödüllerin; uzun
/// görev ve adımlarda "başarısız" işareti.
Future<void> _upgradeToV3(Database db) async {
  await db.execute('ALTER TABLE long_tasks ADD COLUMN failed_date TEXT');
  await db.execute('ALTER TABLE milestones ADD COLUMN failed_date TEXT');
  await db.execute('''
    CREATE TABLE garden (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      species TEXT NOT NULL,
      plot INTEGER NOT NULL UNIQUE,
      planted_at TEXT NOT NULL
    )''');
  await db.execute('''
    CREATE TABLE rewards (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      title TEXT NOT NULL,
      price INTEGER NOT NULL
    )''');
}

/// 4. sürüm: bahçenin yerini tek tek yetiştirilen ağaçlar aldı. Bahçeye
/// harcanan kredi geri verilir.
Future<void> _upgradeToV4(Database db) async {
  await refundGarden(db);
  await db.execute('DROP TABLE garden');
  await db.execute('''
    CREATE TABLE trees (
      id INTEGER PRIMARY KEY AUTOINCREMENT,
      kind TEXT NOT NULL,
      seed INTEGER NOT NULL,
      golden INTEGER NOT NULL DEFAULT 0,
      stage INTEGER NOT NULL,
      paid_at TEXT NOT NULL,
      planted_date TEXT NOT NULL,
      finished_date TEXT
    )''');
}

/// Eski bahçe alışverişlerini defterden siler (yedekten de gelebilirler).
Future<void> refundGarden(DatabaseExecutor db) =>
    db.delete('ledger', where: "kind = 'spend' AND reason LIKE 'Bahçe: %'");
