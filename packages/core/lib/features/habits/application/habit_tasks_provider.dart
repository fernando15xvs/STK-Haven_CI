import 'package:core/features/workout/data/workout_operation_guard.dart';
import 'package:core/features/profile/application/gamification_provider.dart';
import 'package:core/database/hive/hive_boxes.dart';
import 'package:core/domain/models/habit_task.dart';
import 'habit_integrity_policy.dart';
import 'package:core/features/habits/application/habit_schedule_service.dart';
import 'package:core/features/habits/application/habit_task_templates.dart';
import 'package:core/features/habits/application/habit_task_notification_service.dart';
import 'package:core/features/habits/data/habit_task_repository.dart';
import 'package:core/features/profile/application/providers/user_experience_profile_provider.dart';
import 'package:riverpod/riverpod.dart';
import 'package:hive/hive.dart';
import 'package:uuid/uuid.dart';

class HabitTasksState {
  final List<HabitTask> tasks;
  final List<HabitTaskCompletion> completions;

  const HabitTasksState({
    this.tasks = const <HabitTask>[],
    this.completions = const <HabitTaskCompletion>[],
  });

  HabitTasksState copyWith({
    List<HabitTask>? tasks,
    List<HabitTaskCompletion>? completions,
  }) {
    return HabitTasksState(
      tasks: tasks ?? this.tasks,
      completions: completions ?? this.completions,
    );
  }
}

final habitTaskRepositoryProvider = Provider<HabitTaskRepository>((ref) {
  return HabitTaskRepository(Hive.box<dynamic>(HiveBoxes.habitTasks));
});

final habitTasksProvider =
    NotifierProvider<HabitTasksNotifier, HabitTasksState>(
  HabitTasksNotifier.new,
);

class HabitTasksNotifier extends Notifier<HabitTasksState> {
  static const Uuid _uuid = Uuid();
  HabitTaskRepository get _repository=>ref.read(habitTaskRepositoryProvider);

  @override
  HabitTasksState build() {
    ref.watch(habitTaskRepositoryProvider);
    return _load();
  }

  HabitTasksState _load() {
    return HabitTasksState(
      tasks: _repository.getTasks(),
      completions: _repository.getCompletions(),
    );
  }

  void refresh() {
    state = _load();
  }

  Future<HabitTask> createTask({
    required String title,
    String category = 'General',
    HabitTaskType type = HabitTaskType.checklist,
    int targetMinutes = 0,
    HabitRecurrenceType recurrence = HabitRecurrenceType.once,
    Set<int> weekdays = const <int>{},
    DateTime? scheduledAt,
    HabitTaskSource source = HabitTaskSource.user,
    HabitTaskVisibility visibility = HabitTaskVisibility.private,
    bool faithSpecific = false,
    String reference = '',
    String notes = '',
    String sourceReference = '',
    int? weeklyGoal,
    double? targetQuantity,String quantityUnit='',String group='',bool pinned=false,
  }) async {
    final now = DateTime.now();
    final task = HabitTask(
      id: _uuid.v4(),
      title: title.trim(),
      category: category.trim().isEmpty ? 'General' : category.trim(),
      type: type,
      targetMinutes: targetMinutes.clamp(0, 1440).toInt(),
      recurrence: recurrence,
      weekdays: Set<int>.from(weekdays),
      scheduledAt: scheduledAt,
      createdAt: now,
      updatedAt: now,
      source: source,
      visibility: visibility,
      faithSpecific: faithSpecific,
      reference: reference.trim(),
      notes: notes.trim(),
      sourceReference: sourceReference,
      weeklyGoal: weeklyGoal?.clamp(1,7).toInt(),
      targetQuantity:targetQuantity!=null&&targetQuantity.isFinite&&targetQuantity>0?targetQuantity:null,
      quantityUnit:quantityUnit.trim(),group:group.trim(),pinned:pinned,
    );
    await _repository.saveTask(task);
    refresh();
    return task;
  }

  Future<HabitTask> createFromTemplate(
    HabitTaskTemplate template, {
    DateTime? scheduledAt,
    HabitTaskSource source = HabitTaskSource.user,
  }) {
    return createTask(
      title: template.title,
      category: template.category,
      type: template.type,
      targetMinutes: template.targetMinutes,
      recurrence: template.recurrence,
      weekdays: template.weekdays,
      scheduledAt: scheduledAt,
      source: source,
      faithSpecific: template.faithSpecific,
      reference: template.reference,
      notes: template.notes,
      sourceReference: template.key.isEmpty?'':'template:${template.key}',
    );
  }

  final Map<String,Future<HabitTask>> _templateWrites={};
  Future<HabitTask> ensureTemplate(HabitTaskTemplate template) {
    final key=template.key.isEmpty?template.title:template.key;
    final current=_templateWrites[key];
    if(current!=null)return current;
    final operation=_ensureTemplate(template);
    _templateWrites[key]=operation;
    return operation.whenComplete(()=>_templateWrites.remove(key));
  }
  Future<HabitTask> _ensureTemplate(HabitTaskTemplate template) async {
    final identity='template:${template.key}';
    for(final task in _repository.getTasks()){
      if(task.source==HabitTaskSource.coach)continue;
      if((template.key.isNotEmpty&&task.sourceReference==identity)||
         (task.sourceReference.isEmpty&&task.title==template.title&&task.category==template.category&&task.type==template.type)){
        if(template.key.isEmpty||task.sourceReference==identity)return task;
        final migrated=task.copyWith(sourceReference:identity);
        await _repository.saveTask(migrated);refresh();return migrated;
      }
    }
    return createFromTemplate(template);
  }

  Future<void> updateTask(HabitTask task) async {
    final epoch = WorkoutOperationGuard.captureStorageEpoch();
    final now=DateTime.now();
    final previous=_repository.getTask(task.id);
    if(previous?.source==HabitTaskSource.coach)throw StateError('Gestiona esta tarea desde Coach');
    final next=previous==null?task.copyWith(updatedAt:now):task.copyWith(updatedAt:now).preservingScheduleOf(previous,now);
    await _repository.saveTask(next);
    WorkoutOperationGuard.requireStorageEpoch(epoch);
    refresh();
    await _reconcileReminder(next);
  }

  Future<bool> setReminder({
    required String taskId,
    required bool enabled,
    DateTime? scheduledAt,
  }) async {
    final epoch = WorkoutOperationGuard.captureStorageEpoch();
    final task = _repository.getTask(taskId);
    if (task == null || task.source == HabitTaskSource.coach) return false;

    if (!enabled) {
      await HabitTaskNotificationService.cancel(taskId);
      WorkoutOperationGuard.requireStorageEpoch(epoch);
      await _repository.saveTask(
        task.copyWith(
          reminderEnabled: false,
          updatedAt: DateTime.now(),
        ),
      );
      refresh();
      return true;
    }

    final updated = task.copyWith(
      reminderEnabled: true,
      reminderMinute:scheduledAt==null?task.reminderMinuteOfDay:scheduledAt.toLocal().hour*60+scheduledAt.toLocal().minute,
      updatedAt: DateTime.now(),
    );
    if(task.faithSpecific&&ref.read(userExperienceProfileProvider).value?.faithEnabled!=true)return false;
    final from=HabitIntegrityPolicy.nextReminderDate(updated,_repository.getCompletions(taskId:taskId),DateTime.now());
    final scheduled=from==null?await HabitTaskNotificationService.requestPermission():await HabitTaskNotificationService.scheduleNext(updated,from:from);
    WorkoutOperationGuard.requireStorageEpoch(epoch);
    await _repository.saveTask(
      updated.copyWith(
        reminderEnabled: scheduled,
        updatedAt: DateTime.now(),
      ),
    );
    refresh();
    return scheduled;
  }

  Future<void> archiveTask(String taskId) async {
    final epoch = WorkoutOperationGuard.captureStorageEpoch();
    final task = _repository.getTask(taskId);
    if (task == null || task.source == HabitTaskSource.coach) return;
    if(_repository.getActiveStudyTimer()?.taskId==taskId)throw StateError('Finaliza o descarta la sesión activa primero');
    await HabitTaskNotificationService.cancel(taskId);
    WorkoutOperationGuard.requireStorageEpoch(epoch);
    final now=DateTime.now();
    await _repository.saveTask(task.copyWith(reminderEnabled:false,archived:true,updatedAt:now).preservingScheduleOf(task,now));
    refresh();
  }

  Future<void> _completionTail=Future.value();
  Future<T> _serializeCompletion<T>(Future<T> Function(int epoch) operation) async {
    final epoch=WorkoutOperationGuard.captureStorageEpoch();
    final next=_completionTail.then((_){
      WorkoutOperationGuard.requireStorageEpoch(epoch);
      return operation(epoch);
    });
    _completionTail=next.then<void>((_) {},onError:(Object _,StackTrace __){});
    return next;
  }

  Future<void> restoreArchivedTask(String id)async{
    final task=_repository.getTask(id);
    if(task==null||!task.archived||task.source==HabitTaskSource.coach)return;
    final now=DateTime.now();
    await _repository.saveTask(task.copyWith(archived:false,reminderEnabled:false,updatedAt:now).preservingScheduleOf(task,now));refresh();
  }

  Future<HabitTaskCompletion> completeTask({
    required String taskId,
    int minutesSpent = 0,
    String note = '',
    HabitTaskCompletionStatus status = HabitTaskCompletionStatus.completed,
    DateTime? completedAt,
    String? completionId,
    double? quantity,
    String activityKind='',
  }) => _serializeCompletion((epoch) async {
    final time=completedAt ?? DateTime.now();
    final task=_repository.getTask(taskId);
    if(task==null || task.archived) throw StateError('Hábito no disponible');
    if(time.isAfter(DateTime.now()))throw ArgumentError('No se puede registrar una actividad futura');
    if(task.faithSpecific&&ref.read(userExperienceProfileProvider).value?.faithEnabled!=true)throw StateError('Contenido de fe desactivado');
    if(quantity!=null&&(!quantity.isFinite||quantity<=0))throw ArgumentError('Cantidad inválida');
    final existing=_repository.getCompletions(taskId:taskId);
    if(completionId!=null){
      final prior=_repository.getCompletions().where((r)=>r.id==completionId).firstOrNull;
      if(prior!=null){if(prior.taskId!=taskId)throw StateError('La sesión ya está vinculada a otro hábito');return prior;}
    }
    final effective=task.atDate(time);
    final simpleChecklist=effective.type==HabitTaskType.checklist&&effective.targetMinutes==0&&effective.targetQuantity==null;
    for(final row in existing){
      if(row.id==completionId || (simpleChecklist && HabitIntegrityPolicy.day(row.completedAt)==HabitIntegrityPolicy.day(time))) return row;
    }
    final completion = HabitTaskCompletion(
      id: completionId ?? (simpleChecklist ? 'daily:${taskId}:${HabitIntegrityPolicy.day(time).toIso8601String()}' : _uuid.v4()),
      taskId: taskId,
      completedAt: time,
      minutesSpent: minutesSpent.clamp(0, 1440).toInt(),
      targetMinutesAtRecord:HabitScheduleService.targetMinutesOn(task,existing,time),
      targetQuantityAtRecord:HabitScheduleService.targetQuantityOn(task,existing,time),
      quantity:quantity,
      activityKind:activityKind,
      note: note.trim(),
      status: status,
    );
    await _repository.saveCompletion(completion);
    WorkoutOperationGuard.requireStorageEpoch(epoch);
    refresh();
    await _reconcileReminder(task);
    if(Hive.isBoxOpen(HiveBoxes.gamification)){try{await ref.read(gamificationProvider.notifier).reconcileGrowth();}catch(_){}}
    return completion;
  });

  /// Keep opt-in separate from the next effective notification. A satisfied
  /// weekly goal defers the next reminder until a new eligible day.
  Future<void> _reconcileReminder(HabitTask task,{bool? faithEnabled})async{
    if(task.source==HabitTaskSource.coach||!task.reminderEnabled)return;
    try{
      final epoch = WorkoutOperationGuard.captureStorageEpoch();
      final enabled=faithEnabled??ref.read(userExperienceProfileProvider).value?.faithEnabled??false;
      await HabitTaskNotificationService.cancel(task.id);
      WorkoutOperationGuard.requireStorageEpoch(epoch);
      if(task.archived||(task.faithSpecific&&!enabled))return;
      final from=HabitIntegrityPolicy.nextReminderDate(task,_repository.getCompletions(taskId:task.id),DateTime.now());
      if(from!=null)await HabitTaskNotificationService.scheduleNext(task,from:from,requestPermissionIfNeeded:false);
    }catch(_){/* A persisted activity must not be rolled back by OS notification failure. */}
  }
  Future<void> reconcileAllReminders({bool? faithEnabled})async{
    final epoch = WorkoutOperationGuard.captureStorageEpoch();
    for(final task in _repository.getTasks(includeArchived:true)){
      WorkoutOperationGuard.requireStorageEpoch(epoch);
      await _reconcileReminder(task,faithEnabled:faithEnabled);
    }
  }

  final Set<String> _homeWrites = {};

  /// Quick checklist uses existing task/completion storage. Timed tasks are
  /// opened in the dedicated screen; a checkbox must never invent minutes.
  Future<void> setHomeChecklist(String taskId, bool completed, DateTime now) async {
    final epoch=WorkoutOperationGuard.captureStorageEpoch();
    if (!_homeWrites.add(taskId)) return;
    try {
      final task = _repository.getTask(taskId);
      final profile = ref.read(userExperienceProfileProvider).value;
      if (task == null || task.archived || task.type != HabitTaskType.checklist ||
          task.targetMinutes != 0 || task.targetQuantity!=null || task.source == HabitTaskSource.coach ||
          profile?.habitsEnabled != true || (task.faithSpecific && profile?.faithEnabled != true) ||
          !HabitScheduleService.isDueOn(task, now)) {
        throw StateError('Este hábito se gestiona en Hábitos y lectura.');
      }
      final today = DateTime(now.year, now.month, now.day);
      final matches = _repository.getCompletions(taskId: taskId).where((c) {
        final date = c.completedAt.toLocal();
        return DateTime(date.year, date.month, date.day) == today;
      }).toList();
      if (matches.any((c) => c.status == HabitTaskCompletionStatus.skipped)) {
        throw StateError('Revisa esta tarea desde Hábitos y lectura.');
      }
      if (completed && matches.isEmpty) {
        await completeTask(taskId: taskId, completedAt: now);
      } else if (!completed) {
        for (final completion in matches) {
          WorkoutOperationGuard.requireStorageEpoch(epoch);
          await _repository.deleteCompletion(completion.id);
        }
        WorkoutOperationGuard.requireStorageEpoch(epoch);
        refresh();await _reconcileReminder(task);
      }
    } finally {
      _homeWrites.remove(taskId);
    }
  }

  Future<void> undoCompletion(String completionId) async {
    final epoch = WorkoutOperationGuard.captureStorageEpoch();
    final row=_repository.getCompletions().where((c)=>c.id==completionId).firstOrNull;
    final task=row==null?null:_repository.getTask(row.taskId);
    if(task?.source==HabitTaskSource.coach)return;
    await _repository.deleteCompletion(completionId);
    WorkoutOperationGuard.requireStorageEpoch(epoch);
    refresh();if(task!=null)await _reconcileReminder(task);
  }

  List<HabitTaskCompletion> completionsFor(String taskId) {
    return state.completions
        .where((item) => item.taskId == taskId)
        .toList(growable: false);
  }
}


final visibleHabitTasksProvider = Provider<List<HabitTask>>((ref) {
  final state = ref.watch(habitTasksProvider);
  final faithEnabled = ref.watch(
    userExperienceProfileProvider.select(
      (profile) => profile.value?.faithEnabled ?? false,
    ),
  );
  return state.tasks
      .where((task) => !task.faithSpecific || faithEnabled)
      .toList(growable: false);
});

final dueHabitTasksTodayProvider = Provider<List<HabitTask>>((ref) {
  final tasks = ref.watch(visibleHabitTasksProvider);
  final completions = ref.watch(
    habitTasksProvider.select((state) => state.completions),
  );
  final today = DateTime.now();

  return tasks
      .where(
        (task) =>
            HabitIntegrityPolicy.pending(task, completions, today),
      )
      .toList(growable: false);
});
