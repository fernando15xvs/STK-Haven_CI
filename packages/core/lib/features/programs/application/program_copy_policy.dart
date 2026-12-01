import 'package:core/domain/models/routine.dart';
import 'package:core/domain/models/training_program.dart';

enum ProgramCopyKind { duplicate, template, instantiate }

class ProgramCopy {
  final TrainingProgram program;
  final List<Routine> routines;
  const ProgramCopy(this.program,this.routines);
}

/// New identities for every routine; preserve the schedule mapping and all
/// exercise settings, including supersets, phases and unilateral preferences.
class ProgramCopyPolicy {
  const ProgramCopyPolicy._();
  static ProgramCopy build({required TrainingProgram source,
    required List<Routine> routines,required ProgramCopyKind kind,
    required DateTime now,required String Function() nextId}){
    final byId={for(final r in routines)r.id:r};
    final ids=<String,String>{};
    final drafts=<Routine>[];
    for(final id in source.routineIds.toSet()){
      final r=byId[id];
      if(r==null||r.exercises.isEmpty)throw StateError('Una rutina del programa no está disponible.');
      final newId=nextId();
      ids[id]=newId;
      drafts.add(Routine(id:newId,name:r.name,createdAt:now,
        scheduledDays:List<int>.from(r.scheduledDays),
        exercises:r.exercises.map((e)=>e.copyWith()).toList(),notes:r.notes));
    }
    if(ids.isEmpty)throw StateError('El programa no contiene rutinas.');
    final id=nextId();
    final base=switch(kind){
      ProgramCopyKind.duplicate=>source.duplicate(newId:id,newName:'${source.name} copia',now:now),
      ProgramCopyKind.template=>source.toTemplate(newId:id,newName:'${source.name} · plantilla',now:now),
      ProgramCopyKind.instantiate=>source.instantiateTemplate(newId:id,newName:source.name.replaceFirst(' · plantilla',''),now:now),
    };
    return ProgramCopy(base.copyWith(routineIds:ids.values.toList(),
      weeklySequenceRoutineIds:[for(final old in base.weeklySequenceRoutineIds)if(ids.containsKey(old))ids[old]!],
      fixedWeekdayRoutineIds:{for(final entry in base.fixedWeekdayRoutineIds.entries)if(ids.containsKey(entry.value))entry.key:ids[entry.value]!}),
      List.unmodifiable(drafts));
  }
}
