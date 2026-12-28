import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Owns the on-device SQLite database (bookings, payments and settings).
///
/// Tests inject an in-memory [DatabaseFactory] so the real schema and
/// migrations are exercised without touching the device file system.
class AppDatabase {
  AppDatabase({required this.path, DatabaseFactory? factory})
    : _factory = factory ?? databaseFactory;

  static const String databaseName = 'notifyloop.db';
  static const int schemaVersion = 1;

  final String path;
  final DatabaseFactory _factory;

  Database? _db;
  Future<Database>? _opening;

  /// Opens the production database inside Android's databases directory.
  static Future<AppDatabase> openDefault() async {
    final directory = await getDatabasesPath();
    return AppDatabase(path: p.join(directory, databaseName));
  }

  Future<Database> get database {
    final existing = _db;
    if (existing != null) return Future.value(existing);
    return _opening ??= _open();
  }

  Future<Database> _open() async {
    try {
      final db = await _factory.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: schemaVersion,
          // Each AppDatabase owns its connection, so parallel test harnesses
          // using the in-memory path never share one database.
          singleInstance: false,
          onConfigure: _onConfigure,
          onCreate: _onCreate,
        ),
      );
      _db = db;
      return db;
    } catch (_) {
      _opening = null;
      rethrow;
    }
  }

  Future<void> _onConfigure(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON');
  }

  Future<void> _onCreate(Database db, int version) async {
    final batch = db.batch();
    batch.execute('''
      CREATE TABLE bookings (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        client_name TEXT NOT NULL,
        client_phone TEXT,
        event_title TEXT,
        category TEXT NOT NULL,
        event_date INTEGER NOT NULL,
        due_date INTEGER NOT NULL,
        total_price REAL NOT NULL CHECK(total_price > 0),
        notes TEXT NOT NULL DEFAULT '',
        created_at INTEGER NOT NULL,
        updated_at INTEGER NOT NULL
      )
    ''');
    batch.execute('''
      CREATE TABLE payments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        booking_id INTEGER NOT NULL,
        amount REAL NOT NULL CHECK(amount > 0),
        paid_on INTEGER NOT NULL,
        label TEXT NOT NULL,
        note TEXT,
        created_at INTEGER NOT NULL,
        FOREIGN KEY (booking_id) REFERENCES bookings(id) ON DELETE CASCADE
      )
    ''');
    batch.execute('''
      CREATE TABLE settings (
        key TEXT PRIMARY KEY,
        value TEXT NOT NULL
      )
    ''');
    batch.execute(
      'CREATE INDEX idx_bookings_event_date ON bookings(event_date)',
    );
    batch.execute('CREATE INDEX idx_bookings_due_date ON bookings(due_date)');
    batch.execute('CREATE INDEX idx_payments_booking ON payments(booking_id)');
    await batch.commit(noResult: true);
  }

  Future<void> close() async {
    final db = _db;
    _db = null;
    _opening = null;
    if (db != null) {
      await db.close();
    }
  }
}
