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
      onUpgrade: _upgradeDB,
    );
  }

  Future<void> _createDB(Database db, int version) async {
    await db.execute('''
CREATE TABLE locations (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  latitude REAL NOT NULL,
  longitude REAL NOT NULL,
  speed REAL NOT NULL,
  task_id INTEGER NOT NULL,
  is_inside INTEGER NOT NULL,
  timestamp TEXT
)
''');
  }

  Future<void> _upgradeDB(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('ALTER TABLE locations ADD COLUMN timestamp TEXT');
    }
  }

  Future<void> insertLocation(Map<String, dynamic> locationData) async {
    final db = await instance.database;
    final data = Map<String, dynamic>.from(locationData);
    data.putIfAbsent('timestamp', () => DateTime.now().toIso8601String());
    await db.insert('locations', data);
  }

  Future<List>> getUnsyncedLocations() async {
    final db = await instance.database;
    return await db.query('locations', orderBy: 'id ASC');
  }

  Future<void> clearSyncedLocationsByIds(List<int> ids) async {
    if (ids.isEmpty) return;
    final db = await instance.database;
    final placeholders = List.filled(ids.length, '?').join(',');
    await db.delete(
      'locations',
      where: 'id IN ($placeholders)',
      whereArgs: ids,
    );
  }

  // Eski çağrılarla uyumluluk için bırakıldı
  Future<void> clearSyncedLocations() async {
    final db = await instance.database;
    await db.delete('locations');
  }
}
