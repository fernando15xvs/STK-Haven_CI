import 'dart:io';

import 'package:core/features/faith/data/reflection_journal_repository.dart';
import 'package:core/domain/models/verse.dart';
import 'package:core/domain/models/hive_favorite_verse.dart';
import 'package:test/test.dart';
import 'package:hive/hive.dart';

void main() {
  late Directory directory;
  late Box<dynamic> box;
  late ReflectionJournalRepository repository;
  late Box<HiveFavoriteVerse> favorites;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('reflection_journal_test');
    Hive.init(directory.path);
    box = await Hive.openBox<dynamic>('metadata');
    if (!Hive.isAdapterRegistered(12)) Hive.registerAdapter(HiveFavoriteVerseAdapter());
    favorites = await Hive.openBox<HiveFavoriteVerse>('favorites');
    repository = ReflectionJournalRepository(box, favorites: favorites);
  });

  tearDown(() async {
    await favorites.close();
    await box.close();
    await Hive.close();
    await directory.delete(recursive: true);
  });

  test('saves reflection snapshot and keeps newest first', () async {
    const verse = Verse(book: 'Salmos', chapter: 23, verse: 1, text: 'Texto de prueba');
    await repository.saveVerse(
      verse: verse,
      mood: 'Agradecido',
      createdAt: DateTime(2026, 9, 1, 8),
    );
    await repository.saveVerse(
      verse: verse,
      mood: 'General',
      createdAt: DateTime(2026, 9, 2, 8),
    );

    final entries = repository.getEntries();
    expect(entries, hasLength(2));
    expect(entries.first.mood, 'General');
    expect(entries.first.verseReference, 'Salmos 23:1');
  });

  test('updates personal note without changing reflection snapshot', () async {
    const verse = Verse(book: 'Juan', chapter: 3, verse: 16, text: 'Texto');
    final entries = await repository.saveVerse(
      verse: verse,
      mood: 'Esperanza',
      createdAt: DateTime(2026, 9, 2),
    );
    final id = entries.single.id;

    await repository.updateNote(id, '  Recordar esta idea  ');
    final updated = repository.getEntries().single;
    expect(updated.note, 'Recordar esta idea');
    expect(updated.mood, 'Esperanza');
    expect(updated.verseReference, 'Juan 3:16');
  });

  test('deletes an entry and ignores malformed stored values', () async {
    await box.put(ReflectionJournalRepository.storageKey, [
      {'id': '', 'createdAt': 'bad'},
    ]);
    expect(repository.getEntries(), isEmpty);

    const verse = Verse(book: 'Mateo', chapter: 5, verse: 9, text: 'Texto');
    final entries = await repository.saveVerse(verse: verse, mood: 'General');
    await repository.delete(entries.single.id);
    expect(repository.getEntries(), isEmpty);
  });

  test('concurrent daily saves are idempotent and retain notes', () async {
    const verse = Verse(book: 'Juan', chapter: 3, verse: 16, text: 'Texto');
    final day = DateTime(2026, 11, 30);
    await Future.wait(List.generate(5, (_) => repository.saveVerse(
      verse: verse, mood: 'General', createdAt: day,
    )));
    final entry = repository.getEntries().single;
    await repository.updateNote(entry.id, 'Nota');
    await repository.saveVerse(verse: verse, mood: 'General', createdAt: day);
    expect(repository.getEntries().single.note, 'Nota');
  });

  test('legacy ranges merge without duplicate and deletion does not resurrect', () async {
    final day = DateTime(2026, 10, 10, 8);
    const verse = Verse(book: 'Mateo', chapter: 11, verse: 28, endVerse: 30, text: 'Pasaje');
    final saved = await repository.saveVerse(verse: verse, mood: 'General', createdAt: day);
    await repository.updateNote(saved.single.id, 'Mi nota');
    await favorites.add(HiveFavoriteVerse(id: verse.id, book: verse.book,
      chapter: verse.chapter, verse: verse.verse, text: verse.text, savedAt: day));
    expect(repository.getEntries().single.note, 'Mi nota');
    await repository.delete(saved.single.id);
    expect(repository.getEntries(), isEmpty);
    expect(favorites.values, isEmpty);
    await favorites.add(HiveFavoriteVerse(id: verse.id, book: verse.book,
      chapter: verse.chapter, verse: verse.verse, text: verse.text, savedAt: day));
    expect(ReflectionJournalRepository(box, favorites: favorites).getEntries(), isEmpty);
  });

  test('legacy favorite retains its range and date', () async {
    final day = DateTime(2026, 10, 1, 8);
    await favorites.add(HiveFavoriteVerse(id: 'Mateo-11-28-30', book: 'Mateo',
      chapter: 11, verse: 28, text: 'Pasaje', savedAt: day));
    final entry = repository.getEntries().single;
    expect(entry.verseReference, 'Mateo 11:28-30');
    expect(entry.createdAt, day);
    await repository.updateNote(entry.id, 'Nota');
    expect(ReflectionJournalRepository(box, favorites: favorites).getEntries().single.note, 'Nota');
    expect(favorites.values, isEmpty);
  });

  test('retains more than 180 entries and reader saves once', () async {
    const verse = Verse(book: 'Juan', chapter: 3, verse: 16, text: 'Texto');
    await box.put(ReflectionJournalRepository.storageKey, List.generate(190, (i) =>
      ReflectionJournalEntry(id: 'old-$i', createdAt: DateTime(2025, 1, i+1),
        mood: 'General', verseReference: verse.reference, verseText: verse.text).toMap()));
    await repository.saveVerse(verse: verse, mood: 'General', onceAcrossDays: true);
    expect(repository.getEntries(), hasLength(190));
    await repository.saveVerse(verse: verse, mood: 'General', createdAt: DateTime(2026, 11, 30));
    expect(repository.getEntries(), hasLength(191));
  });
}
