import 'dart:io';

import 'package:core/features/exercises/data/exercise_favorites_repository.dart';
import 'package:test/test.dart';
import 'package:hive/hive.dart';

void main() {
  late Directory tempDirectory;
  late Box<dynamic> box;

  setUpAll(() async {
    tempDirectory = await Directory.systemTemp.createTemp('stk_haven_favorites_');
    Hive.init(tempDirectory.path);
    box = await Hive.openBox<dynamic>('exercise_favorites_test');
  });

  tearDown(() async {
    await box.clear();
  });

  tearDownAll(() async {
    await Hive.close();
    if (await tempDirectory.exists()) {
      await tempDirectory.delete(recursive: true);
    }
  });

  group('ExerciseFavoritesRepository', () {
    test('returns an empty set when no favorites are stored', () {
      final repository = ExerciseFavoritesRepository(box);

      expect(repository.getFavoriteIds(), isEmpty);
    });

    test('normalizes stored favorite exercise ids', () async {
      await box.put(
        ExerciseFavoritesRepository.storageKey,
        ['bench', ' bench ', '', 'row', 'bench', 42],
      );
      final repository = ExerciseFavoritesRepository(box);

      expect(repository.getFavoriteIds(), {'bench', 'row'});
    });

    test('atomic toggles and sets retain changes from distinct repository wrappers', () async {
      final first = ExerciseFavoritesRepository(box);
      final second = ExerciseFavoritesRepository(box);
      await Future.wait([
        first.toggleFavorite('alpha'),
        second.toggleFavorite('beta'),
        first.setFavorite(' gamma ', true),
      ]);
      expect(first.getFavoriteIds(), {'alpha', 'beta', 'gamma'});
      await Future.wait([
        first.toggleFavorite('alpha'),
        second.toggleFavorite('alpha'),
        second.setFavorite('beta', false),
      ]);
      expect(second.getFavoriteIds(), {'alpha', 'gamma'});
      expect(box.get(ExerciseFavoritesRepository.storageKey), ['alpha', 'gamma']);
    });

    test('stores a deterministic unique favorite id list', () async {
      final repository = ExerciseFavoritesRepository(box);

      await repository.saveFavoriteIds({'row', 'bench', ' '});

      expect(
        box.get(ExerciseFavoritesRepository.storageKey),
        ['bench', 'row'],
      );
      expect(repository.getFavoriteIds(), {'bench', 'row'});
    });
  });
}
