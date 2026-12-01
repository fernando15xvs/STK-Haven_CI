import 'dart:io';

import 'package:core/database/hive/hive_boxes.dart';
import 'package:core/domain/models/training_program.dart';
import 'package:core/features/programs/data/training_program_repository.dart';
import 'package:test/test.dart';
import 'package:hive/hive.dart';

void main() {
  late Directory tempDir;
  late Box<dynamic> metadata;
  late Box<dynamic> programs;
  late TrainingProgramRepository repository;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('stk_program_backup_');
    Hive.init(tempDir.path);
    metadata = await Hive.openBox<dynamic>(HiveBoxes.metadata);
    programs = await Hive.openBox<dynamic>(HiveBoxes.trainingPrograms);
    repository = TrainingProgramRepository(programs, metadataBox: metadata);
  });

  tearDown(() async {
    await Hive.close();
    await tempDir.delete(recursive: true);
  });

  test('concurrent writes share the same metadata lease', () async {
    final other = TrainingProgramRepository(programs, metadataBox:metadata);
    await Future.wait([repository.save(_program('one','Uno')),other.save(_program('two','Dos'))]);
    expect(repository.getAll().map((p)=>p.id).toSet(),{'one','two'});
    await Future.wait([
      repository.update('one',(p)=>p.copyWith(notes:'primero')),
      other.update('one',(p)=>p.copyWith(name:'Actualizado')),
    ]);
    final one = repository.getById('one')!;
    expect(one.notes,'primero');
    expect(one.name,'Actualizado');
  });

  test('old backup without program shadow does not retain stale program box', () async {
    final stale = _program('stale', 'Programa que no pertenece al backup');
    await repository.save(stale);
    expect(repository.getAll(), hasLength(1));
    expect(programs.isNotEmpty, isTrue);

    // BackupService clears/replaces metadata. A pre-Programs backup has no
    // training_programs_v2 key, while the optimized box may still contain old
    // device state because it is not part of the legacy payload.
    await metadata.clear();

    expect(repository.getAll(), isEmpty);
    await repository.hydrateFromBackupMetadata();
    expect(programs.isEmpty, isTrue);
  });

  test('restored shadow wins over stale optimized box and can rehydrate it', () async {
    final stale = _program('stale', 'Programa viejo');
    final restored = _program('restored', 'Programa del backup');

    await programs.put(stale.id, stale.toJson());
    await metadata.put(
      TrainingProgramRepository.backupMetadataKey,
      [restored.toJson()],
    );

    final visible = repository.getAll();
    expect(visible, hasLength(1));
    expect(visible.single.id, 'restored');

    await repository.hydrateFromBackupMetadata();
    expect(programs.length, 1);
    expect(programs.containsKey('stale'), isFalse);
    expect(programs.containsKey('restored'), isTrue);
  });
  test('switch is confirmed against current id and preserves previous progress', () async {
    final old = _program('old','Anterior').recordCompletion(
      workoutSessionId:'w', routineId:'a', completedAt:DateTime(2026,9,2));
    await repository.save(old);
    final next = _program('new','Nuevo').copyWith(isActive:false);
    Future<TrainingProgram> change(String? expected, {void Function()? guard}) =>
      repository.switchActive(id:next.id, expectedActiveId:expected, newProgram:next,
        suspend:(p)=>p, start:(p)=>p, guard:guard ?? () {});
    await expectLater(change(null), throwsStateError);
    await expectLater(change('old', guard:()=>throw StateError('draft')), throwsStateError);
    expect(repository.getActive()!.id,'old');
    expect(repository.getById('new'),isNull);
    await change('old');
    expect(repository.getActive()!.id,'new');
    expect(repository.getById('old')!.completions.single.workoutSessionId,'w');
    expect(repository.getById('old')!.startedAt,old.startedAt);
    expect(repository.getById('old')!.isActive,isFalse);
    expect(repository.getAll().where((p)=>p.isActive),hasLength(1));
    await repository.switchActive(id:'old', expectedActiveId:'new',
      suspend:(p)=>p, start:(p)=>p, guard:(){});
    expect(repository.getActive()!.startedAt,old.startedAt);
    expect(repository.getActive()!.completions,hasLength(1));
  });

  test('failed guard after mirror writes leaves authoritative state unchanged', () async {
    await repository.save(_program('old','Anterior'));
    var checks = 0;
    await expectLater(repository.switchActive(id:'new', expectedActiveId:'old',
      newProgram:_program('new','Nuevo'), suspend:(p)=>p, start:(p)=>p,
      guard:(){if(++checks==2)throw StateError('draft');}),throwsStateError);
    expect(repository.getActive()!.id,'old');
    expect(repository.getById('new'),isNull);
    await repository.hydrateFromBackupMetadata();
    expect(programs.containsKey('new'),isFalse);
  });

}

TrainingProgram _program(String id, String name) {
  final date = DateTime(2026, 9, 1);
  return TrainingProgram(
    id: id,
    name: name,
    routineIds: const ['a', 'b', 'c'],
    createdAt: date,
    startedAt: date,
    durationWeeks: 8,
  );
}
