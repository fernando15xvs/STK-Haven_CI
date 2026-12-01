import 'dart:io';
import 'package:core/database/hive/hive_boxes.dart';
import 'package:core/database/hive/models/hive_routine.dart';
import 'package:core/domain/models/routine.dart';
import 'package:core/domain/models/training_program.dart';
import 'package:core/features/programs/application/program_copy_policy.dart';
import 'package:core/features/programs/application/program_catalog.dart';
import 'package:core/features/programs/data/program_draft_journal.dart';
import 'package:core/features/programs/data/training_program_repository.dart';
import 'package:core/features/routines/data/routine_repository.dart';
import 'package:hive/hive.dart';
import 'package:test/test.dart';

final now=DateTime(2026,12,1);
Routine routine(String id)=>Routine(id:id,name:id,scheduledDays:[1,3],createdAt:now,
  notes:'original',exercises:const [
    RoutineExercise(exerciseId:'exercise-a',order:0,targetSets:3,targetRepsMin:8,
      targetRepsMax:12,restSeconds:90,unilateral:true,unilateralTarget:UnilateralTarget.arm,
      sameWeightForBothSides:false,supersetGroupId:'pair'),
    RoutineExercise(exerciseId:'exercise-b',order:1,targetSets:3,targetRepsMin:8,
      targetRepsMax:12,restSeconds:90,supersetGroupId:'pair'),
  ]);
TrainingProgram program(String id,List<String> ids)=>TrainingProgram(id:id,name:id,
  routineIds:ids,createdAt:now,startedAt:now,isActive:false,
  targetSessionsPerWeek:3,trainingWeekdays:{1,3,5},
  sequencePolicy:ProgramSequencePolicy.weekly,
  weeklySequenceRoutineIds:[ids.first,ids.last,ids.first],
  fixedWeekdayRoutineIds:{1:ids.first,3:ids.last});

void main(){
  test('duplicate, template and instantiate get independent routine IDs and retain schedule',(){
    final original=program('original',['a','b']);
    var sequence=0;
    String nextId()=> 'copy-${sequence++}';
    final template=ProgramCopyPolicy.build(source:original,routines:[routine('a'),routine('b')],
      kind:ProgramCopyKind.template,now:now,nextId:nextId);
    final duplicate=ProgramCopyPolicy.build(source:original,routines:[routine('a'),routine('b')],
      kind:ProgramCopyKind.duplicate,now:now,nextId:nextId);
    final installed=ProgramCopyPolicy.build(source:template.program,routines:template.routines,
      kind:ProgramCopyKind.instantiate,now:now,nextId:nextId);
    expect(template.program.isTemplate,isTrue);
    expect(installed.program.isTemplate,isFalse);
    for(final copy in [template,duplicate,installed]){
      final ids=copy.program.routineIds;
      expect(ids,hasLength(2));
      expect(ids.any(original.routineIds.contains),isFalse);
      expect(copy.program.weeklySequenceRoutineIds,[ids.first,ids.last,ids.first]);
      expect(copy.program.fixedWeekdayRoutineIds,{1:ids.first,3:ids.last});
      expect(copy.program.completions,isEmpty);
      expect(copy.program.isActive,isFalse);
      expect(copy.routines.first.exercises.first.sameWeightForBothSides,isFalse);
      expect(copy.routines.first.exercises.first.supersetGroupId,'pair');
    }
    expect(installed.program.routineIds.any(template.program.routineIds.contains),isFalse);
    expect(ProgramCatalog.independentRoutines(template.routines,[template.program]),isEmpty);
    expect(original.routineIds,['a','b']);
    expect(()=>ProgramCopyPolicy.build(source:original,routines:[routine('a')],
      kind:ProgramCopyKind.duplicate,now:now,nextId:nextId),throwsStateError);
  });

  group('durable local writes',(){
    late Directory temp;
    late RoutineRepository routines;
    late TrainingProgramRepository programs;
    Future<void> open() async {
      final box=await Hive.openBox<HiveRoutine>(HiveBoxes.routines);
      await Hive.openBox<dynamic>(HiveBoxes.metadata);
      await Hive.openBox<dynamic>(HiveBoxes.trainingPrograms);
      await Hive.openBox<dynamic>(HiveBoxes.restoreJournal);
      routines=RoutineRepository(box);
      programs=TrainingProgramRepository.fromHive();
    }
    setUp(() async {
      temp=await Directory.systemTemp.createTemp('stk_program_draft_');
      Hive.init(temp.path);
      if(!Hive.isAdapterRegistered(3))Hive.registerAdapter(HiveRoutineExerciseAdapter());
      if(!Hive.isAdapterRegistered(4))Hive.registerAdapter(HiveRoutineAdapter());
      await open();
    });
    tearDown(() async {
      await Hive.close();
      await temp.delete(recursive:true);
    });

    test('process restart removes only uncommitted new routines',()async{
      await routines.addRoutine(routine('existing'));
      final journal=await ProgramDraftJournal.begin(['uncommitted','committed']);
      await routines.addRoutine(routine('uncommitted'));
      await routines.addRoutine(routine('committed'));
      await ProgramDraftJournal.flushRoutines();
      await programs.save(program('saved',['committed']));
      await Hive.box<dynamic>(HiveBoxes.metadata).flush();
      expect(ProgramDraftJournal.requireIdle,throwsStateError);
      journal.release();
      await Hive.close();
      await open();
      await ProgramDraftJournal.recoverOnStartup();
      expect(routines.getAllRoutines().map((r)=>r.id).toSet(),{'existing','committed'});
      expect(programs.getById('saved')!.routineIds,['committed']);
      expect(Hive.box<dynamic>(HiveBoxes.restoreJournal).containsKey(ProgramDraftJournal.key),isFalse);
      await ProgramDraftJournal.recoverOnStartup();
      ProgramDraftJournal.requireIdle();
    });

    test('journal cannot claim pre-existing routine IDs',()async{
      await routines.addRoutine(routine('existing'));
      await expectLater(ProgramDraftJournal.begin(['existing']),throwsStateError);
      expect(routines.getById('existing'),isNotNull);
      ProgramDraftJournal.requireIdle();
    });

    test('field-level note write preserves concurrent edits and does not resurrect deleted records',()async{
      await routines.addRoutine(routine('r'));
      final other=RoutineRepository(Hive.box<HiveRoutine>(HiveBoxes.routines));
      await Future.wait([
        routines.updateFields('r',(r)=>r.copyWith(name:'Renamed')),
        other.updateFields('r',(r)=>r.copyWith(notes:'New note')),
        routines.updateFields('r',(r)=>r.copyWith(scheduledDays:[2])),
      ]);
      final result=routines.getById('r')!;
      expect(result.name,'Renamed');
      expect(result.notes,'New note');
      expect(result.scheduledDays,[2]);
      expect(result.exercises.first.sameWeightForBothSides,isFalse);
      await routines.deleteRoutine('r');
      expect(await other.updateFields('r',(r)=>r.copyWith(notes:'late')),isFalse);
      expect(routines.getById('r'),isNull);
    });
  });
}
