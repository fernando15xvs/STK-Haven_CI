import 'dart:convert';

import 'package:core/domain/models/verse.dart';
import 'package:core/domain/models/hive_favorite_verse.dart';
import 'package:hive/hive.dart';

class ReflectionJournalEntry {
  final String id;
  final DateTime createdAt;
  final String mood;
  final String verseReference;
  final String verseText;
  final String note;

  const ReflectionJournalEntry({
    required this.id,
    required this.createdAt,
    required this.mood,
    required this.verseReference,
    required this.verseText,
    this.note = '',
  });

  bool matchesVerse(Verse verse) =>
      verseReference == verse.reference && verseText == verse.text.trim();

  bool savedOn(Verse verse, DateTime day) =>
      matchesVerse(verse) && sameDay(createdAt, day);

  static bool sameDay(DateTime a, DateTime b) {
    final localA = a.toLocal();
    final localB = b.toLocal();
    return localA.year == localB.year && localA.month == localB.month &&
        localA.day == localB.day;
  }

  ReflectionJournalEntry copyWith({String? note}) => ReflectionJournalEntry(
        id: id,
        createdAt: createdAt,
        mood: mood,
        verseReference: verseReference,
        verseText: verseText,
        note: note ?? this.note,
      );

  Map<String, dynamic> toMap() => {
        'id': id,
        'createdAt': createdAt.toIso8601String(),
        'mood': mood,
        'verseReference': verseReference,
        'verseText': verseText,
        'note': note,
      };

  static ReflectionJournalEntry? fromMap(dynamic value) {
    if (value is! Map) return null;
    final map = Map<String, dynamic>.from(value);
    final id = map['id']?.toString().trim() ?? '';
    final reference = map['verseReference']?.toString().trim() ?? '';
    final text = map['verseText']?.toString().trim() ?? '';
    final createdAt = DateTime.tryParse(map['createdAt']?.toString() ?? '');
    if (id.isEmpty || reference.isEmpty || text.isEmpty || createdAt == null) {
      return null;
    }
    return ReflectionJournalEntry(
      id: id,
      createdAt: createdAt,
      mood: map['mood']?.toString().trim().isNotEmpty == true
          ? map['mood'].toString().trim()
          : 'General',
      verseReference: reference,
      verseText: text,
      note: map['note']?.toString().trim() ?? '',
    );
  }
}

class ReflectionJournalRepository {
  static const storageKey = 'faith_reflection_journal_v1';
  static const _importMarker = 'legacyFavoriteImported';

  final Box<dynamic> _box;
  final Box<HiveFavoriteVerse>? _favorites;
  Future<void> _pending = Future<void>.value();

  ReflectionJournalRepository(this._box, {Box<HiveFavoriteVerse>? favorites})
      : _favorites = favorites;

  List<dynamic> _raw() {
    final raw = _box.get(storageKey);
    return raw is List ? List<dynamic>.of(raw) : <dynamic>[];
  }

  Set<String> _imported(List<dynamic> raw) => raw
      .whereType<Map>()
      .map((map) => map[_importMarker])
      .whereType<String>()
      .toSet();

  String _legacyIdentity(HiveFavoriteVerse favorite) =>
      jsonEncode([favorite.id, favorite.savedAt.toIso8601String()]);

  Verse _legacyVerse(HiveFavoriteVerse favorite) {
    final prefix = '${favorite.book}-${favorite.chapter}-${favorite.verse}-';
    final end = favorite.id.startsWith(prefix)
        ? int.tryParse(favorite.id.substring(prefix.length))
        : null;
    return Verse(
      book: favorite.book, chapter: favorite.chapter, verse: favorite.verse,
      endVerse: end != null && end > favorite.verse ? end : null,
      text: favorite.text,
    );
  }

  List<ReflectionJournalEntry> _merged(List<dynamic> raw) {
    final entries = raw.map(ReflectionJournalEntry.fromMap)
        .whereType<ReflectionJournalEntry>().toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final imported = _imported(raw);
    final deduped = <String, ReflectionJournalEntry>{};
    for (final entry in entries) {
      deduped.putIfAbsent(entry.id, () => entry);
    }
    for (final favorite in _favorites?.values ?? <HiveFavoriteVerse>[]) {
      if (favorite.text.trim().isEmpty || favorite.book.trim().isEmpty) continue;
      final identity = _legacyIdentity(favorite);
      if (imported.contains(identity)) continue;
      final verse = _legacyVerse(favorite);
      if (deduped.values.any((entry) =>
          entry.savedOn(verse, favorite.savedAt))) {
        continue;
      }
      final id = 'legacy-favorite:$identity';
      deduped.putIfAbsent(id, () => ReflectionJournalEntry(
        id: id, createdAt: favorite.savedAt, mood: 'General',
        verseReference: verse.reference, verseText: favorite.text.trim(),
      ));
    }
    return deduped.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  List<ReflectionJournalEntry> getEntries() =>
      List.unmodifiable(_merged(_raw()));

  Future<T> _serialize<T>(Future<T> Function() operation) {
    final result = _pending.then((_) => operation());
    _pending = result.then<void>((_) {}, onError: (Object _, StackTrace __) {});
    return result;
  }

  Future<List<ReflectionJournalEntry>> saveVerse({
    required Verse verse,
    required String mood,
    DateTime? createdAt,
    bool onceAcrossDays = false,
  }) => _serialize(() async {
    final timestamp = createdAt ?? DateTime.now();
    final next = getEntries().toList();
    if (!next.any((entry) => onceAcrossDays
        ? entry.matchesVerse(verse) : entry.savedOn(verse, timestamp))) {
      next.insert(0, ReflectionJournalEntry(
        id: '${timestamp.toIso8601String()}_${verse.id}',
        createdAt: timestamp,
        mood: mood.trim().isEmpty ? 'General' : mood.trim(),
        verseReference: verse.reference,
        verseText: verse.text.trim(),
      ));
    }
    return _write(next);
  });

  Future<List<ReflectionJournalEntry>> updateNote(String id, String note) =>
      _serialize(() async {
        final next = getEntries().map((entry) => entry.id == id.trim()
            ? entry.copyWith(note: note.trim()) : entry).toList();
        return _write(next);
      });

  Future<List<ReflectionJournalEntry>> delete(String id) =>
      _serialize(() async {
        final next = getEntries().where((entry) => entry.id != id.trim()).toList();
        return _write(next);
      });

  Future<List<ReflectionJournalEntry>> _write(
      List<ReflectionJournalEntry> entries) async {
    final favorites = _favorites;
    final oldKeys = favorites?.keys.toList() ?? <dynamic>[];
    final imported = _imported(_raw());
    final migratedKeys = <dynamic>[];
    for (final key in oldKeys) {
      final favorite = favorites?.get(key);
      if (favorite == null || favorite.text.trim().isEmpty ||
          favorite.book.trim().isEmpty) continue;
      imported.add(_legacyIdentity(favorite));
      migratedKeys.add(key);
    }
    entries.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    // Commit journal and receipts together before cleaning legacy favorites.
    await _box.put(storageKey, [
      ...entries.map((entry) => entry.toMap()),
      ...imported.map((identity) => <String, dynamic>{_importMarker: identity}),
    ]);
    await _box.flush();
    if (favorites != null && migratedKeys.isNotEmpty) {
      try {
        await favorites.deleteAll(migratedKeys);
      } catch (_) {
        // Receipts prevent duplicates; cleanup is retried on next mutation.
      }
    }
    return List.unmodifiable(entries);
  }
}
