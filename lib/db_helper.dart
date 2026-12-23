import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('offline_locations.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(
      path,
      version: 2,
      onCreate: _createDB,
      onUpgrade: _onUpgrade,
    );
  }

  Future _createDB(Database db, int version) async {
    await db.execute('''
CREATE TABLE locations (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  latitude REAL NOT NULL,
  longitude REAL NOT NULL,
  speed REAL NOT NULL,
  task_id INTEGER NOT NULL,
  is_inside INTEGER NOT NULL
)
''');
    await db.execute('''
CREATE TABLE IF NOT EXISTS completed_streets (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  task_id INTEGER NOT NULL,
  street_id INTEGER NOT NULL
)
''');
  }

  Future _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('''
CREATE TABLE IF NOT EXISTS completed_streets (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  task_id INTEGER NOT NULL,
  street_id INTEGER NOT NULL
)
''');
    }
  }

  Future<void> insertLocation(Map<String, dynamic> locationData) async {
    final db = await instance.database;
    await db.insert('locations', locationData);
  }

  Future<List<Map<String, dynamic>>> getUnsyncedLocations() async {
    final db = await instance.database;
    return await db.query('locations');
  }

  Future<void> clearSyncedLocations() async {
    final db = await instance.database;
    await db.delete('locations');
  }

  Future<void> insertCompletedStreet(int taskId, int streetId) async {
    final db = await instance.database;
    await db.insert('completed_streets', {
      'task_id': taskId,
      'street_id': streetId,
    });
  }

  Future<List<Map<String, dynamic>>> getUnsyncedStreets() async {
    final db = await instance.database;
    return await db.query('completed_streets');
  }

  Future<void> clearSyncedStreets() async {
    final db = await instance.database;
    await db.delete('completed_streets');
  }
}
