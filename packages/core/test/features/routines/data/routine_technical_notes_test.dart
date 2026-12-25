import 'dart:io';
import 'package:core/database/hive/models/hive_routine.dart';
import 'package:core/domain/models/routine.dart';
import 'package:core/features/routines/data/routine_repository.dart';
import 'package:hive/hive.dart';
import 'package:test/test.dart';

void main() {
  test('routine note is scoped, survives copy and Hive persistence, and can be cleared', () async {
    final dir = await Directory.systemTemp.createTemp('routine-notes');
    Hive.init(dir.path);
    if (!Hive.isAdapterRegistered(3)) Hive.registerAdapter(HiveRoutineExerciseAdapter());
    if (!Hive.isAdapterRegistered(4)) Hive.registerAdapter(HiveRoutineAdapter());
    try {
      var box = await Hive.openBox<HiveRoutine>('notes_test');
      var repo = RoutineRepository(box);
      const exercise = RoutineExercise(exerciseId:'e',order:0,targetSets:1,
        targetRepsMin:1,targetRepsMax:1,restSeconds:60);
      final first = Routine(id:'a',name:'A',scheduledDays:const [],
        exercises:[exercise.copyWith(technicalNotes:'Nota de A')],createdAt:DateTime.utc(2026));
      final second = Routine(id:'b',name:'B',scheduledDays:const [],
        exercises:const [exercise],createdAt:DateTime.utc(2026));
      await repo.addRoutine(first);
      await repo.addRoutine(second);
      await box.close();
      box = await Hive.openBox<HiveRoutine>('notes_test');
      repo = RoutineRepository(box);
      expect(repo.getById('a')!.exercises.single.technicalNotes,'Nota de A');
      expect(repo.getById('b')!.exercises.single.technicalNotes,isNull);
      await repo.updateFields('a',(routine)=>routine.copyWith(exercises:[
        routine.exercises.single.copyWith(technicalNotes:''),
      ]));
      await box.close();
      box = await Hive.openBox<HiveRoutine>('notes_test');
      repo = RoutineRepository(box);
      expect(repo.getById('a')!.exercises.single.technicalNotes,'');
      expect(repo.getById('b')!.exercises.single.technicalNotes,isNull);
    } finally {
      await Hive.close();
      await dir.delete(recursive:true);
    }
  });
}
