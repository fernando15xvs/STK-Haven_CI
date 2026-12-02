import 'package:core/features/faith/data/bible_database.dart';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import 'package:core/features/faith/data/bible_public_domain_source.dart';

class MobileBibleDatabase implements BibleDatabaseBackend, BibleNumberedVerseBackend {
  static final MobileBibleDatabase instance = MobileBibleDatabase._init();
  static Database? _database;
  Future<bool>? _initialization;

  MobileBibleDatabase._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('biblia_v4.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);
    return openDatabase(path, version: 1, onCreate: _createDB);
  }

  Future<void> _createDB(Database db, int version) async {
    await db.execute('''
      CREATE TABLE versiculos (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        libro TEXT,
        capitulo INTEGER,
        versiculo INTEGER,
        texto TEXT
      )
    ''');
    await db.execute('CREATE INDEX idx_libro ON versiculos(libro)');
    await db.execute(
      'CREATE INDEX idx_libro_capitulo ON versiculos(libro, capitulo)',
    );
  }

  Future<bool> initializeDatabaseFromInternet(
    Function(String) onStatusChange,
  ) {
    return _initialization ??= _initialize(onStatusChange).whenComplete(() {
      _initialization = null;
    });
  }

  Future<bool> _initialize(Function(String) onStatusChange) async {
    try {
      final db = await instance.database;
      // Older builds could leave a partly populated database after an interrupted
      // import. Preserve complete caches; retry incomplete ones transactionally.
      final bookCount = Sqflite.firstIntValue(
        await db.rawQuery('SELECT COUNT(DISTINCT libro) FROM versiculos'),
      );
      final lastVerse = Sqflite.firstIntValue(await db.rawQuery(
        'SELECT COUNT(*) FROM versiculos WHERE libro = ? AND capitulo = ? AND versiculo = ?',
        ['Apocalipsis', 22, 21],
      ));
      final duplicates = await db.rawQuery(
        'SELECT 1 FROM versiculos GROUP BY libro, capitulo, versiculo HAVING COUNT(*) > 1 LIMIT 1',
      );
      if (bookCount == 66 && lastVerse == 1 && duplicates.isEmpty) return true;

      final rows = await BiblePublicDomainSource.loadAll(
        onStatusChange: onStatusChange,
      );
      if (rows.map((row) => row.book).toSet().length != 66 ||
          !rows.any((row) => row.book == 'Apocalipsis' && row.chapter == 22 && row.verse == 21)) {
        throw StateError('La fuente bíblica está incompleta.');
      }
      onStatusChange('Guardando ${BiblePublicDomainSource.translationName}…');
      await db.transaction((txn) async {
        await txn.delete('versiculos');
        var batch = txn.batch();
        var batchCount = 0;
        for (final row in rows) {
          batch.insert('versiculos', {
            'libro': row.book,
            'capitulo': row.chapter,
            'versiculo': row.verse,
            'texto': row.text,
          });
          if (++batchCount >= 1000) {
            await batch.commit(noResult: true);
            batch = txn.batch();
            batchCount = 0;
          }
        }
        if (batchCount > 0) await batch.commit(noResult: true);
      });
      return true;
    } catch (error) {
      debugPrint('Error opening Bible database: $error');
      return false;
    }
  }

  @override
  Future<List<Map<String, Object?>>> getNumberedVersesRaw(
    String book, int chapter,
  ) async {
    final db = await instance.database;
    return db.query(
      'versiculos',
      columns: ['versiculo', 'texto'],
      where: 'libro = ? AND capitulo = ?',
      whereArgs: [book, chapter],
      orderBy: 'versiculo ASC',
    );
  }

  Future<List<String>> getBooks() async {
    final db = await instance.database;
    final result = await db.rawQuery(
      'SELECT DISTINCT libro FROM versiculos ORDER BY id ASC',
    );
    return result.map((e) => e['libro'] as String).toList();
  }

  Future<List<int>> getChapters(String libro) async {
    final db = await instance.database;
    final result = await db.rawQuery(
      'SELECT DISTINCT capitulo FROM versiculos WHERE libro = ? ORDER BY capitulo ASC',
      [libro],
    );
    return result.map((e) => e['capitulo'] as int).toList();
  }

  Future<List<String>> getVersesRaw(String libro, int capitulo) async {
    final db = await instance.database;
    final result = await db.query(
      'versiculos',
      columns: ['texto'],
      where: 'libro = ? AND capitulo = ?',
      whereArgs: [libro, capitulo],
      orderBy: 'versiculo ASC',
    );
    return result.map((e) => e['texto'] as String).toList();
  }

  Future<List<Map<String, Object?>>> getRandomVersesRaw(int count) async {
    if (count < 1 || count > 48) throw ArgumentError.value(count);
    final db = await instance.database;
    return db.rawQuery(
      'SELECT libro, capitulo, versiculo, texto FROM versiculos '
      "WHERE trim(texto) <> '' GROUP BY libro, capitulo, versiculo "
      'ORDER BY RANDOM() LIMIT ?',
      [count],
    );
  }

  Future<Map<String, Object?>?> getRandomVerseRaw(List<String> keywords) async {
    final db = await instance.database;
    List<Map<String, Object?>> result;

    if (keywords.isEmpty) {
      result = await db.rawQuery(
        'SELECT * FROM versiculos ORDER BY RANDOM() LIMIT 1',
      );
    } else {
      final whereClause = List.filled(
        keywords.length,
        'LOWER(texto) LIKE ?',
      ).join(' OR ');
      final arguments = keywords
          .map((keyword) => '%${keyword.toLowerCase()}%')
          .toList();
      result = await db.rawQuery(
        'SELECT * FROM versiculos WHERE $whereClause ORDER BY RANDOM() LIMIT 1',
        arguments,
      );

      if (result.isEmpty) {
        result = await db.rawQuery(
          'SELECT * FROM versiculos ORDER BY RANDOM() LIMIT 1',
        );
      }
    }

    return result.isEmpty ? null : result.first;
  }
}
