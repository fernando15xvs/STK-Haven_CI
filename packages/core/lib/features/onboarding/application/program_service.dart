import 'package:core/features/routines/application/routine_template_service.dart';
import 'package:core/core/constants/preset_exercises.dart';
import 'package:riverpod/riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:core/domain/models/routine.dart';
import 'package:core/domain/models/preset_program.dart';
import 'package:core/domain/models/active_program_state.dart';
import 'package:core/domain/models/training_program.dart';
import 'package:core/features/routines/data/routine_repository.dart';
import 'package:core/features/routines/application/providers/routine_provider.dart';
import 'package:core/features/exercises/application/providers/exercise_provider.dart';
import 'package:core/features/profile/application/providers/settings_provider.dart';
import 'package:core/features/programs/application/program_schedule_projector.dart';
import 'package:core/features/programs/application/providers/training_program_provider.dart';
import 'package:core/domain/models/settings_state.dart';

final programServiceProvider = Provider<ProgramService>((ref) {
  final routineRepo = ref.watch(routineRepositoryProvider);
  final settingsNotifier = ref.watch(settingsProvider.notifier);
  final routinesNotifier = ref.watch(routineListProvider.notifier);
  final exerciseNotifier = ref.watch(exerciseListProvider.notifier);
  final trainingProgramNotifier =
      ref.watch(trainingProgramListProvider.notifier);
  return ProgramService(
    routineRepo,
    settingsNotifier,
    routinesNotifier,
    exerciseNotifier,
    trainingProgramNotifier,
    () => ref.read(settingsProvider),
  );
});

class ProgramService {
  final RoutineRepository _routineRepository;
  final SettingsNotifier _settingsNotifier;
  final RoutineListNotifier _routineListNotifier;
  final ExerciseListNotifier _exerciseListNotifier;
  final TrainingProgramListNotifier _trainingProgramListNotifier;
  final SettingsState Function() _getSettingsState;

  bool _isInstalling = false;

  ProgramService(
    this._routineRepository,
    this._settingsNotifier,
    this._routineListNotifier,
    this._exerciseListNotifier,
    this._trainingProgramListNotifier,
    this._getSettingsState,
  );

  /// Onboarding and the catalog use the same installation transaction.
  /// A catalog installation is inactive by default; activation belongs to
  /// the confirmed program-switch flow.
  Future<TrainingProgram> installPreset(
    PresetProgram preset, {
    int? trainingDaysPerWeek,
    bool activate = false,
    bool createCopy = false,
    String? confirmedActiveId,
  }) async {
    if (_isInstalling) throw StateError('Ya se está instalando un programa.');
    _isInstalling = true;
    try {
      final installed = _trainingProgramListNotifier.installedPreset(
        preset.id, legacy: _getSettingsState().activeProgram);
      if (installed != null && !createCopy) {
        if(activate&&!installed.isActive){
          await _trainingProgramListNotifier.activate(installed.id,confirmedActiveId:confirmedActiveId);
          return _trainingProgramListNotifier.installedPreset(preset.id,legacy:_getSettingsState().activeProgram) ?? installed.copyWith(isActive:true);
        }
        return installed;
      }
      await _exerciseListNotifier.ensureSeeded();
      final validIds=presetExercises.map((e)=>e.id).toSet();
      if(preset.routines.isEmpty||preset.routines.any((r)=>r.exercises.isEmpty||r.exercises.any((e)=>!validIds.contains(e.exerciseId)))){
        throw StateError('La plantilla contiene ejercicios no disponibles.');
      }
      const uuid = Uuid();
      final now = DateTime.now();
      final drafts = [
        for(final presetRoutine in preset.routines)
          Routine(
            id:uuid.v4(), name:presetRoutine.name,
            scheduledDays:List<int>.from(presetRoutine.scheduledDays),createdAt:now,
            exercises:materializePresetExercises(presetRoutine.exercises),
          ),
      ];
      final available=(trainingDaysPerWeek ?? preset.daysPerWeek).clamp(1,7).toInt();
      final target=available < preset.daysPerWeek ? available : preset.daysPerWeek;
      final weekdays=target==preset.daysPerWeek
          ? <int>{for(final r in preset.routines)...r.scheduledDays}
          : ProgramScheduleProjector.recommendedTrainingWeekdays(target);
      return await _trainingProgramListNotifier.withDraftRoutines(drafts,()=>
        _trainingProgramListNotifier.create(
          name:createCopy?'${preset.name} · copia':preset.name,
          routineIds:drafts.map((r)=>r.id).toList(),
          durationWeeks:preset.durationWeeks,
          scheduleMode:ProgramScheduleMode.continuous,
          targetSessionsPerWeek:target,trainingWeekdays:weekdays,
          notes:preset.description,activate:activate,
          confirmedActiveId:confirmedActiveId,sourcePresetId:preset.id,
        ));
    } finally {
      _isInstalling=false;
    }
  }

  Future<void> installProgram(PresetProgram preset,{int? trainingDaysPerWeek}) async {
    final installed=await installPreset(preset,trainingDaysPerWeek:trainingDaysPerWeek,activate:true);
    final activeProgram=ActiveProgramState(
      presetProgramId:preset.id,presetVersion:preset.version,
      programNameSnapshot:installed.name,startedAt:installed.startedAt,
      durationWeeks:installed.durationWeeks,generatedRoutineIds:installed.routineIds,
    );
    _settingsNotifier.updateSettings(_getSettingsState().copyWith(
      activeProgram:activeProgram,hasCompletedOnboarding:true));
  }

  Future<void> completeOnboardingFromScratch() async {
    _settingsNotifier.updateSettings(
      _getSettingsState().copyWith(
        hasCompletedOnboarding: true,
        clearActiveProgram: true,
      ),
    );
  }

  Future<void> replaceProgram(
    PresetProgram newPreset,
    bool keepOldRoutines, {
    int? trainingDaysPerWeek,
  }) async {
    final activeProgram = _getSettingsState().activeProgram;

    if (!keepOldRoutines && activeProgram != null) {
      for (final id in activeProgram.generatedRoutineIds) {
        await _routineRepository.deleteRoutine(id);
      }
      _routineListNotifier.refresh();
    }

    await installProgram(
      newPreset,
      trainingDaysPerWeek: trainingDaysPerWeek,
    );
  }

  Future<void> removeActiveProgram({required bool keepGeneratedRoutines}) async {
    final activeProgram = _getSettingsState().activeProgram;
    if (activeProgram == null) return;

    if (!keepGeneratedRoutines) {
      for (final id in activeProgram.generatedRoutineIds) {
        await _routineRepository.deleteRoutine(id);
      }
      _routineListNotifier.refresh();
    }

    _settingsNotifier.updateSettings(
      _getSettingsState().copyWith(
        clearActiveProgram: true,
      ),
    );
  }
}
