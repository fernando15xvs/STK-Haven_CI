import 'package:core/domain/models/exercise.dart';
import 'package:core/domain/models/routine.dart';
import 'package:core/features/routines/application/routine_muscle_summary.dart';
import 'package:test/test.dart';

void main() {
  test('rank main planned sets, not first exercise, preparation or secondary work', () {
    RoutineExercise entry(String id, int sets, {RoutineExercisePhase phase = RoutineExercisePhase.main}) =>
      RoutineExercise(exerciseId:id,order:0,targetSets:sets,targetRepsMin:8,
        targetRepsMax:12,restSeconds:90,warmupSets:10,phase:phase);
    final exercises = {
      'calf': Exercise(id:'calf',name:'Gemelos',muscleGroup:'Pantorrillas'),
      'back': Exercise(id:'back',name:'Remo',muscleGroup:'Espalda'),
      'chest': Exercise(id:'chest',name:'Press',muscleGroup:'Pecho',secondaryMuscles:['Tríceps']),
    };
    final routine=Routine(id:'r',name:'R',scheduledDays:[],createdAt:DateTime(2026),
      exercises:[entry('calf',1),entry('chest',4),entry('back',5),
        entry('back',2),entry('calf',100,phase:RoutineExercisePhase.mobility),
        entry('missing',100)]);
    expect(RoutineMuscleSummary.primaryLabels(routine,exercises),['Espalda','Pecho']);
    expect(RoutineMuscleSummary.primaryLabels(routine.copyWith(exercises:[]),exercises),isEmpty);
  });
}
