import 'dart:io';

import 'package:core/features/habits/application/study_resource_catalog.dart';
import 'package:core/features/habits/data/study_resource_bookmark_repository.dart';
import 'package:test/test.dart';
import 'package:hive/hive.dart';
import 'package:core/features/workout/data/workout_operation_guard.dart';

void main() {
  test('catalog exposes only entries with explicit source and license', () {
    expect(StudyResourceCatalog.resources, isNotEmpty);
    for (final resource in StudyResourceCatalog.resources) {
      expect(resource.source.trim(), isNotEmpty);
      expect(resource.licenseName.trim(), isNotEmpty);
    }
  });

  test('catalog search matches title author source license and topic', () {
    expect(
      StudyResourceCatalog.search('reina').single.id,
      'rv1909',
    );
    expect(
      StudyResourceCatalog.search('personal').map((r) => r.id),
      contains('personal_notes'),
    );
    expect(
      StudyResourceCatalog.search('planes').map((r) => r.id),
      contains('stk_study_plans'),
    );
  });

  group('StudyResourceBookmarkRepository', () {
    late Directory temp;
    late Box<dynamic> box;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('study_resource_marks_');
      Hive.init(temp.path);
      box = await Hive.openBox<dynamic>('marks');
    });

    tearDown(() async {
      await Hive.close();
      await temp.delete(recursive: true);
    });

    test('bookmark writes from separate wrappers share an admission queue', () async {
      final first=StudyResourceBookmarkRepository(box);
      final second=StudyResourceBookmarkRepository(box);
      await Future.wait([first.setBookmarked('a',true),second.setBookmarked('b',true)]);
      expect(first.getBookmarks(),{'a','b'});
      WorkoutOperationGuard.restoreInProgress=true;
      try {
        await expectLater(first.setBookmarked('c',true),throwsStateError);
      } finally {
        WorkoutOperationGuard.restoreInProgress=false;
      }
      expect(second.getBookmarks(),{'a','b'});
    });

    test('bookmarks are local and removable', () async {
      final repository = StudyResourceBookmarkRepository(box);
      await repository.setBookmarked('rv1909', true);
      expect(repository.getBookmarks(), {'rv1909'});
      await repository.setBookmarked('rv1909', false);
      expect(repository.getBookmarks(), isEmpty);
    });
  });
}
