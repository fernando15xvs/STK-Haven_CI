import 'dart:io';

import 'package:core/domain/models/habit_task.dart';
import 'package:core/domain/models/private_journal_entry.dart';
import 'package:core/features/habits/data/habit_task_repository.dart';
import 'package:test/test.dart';
import 'package:hive/hive.dart';
import 'package:core/features/workout/data/workout_operation_guard.dart';

void main() {
  late Directory tempDirectory;
  late Box<dynamic> box;

  setUpAll(() async {
    tempDirectory =
        await Directory.systemTemp.createTemp('stk_haven_habit_tasks_');
    Hive.init(tempDirectory.path);
    box = await Hive.openBox<dynamic>('habit_tasks_repository_test');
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

  group('HabitTaskRepository', () {
    final now = DateTime(2026, 9, 24, 9);

    HabitTask task(String id, {bool archived = false}) => HabitTask(
          id: id,
          title: 'Tarea $id',
          createdAt: now,
          updatedAt: now,
          archived: archived,
        );

    test('stores and loads tasks without Hive adapters', () async {
      final repository = HabitTaskRepository(box);

      await repository.saveTask(task('a'));
      await repository.saveTask(task('b'));

      expect(repository.getTasks().map((item) => item.id).toSet(), {'a', 'b'});
      expect(repository.getTask('a')?.title, 'Tarea a');
    });

    test('archived tasks are hidden unless explicitly requested', () async {
      final repository = HabitTaskRepository(box);
      await repository.saveTask(task('active'));
      await repository.saveTask(task('archived', archived: true));

      expect(repository.getTasks().map((item) => item.id), ['active']);
      expect(
        repository.getTasks(includeArchived: true).map((item) => item.id).toSet(),
        {'active', 'archived'},
      );
    });

    test('completion history is filterable by task', () async {
      final repository = HabitTaskRepository(box);
      await repository.saveCompletion(
        HabitTaskCompletion(
          id: 'c1',
          taskId: 'a',
          completedAt: now,
          minutesSpent: 10,
        ),
      );
      await repository.saveCompletion(
        HabitTaskCompletion(
          id: 'c2',
          taskId: 'b',
          completedAt: now.add(const Duration(hours: 1)),
        ),
      );

      final a = repository.getCompletions(taskId: 'a');

      expect(a, hasLength(1));
      expect(a.single.id, 'c1');
      expect(a.single.minutesSpent, 10);
    });

    test('legacy migration copies distinct note versions without replacing user edits',(){
      final old=PrivateJournalEntry(id:'legacy:c',createdAt:now,kind:'Registro anterior',text:'Original editado');
      final source=HabitTaskCompletion(id:'c',taskId:'a',completedAt:now,note:'Registro nuevo');
      final merged=HabitTaskRepository.mergePrivateNotes([old],[source]);
      expect(merged.map((e)=>e.text).toSet(),{'Original editado','Registro nuevo'});
      final retried=HabitTaskRepository.mergePrivateNotes(merged,[source]);
      expect(retried.map((e)=>e.id).toList(),merged.map((e)=>e.id).toList());
      expect(retried.first.text,old.text);
    });

    test('private note redaction compares the copied note and preserves newer fields', () async {
      final repository=HabitTaskRepository(box);
      await repository.saveTask(task('a'));
      final old=HabitTaskCompletion(id:'c',taskId:'a',completedAt:now,note:'Anterior');
      await repository.saveCompletion(old);
      await repository.saveCompletion(HabitTaskCompletion(id:'c',taskId:'a',completedAt:now,
        minutesSpent:12,note:'Nueva'));
      final epoch=WorkoutOperationGuard.captureStorageEpoch();
      expect(await repository.redactPrivateNoteIfUnchanged(old,storageEpoch:epoch),isFalse);
      final current=repository.getCompletions().single;
      expect(current.note,'Nueva');
      expect(await repository.redactPrivateNoteIfUnchanged(current,storageEpoch:epoch),isTrue);
      expect(repository.getCompletions().single.note,isEmpty);
      expect(repository.getCompletions().single.minutesSpent,12);
    });

    test('a completion copied before storage replacement cannot redact the new dataset', () async {
      final repository=HabitTaskRepository(box);
      await repository.saveTask(task('a'));
      final old=HabitTaskCompletion(id:'c',taskId:'a',completedAt:now,note:'Registro');
      await repository.saveCompletion(old);
      final epoch=WorkoutOperationGuard.captureStorageEpoch();
      WorkoutOperationGuard.restoreInProgress=true;
      WorkoutOperationGuard.restoreInProgress=false;
      await expectLater(repository.redactPrivateNoteIfUnchanged(old,storageEpoch:epoch),throwsStateError);
      expect(repository.getCompletions().single.note,'Registro');
    });

    test('malformed entries do not break valid task list', () async {
      final repository = HabitTaskRepository(box);
      await repository.saveTask(task('valid'));
      await box.put('${HabitTaskRepository.taskPrefix}bad', 'not a map');

      expect(repository.getTasks().map((item) => item.id), ['valid']);
    });
  });
}
