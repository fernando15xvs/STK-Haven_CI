import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/progress/application/progress_metrics_service.dart';
import 'package:test/test.dart';

void main() {
  final now = DateTime(2026,11,28,12);
  WorkoutSession row(String id, DateTime date, {bool working = true}) =>
    WorkoutSession(id:id,routineNameSnapshot:'R',startedAt:date,
      finishedAt:date,durationSeconds:3600,exercises:[
        WorkoutExercise(exerciseId:'e',exerciseNameSnapshot:'Press',
          muscleGroupSnapshot:'Pecho',sets:[
            WorkoutSet(weight:10,reps:5,completed:true,
              setType:working?WorkoutSetType.working:WorkoutSetType.warmup),
          ]),
      ]);
  test('nonmass activity stays in history but does not invent a zero mass observation',(){
    final nonMass=WorkoutSession(id:'levels',routineNameSnapshot:'Registro',
      startedAt:now,finishedAt:now,durationSeconds:60,exercises:const [
        WorkoutExercise(exerciseId:'equipment_levels_v1:YQ==:example',
          exerciseNameSnapshot:'Registro',muscleGroupSnapshot:'',
          sets:[WorkoutSet(weight:0,reps:2,completed:true,resistanceLabel:'Nivel A')])
      ]);
    final metrics=calculateDashboardMetrics([nonMass],filter:TimeFilter.month,now:now);
    expect(metrics.workoutCount,1);
    expect(metrics.activeDays,1);
    expect(metrics.totalSets,1);
    expect(metrics.volumeChartData,isEmpty);
    expect(metrics.hasRecordedMassVolume,isFalse);
    expect(metrics.volumePercentChange,isNull);
    const zero=WorkoutSet(weight:0,reps:2,completed:true);
    expect(recordedMassVolume('base',zero),0);
    expect(recordedMassVolume('equipment_levels_v1:YQ==:example',zero),isNull);
  });
  test('calendar, volume, frequency and PR dates share one inclusive cohort',(){
    final start=TimeFilter.month.startDateAt(now);
    expect(start,DateTime(2026,10,30));
    final previous=TimeFilter.month.previousStartDateAt(now);
    expect(TimeFilter.month.previousEndDateAt(now),DateTime(2026,10,29,12));
    final rows=[row('prior',previous),row('outside',previous.subtract(const Duration(seconds:1))),
      row('after-matched-cutoff',DateTime(2026,10,29,15)),row('boundary',start),row('today',now),row('same-day',now.subtract(const Duration(hours:1))),
      row('future',now.add(const Duration(seconds:1))),row('warmup',start,working:false)];
    final metrics=calculateDashboardMetrics(rows,filter:TimeFilter.month,now:now,
      prDates:[previous,start,now,now.add(const Duration(seconds:1))]);
    expect(metrics.workoutCount,3);
    expect(metrics.activeDays,2);
    expect(metrics.calendarHeatmap.totalWorkouts,3);
    expect(metrics.calendarHeatmap.activeDays,2);
    expect(metrics.totalVolume,150);
    expect(metrics.workoutsPerWeek,closeTo(0.7,0.0001));
    expect(metrics.volumePercentChange,200);
    expect(metrics.prCount,2);
    expect(metrics.volumeChartData.first.date,start);
  });
}
