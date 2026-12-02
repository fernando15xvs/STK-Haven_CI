import 'package:core/domain/models/habit_task.dart';
import 'package:core/features/habits/application/habit_schedule_service.dart';
import 'package:test/test.dart';

void main() {
  group('HabitTask', () {
    final monday = DateTime(2026, 9, 7, 9);

    test('round-trips task metadata safely', () {
      final task = HabitTask(
        id: 'bible-10',
        title: 'Leer la Biblia',
        category: 'Fe',
        type: HabitTaskType.readingTimer,
        targetMinutes: 10,
        recurrence: HabitRecurrenceType.weekly,
        weekdays: const {
          DateTime.monday,
          DateTime.wednesday,
          DateTime.friday,
        },
        scheduledAt: monday,
        createdAt: monday,
        updatedAt: monday,
        source: HabitTaskSource.plan,
        visibility: HabitTaskVisibility.private,
        faithSpecific: true,
        reference: 'Juan 1',
        notes: 'Lectura corta',
      );

      final restored = HabitTask.fromJson(task.toJson());

      expect(restored.id, task.id);
      expect(restored.type, HabitTaskType.readingTimer);
      expect(restored.targetMinutes, 10);
      expect(restored.weekdays, task.weekdays);
      expect(restored.faithSpecific, isTrue);
      expect(restored.reference, 'Juan 1');
    });

    test('sanitizes invalid durations and weekdays', () {
      final restored = HabitTask.fromJson({
        'id': 'x',
        'title': 'Tarea',
        'targetMinutes': 9000,
        'weekdays': [0, 1, 7, 9],
        'createdAt': monday.toIso8601String(),
      });

      expect(restored.targetMinutes, 1440);
      expect(restored.weekdays, {DateTime.monday, DateTime.sunday});
    });
  });

  group('HabitScheduleService', () {
    final monday = DateTime(2026, 9, 7, 9);

    HabitTask weekly() => HabitTask(
          id: 'mobility',
          title: 'Movilidad',
          recurrence: HabitRecurrenceType.weekly,
          weekdays: const {
            DateTime.monday,
            DateTime.thursday,
          },
          createdAt: monday,
          updatedAt: monday,
        );

    test('weekly recurrence uses local calendar days', () {
      expect(HabitScheduleService.isDueOn(weekly(), monday), isTrue);
      expect(
        HabitScheduleService.isDueOn(
          weekly(),
          monday.add(const Duration(days: 1)),
        ),
        isFalse,
      );
      expect(
        HabitScheduleService.isDueOn(
          weekly(),
          monday.add(const Duration(days: 3)),
        ),
        isTrue,
      );
    });

    test('daily recurrence does not begin before scheduled day', () {
      final task = HabitTask(
        id: 'read',
        title: 'Leer',
        recurrence: HabitRecurrenceType.daily,
        scheduledAt: monday.add(const Duration(days: 2, hours: 4)),
        createdAt: monday,
        updatedAt: monday,
      );

      expect(HabitScheduleService.isDueOn(task, monday), isFalse);
      expect(
        HabitScheduleService.isDueOn(
          task,
          monday.add(const Duration(days: 2)),
        ),
        isTrue,
      );
    });

    test('once task is due only on its target local day', () {
      final task = HabitTask(
        id: 'once',
        title: 'Revisar plan',
        scheduledAt: monday.add(const Duration(days: 1, hours: 8)),
        createdAt: monday,
        updatedAt: monday,
      );

      expect(HabitScheduleService.isDueOn(task, monday), isFalse);
      expect(
        HabitScheduleService.isDueOn(
          task,
          monday.add(const Duration(days: 1)),
        ),
        isTrue,
      );
      expect(
        HabitScheduleService.isDueOn(
          task,
          monday.add(const Duration(days: 2)),
        ),
        isFalse,
      );
    });

    test('unfinished current day does not prematurely break prior streak', () {
      final task = HabitTask(
        id: 'daily',
        title: 'Estudio',
        recurrence: HabitRecurrenceType.daily,
        createdAt: monday,
        updatedAt: monday,
      );
      final friday = monday.add(const Duration(days: 4));
      final completions = [
        for (var i = 0; i < 4; i++)
          HabitTaskCompletion(
            id: 'c$i',
            taskId: 'daily',
            completedAt: monday.add(Duration(days: i, hours: 10)),
          ),
      ];

      expect(
        HabitScheduleService.currentStreak(
          task: task,
          completions: completions,
          today: friday,
        ),
        4,
      );
    });

    test('new timed records accumulate and preserve the first recorded goal',(){
      final task=weekly().copyWith(targetMinutes:10);
      HabitTaskCompletion record(String id,int minutes)=>HabitTaskCompletion(id:id,taskId:task.id,completedAt:monday,minutesSpent:minutes,targetMinutesAtRecord:10);
      final first=record('a',6),second=record('b',4);
      expect(HabitScheduleService.isCompletedOn(task,[first],monday),isFalse);
      expect(HabitScheduleService.minutesOn(task,[first,first],monday),6);
      expect(HabitScheduleService.isCompletedOn(task,[first,second],monday),isTrue);
      expect(HabitScheduleService.isCompletedOn(task.copyWith(targetMinutes:25),[first,second],monday),isTrue);
      expect(HabitScheduleService.isCompletedOn(task,[HabitTaskCompletion(id:'legacy',taskId:task.id,completedAt:monday)],monday),isTrue);
      expect(HabitTaskCompletion.fromJson(first.toJson()).targetMinutesAtRecord,10);
    });
    test('flexible streak counts fulfilled weeks, not consecutive days',(){
      final task=weekly().copyWith(weeklyGoal:2);
      final rows=[for(final day in [0,3,7,11])HabitTaskCompletion(id:'d$day',taskId:task.id,completedAt:monday.add(Duration(days:day)))];
      expect(HabitScheduleService.currentStreak(task:task,completions:rows,today:monday.add(const Duration(days:15))),2);
    });
    test('archived tasks are never due', () {
      final task = weekly().copyWith(archived: true);

      expect(HabitScheduleService.isDueOn(task, monday), isFalse);
    });
  });
}
