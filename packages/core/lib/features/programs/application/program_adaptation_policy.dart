import 'dart:convert';
import 'package:core/domain/models/program_adaptation.dart';
import 'package:core/domain/models/routine.dart';
import 'package:core/domain/models/training_program.dart';
import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/programs/application/program_schedule_projector.dart';
import 'package:core/features/programs/application/program_week_plan.dart';
import 'package:core/features/workout/application/todays_workout_status.dart';

/// Explicit activation input; null workoutId means a declaration only.
typedef ProgramStartCredit = ({DateTime date, String routineId, String? workoutId});

/// Deterministic, pure Dart exception engine. Commands return a new program;
/// the caller persists it before the UI acknowledges success.
class ProgramAdaptationPolicy {
  static DateTime day(DateTime now) {
    final local = now.toLocal();
    return DateTime(local.year, local.month, local.day);
  }

  static bool _pending(PlanOccurrence o) => !o.archived && o.status == PlanOccurrenceStatus.pending;

  static int targetForWeek(TrainingProgram p, Iterable<Routine> routines, DateTime now) {
    final regular = ProgramScheduleProjector.effectiveTargetSessionsPerWeek(p, routines);
    final initial = p.adaptation?.initialWeekTarget;
    return initial != null && TrainingProgram.localWeekStart(now) ==
        TrainingProgram.localWeekStart(p.startedAt) ? initial.clamp(0, regular).toInt() : regular;
  }

  /// Atomic initial ledger. Earlier activity must be explicitly selected; a
  /// declaration has no WorkoutSession, sets, PRs or volume. Only new plans.
  static TrainingProgram startNew(TrainingProgram program, Iterable<Routine> routines,
      DateTime now, Iterable<ProgramStartCredit> credits,
      Iterable<WorkoutSession> history, Iterable<TrainingProgram> programs) {
    if (program.adaptation != null || program.completions.isNotEmpty) {
      throw StateError('El programa ya tiene progreso.');
    }
    final p = program.copyWith(startedAt: now);
    final week = TrainingProgram.localWeekStart(now);
    final today = day(now);
    final regular = ProgramScheduleProjector.effectiveTargetSessionsPerWeek(p, routines);
    final ids = p.routineIds;
    final selected = credits.toList()..sort((a,b)=>a.date.compareTo(b.date));
    final weekdays = ProgramScheduleProjector.effectiveTrainingWeekdays(p,routines);
    final fixed = p.scheduleMode == ProgramScheduleMode.fixed;
    final sequence = p.repeatsWeekly ? p.weeklySequence : ids;
    final rows = <PlanOccurrence>[];
    final completions = <ProgramCompletion>[];
    final bindings = <String,String>{};
    final days = <DateTime>{};
    var cursor = 0;
    var serial = 0;
    if(selected.length > regular || (selected.isNotEmpty && sequence.isEmpty)) {
      throw StateError('Demasiadas sesiones para la primera semana.');
    }
    if(!fixed && !p.repeatsWeekly && selected.isNotEmpty) {
      cursor = ids.indexOf(selected.first.routineId);
    }
    for(final credit in selected) {
      final date = day(credit.date);
      final expected = fixed ? p.fixedWeekdayRoutineIds[date.weekday] :
          cursor >= 0 && cursor < sequence.length ? sequence[cursor] : null;
      if(date.isBefore(week) || !date.isBefore(today) || !days.add(date) ||
          credit.routineId != expected || !ids.contains(credit.routineId)) {
        throw StateError('Las sesiones seleccionadas no coinciden con la secuencia.');
      }
      final existing = history.where((s)=>s.routineId == credit.routineId &&
          day(s.finishedAt)==date && !s.finishedAt.isAfter(now) &&
          TodaysWorkoutStatus.isComplete(s)).toList();
      DateTime completedAt = date;
      final workoutId = credit.workoutId ?? '${p.id}:declared:${date.toIso8601String()}';
      if(credit.workoutId != null) {
        final matches = existing.where((s)=>s.id==credit.workoutId).toList();
        if(matches.length != 1 || programs.any((other)=>_claimed(other,workoutId))) {
          throw StateError('El registro ya está vinculado o no es compatible.');
        }
        completedAt = matches.single.finishedAt;
      } else if(existing.isNotEmpty) {
        throw StateError('Usa el registro existente en lugar de declararlo.');
      }
      final occurrence = '${p.id}:occ:${serial++}';
      rows.add(PlanOccurrence(id:occurrence,week:week,routineId:credit.routineId,
        date:date,status:PlanOccurrenceStatus.completed,workoutId:workoutId));
      completions.add(ProgramCompletion(workoutSessionId:workoutId,routineId:credit.routineId,
        completedAt:completedAt,rotationIndex:ids.indexOf(credit.routineId),programWeek:1,
        declared:credit.workoutId==null));
      if(credit.workoutId!=null)bindings[workoutId]=occurrence;
      if(!fixed)cursor=p.repeatsWeekly?cursor+1:(cursor+1)%sequence.length;
    }
    final blockedToday=history.any((s)=>day(s.finishedAt)==today &&
      !s.finishedAt.isAfter(now)&&TodaysWorkoutStatus.isComplete(s));
    final remainingDates = <DateTime>[
      for(var d=today; d.isBefore(TrainingProgram.shiftCalendarDays(week,7));
          d=TrainingProgram.shiftCalendarDays(d,1))
        if((p.scheduleMode==ProgramScheduleMode.flexible || weekdays.isEmpty || weekdays.contains(d.weekday)) &&
            !history.any((s)=>day(s.finishedAt)==d && !s.finishedAt.isAfter(now) && TodaysWorkoutStatus.isComplete(s))) d,
    ];
    for(final date in remainingDates) {
      if(rows.length>=regular || sequence.isEmpty)break;
      final id=fixed?p.fixedWeekdayRoutineIds[date.weekday]:cursor<sequence.length?sequence[cursor]:null;
      if(id==null || !ids.contains(id))continue;
      rows.add(PlanOccurrence(id:'${p.id}:occ:${serial++}',week:week,routineId:id,
        date:p.scheduleMode==ProgramScheduleMode.flexible?null:date,
        notBefore:blockedToday?remainingDates.first:null));
      if(!fixed)cursor=p.repeatsWeekly?cursor+1:(cursor+1)%sequence.length;
    }
    final state=ProgramAdaptation(week:week,occurrences:rows,bindings:bindings,
      nextSerial:serial,nextUnallocatedRotationIndex:cursor,initialWeekTarget:rows.length);
    return _syncPendingCursor(p.copyWith(completions:completions,adaptation:state));
  }

  static bool canConfigureInitialCredits(TrainingProgram p,DateTime now) {
    final s=p.adaptation;
    return s!=null && s.initialWeekTarget!=null && p.completions.isEmpty &&
      s.week==TrainingProgram.localWeekStart(p.startedAt) &&
      s.week==TrainingProgram.localWeekStart(now) &&
      day(p.startedAt)!=s.week && s.bindings.isEmpty && s.pauses.isEmpty &&
      s.unavailableDays.isEmpty && s.exceptionalAvailableDays.isEmpty && s.dismissedRecordedWorkoutIds.isEmpty &&
      s.nextSerial==s.occurrences.length &&
      (p.sequenceEffectiveAt==null||!p.sequenceEffectiveAt!.isAfter(p.startedAt)) &&
      s.occurrences.indexed.every((entry)=>_pending(entry.$2)&&entry.$2.week==s.week &&
        entry.$2.notBefore==null&&entry.$2.id=='${p.id}:occ:${entry.$1}');
  }

  static TrainingProgram configureInitialCredits(TrainingProgram p,Iterable<Routine> routines,
      DateTime now,Iterable<ProgramStartCredit> credits,
      Iterable<WorkoutSession> history,Iterable<TrainingProgram> programs) {
    if(!canConfigureInitialCredits(p,now))throw StateError('La primera semana ya tiene cambios.');
    return startNew(p.copyWith(clearAdaptation:true),routines,p.startedAt,credits,history,programs);
  }

  static TrainingProgram prepare(TrainingProgram program, Iterable<Routine> routines, DateTime now) {
    final week = TrainingProgram.localWeekStart(now);
    final old = program.adaptation;
    final rolling = program.scheduleMode != ProgramScheduleMode.fixed && !program.repeatsWeekly;
    if (old != null && !week.isAfter(old.week)) {
      if (!rolling || old.nextUnallocatedRotationIndex != null) return _syncPendingCursor(program);
      return _syncPendingCursor(program.copyWith(adaptation: old.copyWith(
        nextUnallocatedRotationIndex: program.normalizedNextRotationIndex)));
    }
    final target = ProgramScheduleProjector.effectiveTargetSessionsPerWeek(program, routines);
    var serial = old?.nextSerial ?? 0;
    var cursor = old?.nextUnallocatedRotationIndex ?? program.normalizedNextRotationIndex;
    if (program.routineIds.isNotEmpty) cursor %= program.routineIds.length;
    final records = <PlanOccurrence>[];
    final current = <PlanOccurrence>[];
    PlanOccurrence make(String id, {DateTime? date, ProgramCompletion? completion}) =>
      PlanOccurrence(id: '${program.id}:occ:${serial++}', week: week,
        routineId: id, date: date,
        status: completion == null ? PlanOccurrenceStatus.pending : PlanOccurrenceStatus.completed,
        workoutId: completion?.workoutSessionId);

    if (old == null) {
      final base = ProgramWeekPlan.calculateBase(program: program, routines: routines, now: now);
      for (final slot in base.slots) {
        current.add(make(slot.routineId, date: slot.date, completion: slot.completion));
        if (rolling && !slot.isCompleted && program.routineIds.isNotEmpty) {
          cursor = (cursor + 1) % program.routineIds.length;
        }
      }
    } else {
      // Carry only unfulfilled rolling positions, bounded by the target.
      // Weekly/fixed plans expire missed positions instead of creating debt.
      final reserved = old.bindings.values.toSet();
      for (final o in old.occurrences) {
        // An in-flight workout retains its original planning week across midnight.
        if (_pending(o) && reserved.contains(o.id)) {
          records.add(o);
        } else if (_pending(o) && o.week == old.week && rolling &&
            current.length < target && program.routineIds.contains(o.routineId)) {
          current.add(o.copyWith(week: week, clearDate: true));
        } else if (_pending(o) && !reserved.contains(o.id)) {
          records.add(o.copyWith(status: PlanOccurrenceStatus.expired));
        } else {
          records.add(o);
        }
      }
      if (program.scheduleMode == ProgramScheduleMode.fixed) {
        for (final slot in ProgramScheduleProjector.projectWeek(program: program,
            routines: routines, weekStart: week)) {
          current.add(make(slot.routineId, date: slot.date));
        }
      } else if (program.repeatsWeekly) {
        for (final id in program.weeklySequence) {
          current.add(make(id));
        }
      } else if (program.routineIds.isNotEmpty) {
        while (current.length < target) {
          current.add(make(program.routineIds[cursor]));
          cursor = (cursor + 1) % program.routineIds.length;
        }
      }
    }
    // Rebuild the dated opportunity labels after rollover for continuous plans.
    if (old != null && program.scheduleMode == ProgramScheduleMode.continuous) {
      final dates = ProgramScheduleProjector.projectWeek(program: program, routines: routines,
        weekStart: week).map((o) => o.date).toList();
      for (var i = 0; i < current.length && i < dates.length; i++) {
        if (current[i].notBefore == null) current[i] = current[i].copyWith(date: dates[i]);
      }
    }
    final adaptation = (old ?? ProgramAdaptation(week: week)).copyWith(
      week: week, occurrences: [...records, ...current], nextSerial: serial,
      nextUnallocatedRotationIndex: cursor,
      unavailableDays: old?.unavailableDays.where((d) => !d.isBefore(week)).toList() ?? const [],
      exceptionalAvailableDays: old?.exceptionalAvailableDays.where((d)=>TrainingProgram.localWeekStart(d)==week).toList() ?? const []);
    return _syncPendingCursor(program.copyWith(adaptation: adaptation));
  }

  /// Expose the unresolved routine rather than the allocation cursor.
  static TrainingProgram _syncPendingCursor(TrainingProgram p) {
    if (p.scheduleMode == ProgramScheduleMode.fixed || p.repeatsWeekly ||
        p.adaptation == null || p.adaptation!.nextUnallocatedRotationIndex == null || p.routineIds.isEmpty) return p;
    for (final row in current(p)) {
      if (!_pending(row)) continue;
      final index = p.routineIds.indexOf(row.routineId);
      if (index >= 0) return p.nextRotationIndex == index ? p : p.copyWith(nextRotationIndex: index);
    }
    final index = p.adaptation!.nextUnallocatedRotationIndex! % p.routineIds.length;
    return p.nextRotationIndex == index ? p : p.copyWith(nextRotationIndex: index);
  }

  static List<PlanOccurrence> current(TrainingProgram program) =>
    program.adaptation!.occurrences.where((o) => !o.archived && o.week == program.adaptation!.week).toList();

  /// Replace only future, unbound occurrences when the template changes.
  /// Retain pauses, history, old bindings and archived identities.
  static TrainingProgram rebase(TrainingProgram existing, TrainingProgram edited,
      Iterable<Routine> routines, DateTime now) {
    final old = existing.adaptation!;
    final bound = old.bindings.values.toSet();
    if (old.occurrences.any((o) => _pending(o) && bound.contains(o.id))) {
      throw StateError('Finaliza o descarta el entrenamiento vinculado antes de editar.');
    }
    // Preserve compatible adjusted occurrences for the current week.
    // A structural edit that cannot preserve them fails before writing.
    final adjusted = old.week==TrainingProgram.localWeekStart(now) &&
      (current(existing).any((o)=>o.status==PlanOccurrenceStatus.omitted||
        (_pending(o)&&o.notBefore!=null)) ||
        old.changes.any((c)=>c.week==old.week&&!c.reverted&&
          c.label=='Intercambiar sesiones'));
    if(adjusted) {
      final rows=current(existing);
      final compatible=existing.scheduleMode!=ProgramScheduleMode.fixed&&
        edited.scheduleMode!=ProgramScheduleMode.fixed&&existing.routineIds.isNotEmpty&&edited.routineIds.isNotEmpty&&
        targetForWeek(existing,routines,now)==targetForWeek(edited,routines,now)&&
        rows.every((o)=>edited.routineIds.contains(o.routineId));
      if(!compatible) {
        throw StateError('Hay ajustes de sesiones que no son compatibles con esta estructura. Revisa la planificación antes de cambiarla.');
      }
      final priorCursor=old.nextUnallocatedRotationIndex??existing.normalizedNextRotationIndex;
      final nextId=existing.routineIds[priorCursor%existing.routineIds.length];
      final idx=edited.routineIds.indexOf(nextId);
      return _syncPendingCursor(edited.copyWith(adaptation:old.copyWith(
        nextUnallocatedRotationIndex:idx<0?edited.normalizedNextRotationIndex:idx)));
    }
    final next = prepare(edited.copyWith(clearAdaptation: true), routines, now);
    var fresh = next.adaptation!;
    if(old.initialWeekTarget!=null &&
        fresh.week==TrainingProgram.localWeekStart(existing.startedAt)) {
      final limit=targetForWeek(existing,routines,now).clamp(0,
        ProgramScheduleProjector.effectiveTargetSessionsPerWeek(edited,routines)).toInt();
      final completed=fresh.occurrences.where((o)=>!_pending(o)).toList();
      final pending=fresh.occurrences.where((o)=>_pending(o) &&
        (edited.scheduleMode!=ProgramScheduleMode.fixed ||
          o.date==null || !o.date!.isBefore(day(now))))
        .take((limit-completed.length).clamp(0,7).toInt()).toList();
      final rolling=edited.scheduleMode!=ProgramScheduleMode.fixed&&!edited.repeatsWeekly;
      final cursor=rolling&&pending.isNotEmpty
        ? (edited.routineIds.indexOf(pending.last.routineId)+1)%edited.routineIds.length
        : edited.normalizedNextRotationIndex;
      fresh=fresh.copyWith(occurrences:[...completed,...pending],
        nextUnallocatedRotationIndex:cursor,initialWeekTarget:limit);
    }
    var serial = old.nextSerial;
    final rows = <PlanOccurrence>[
      for (final o in old.occurrences)
        if (o.week == fresh.week)
          o.copyWith(archived: true, status: _pending(o) ? PlanOccurrenceStatus.expired : o.status)
        else o,
      for (final o in fresh.occurrences)
        PlanOccurrence(id: '${edited.id}:occ:${serial++}', week: o.week,
          routineId: o.routineId, date: o.date, notBefore: o.notBefore,
          status: o.status, workoutId: o.workoutId),
    ];
    return _syncPendingCursor(next.copyWith(adaptation: old.copyWith(week: fresh.week,
      occurrences: rows, nextSerial: serial,
      nextUnallocatedRotationIndex: fresh.nextUnallocatedRotationIndex,
      initialWeekTarget:fresh.initialWeekTarget,
      unavailableDays: old.unavailableDays.where((d)=>!d.isBefore(fresh.week)).toList(),
      exceptionalAvailableDays: old.exceptionalAvailableDays.where((d)=>TrainingProgram.localWeekStart(d)==fresh.week).toList())));
  }

  static DateTime? availableDate(TrainingProgram program, Iterable<Routine> routines,
      PlanOccurrence occurrence, DateTime now) {
    var candidate = day(now);
    final fixed = program.scheduleMode == ProgramScheduleMode.fixed;
    final flexible = program.scheduleMode == ProgramScheduleMode.flexible;
    final lower = occurrence.notBefore ?? (fixed ? occurrence.date : null);
    if (fixed && lower == null) return null;
    if (lower != null && lower.isAfter(candidate)) candidate = day(lower);
    if (fixed && occurrence.notBefore == null && occurrence.date != null &&
        occurrence.date!.isBefore(day(now))) return null;
    final pauses = program.adaptation!.pauses;
    final usedDays = program.completions.where((c) => !c.completedAt.isAfter(now))
        .map((c) => day(c.completedAt)).toSet();
    for (var i = 0; i < 370; i++) {
      if (fixed && lower != null && candidate != day(lower)) return null;
      if (usedDays.contains(candidate) || program.adaptation!.unavailableDays.contains(candidate)) {
        candidate = TrainingProgram.shiftCalendarDays(candidate, 1);
        continue;
      }
      final relevant = pauses.where((p) => (p.routineId == null ||
          p.routineId == occurrence.routineId) && p.activeAt(candidate == day(now) ? now : candidate));
      if (relevant.any((p) => p.endsAt == null)) return null;
      // A user-confirmed recovery can explicitly use a normally free day.
      final explicitDay = occurrence.notBefore != null && candidate == day(occurrence.notBefore!);
      if (relevant.isEmpty && (flexible || fixed || explicitDay || program.adaptation!.exceptionalAvailableDays.contains(candidate) ||
          ProgramScheduleProjector.isTrainingDay(program, routines, candidate))) {
        if ((!program.repeatsWeekly && !fixed) || TrainingProgram.localWeekStart(candidate) == occurrence.week) {
          return candidate;
        }
        return null;
      }
      candidate = TrainingProgram.shiftCalendarDays(candidate, 1);
    }
    return null;
  }

  /// Forecast the next week assuming the remaining available positions are
  /// completed. Real rollover still retains genuinely uncompleted positions.
  /// A paused or explicitly deferred position is not silently forecast as done.
  static List<String> forecastNextWeek(TrainingProgram p, Iterable<Routine> routines,
      DateTime now) {
    final state = p.adaptation!;
    final nextMonday = TrainingProgram.shiftCalendarDays(state.week, 7);
    final rolling = p.scheduleMode != ProgramScheduleMode.fixed && !p.repeatsWeekly;
    if (!rolling) {
      return List.unmodifiable(current(prepare(p, routines, nextMonday)).map((o) => o.routineId));
    }
    final target = ProgramScheduleProjector.effectiveTargetSessionsPerWeek(p, routines);
    final ids = p.routineIds;
    if (ids.isEmpty) return const [];
    final assumed = _forecastRemainingIds(p,routines,now);
    final retained = <String>[
      for(final o in current(p).where(_pending))
        if(ids.contains(o.routineId) && !assumed.contains(o.id)) o.routineId,
    ];
    return List.unmodifiable([
      ...retained.take(target),
      for (var i = 0; i < target - retained.length; i++)
        ids[((state.nextUnallocatedRotationIndex ?? p.normalizedNextRotationIndex) + i) % ids.length],
    ]);
  }

  static Set<String> _forecastRemainingIds(TrainingProgram p, Iterable<Routine> routines, DateTime now) {
    final target = targetForWeek(p,routines,now);
    final completed = p.completionsInLocalWeek(now).where((c)=>!c.completedAt.isAfter(now)).length;
    final remaining = (target - completed).clamp(0, target).toInt();
    return projectedDates(p, routines, now).keys.take(remaining).toSet();
  }

  static List<String> forecastRemainingThisWeek(TrainingProgram p, Iterable<Routine> routines, DateTime now) {
    final ids=_forecastRemainingIds(p,routines,now);
    final byId = {for (final o in current(p)) o.id: o.routineId};
    return [for (final id in ids) if (byId.containsKey(id)) byId[id]!];
  }

  /// Assign at most one opportunity per day for the continuous forecast.
  static Map<String, DateTime> projectedDates(TrainingProgram p,
      Iterable<Routine> routines, DateTime now) {
    final rows = current(p).where((o) => _pending(o) && p.routineIds.contains(o.routineId)).toList();
    final result = <String, DateTime>{};
    final today = day(now);
    final end = TrainingProgram.shiftCalendarDays(p.adaptation!.week, 7);
    final used = p.completions.where((c) => !c.completedAt.isAfter(now))
        .map((c) => day(c.completedAt)).toSet();
    for (var date = today; date.isBefore(end); date = TrainingProgram.shiftCalendarDays(date, 1)) {
      if (used.contains(date)) continue;
      final instant = date == today ? now : date;
      final candidates = [...rows.where((o)=>o.notBefore==date),
        ...rows.where((o)=>o.notBefore!=date)];
      for (final row in candidates) {
        if (result.containsKey(row.id)) continue;
        if (availableDate(p, routines, row, instant) == date) {
          result[row.id] = date;
          break;
        }
      }
    }
    return result;
  }

  /// Dated occurrences use the same opportunity as the calendar.
  /// Only rolling debt may extend beyond this week.
  static DateTime? scheduledOpportunity(TrainingProgram program,
      Iterable<Routine> routines, PlanOccurrence occurrence, DateTime now) {
    final date = availableDate(program, routines, occurrence, now);
    if (date == null || program.scheduleMode == ProgramScheduleMode.flexible) return date;
    final projected = projectedDates(program, routines, now)[occurrence.id];
    if (projected != null) return projected;
    final end = TrainingProgram.shiftCalendarDays(program.adaptation!.week, 7);
    return !date.isBefore(end) ? date : null;
  }

  static PlanOccurrence? nextOccurrence(TrainingProgram program, Iterable<Routine> routines, DateTime now, {String? excludingOccurrenceId}) {
    if (program.adaptation!.programPausedAt(now)) return null;
    final candidates = current(program).where((o) => _pending(o) && o.id != excludingOccurrenceId &&
      program.routineIds.contains(o.routineId) &&
      !program.adaptation!.routinePausedAt(o.routineId, now) &&
      !program.adaptation!.bindings.containsValue(o.id)).toList();
    PlanOccurrence? result;
    DateTime? earliest;
    for (final occurrence in candidates) {
      final date = scheduledOpportunity(program, routines, occurrence, now);
      if (date == null) continue;
      if (earliest == null || date.isBefore(earliest)) {
        earliest = date;
        result = occurrence;
      }
    }
    return result;
  }

  static TrainingProgram _replace(TrainingProgram p, List<PlanOccurrence> rows) =>
    _syncPendingCursor(p.copyWith(adaptation: p.adaptation!.copyWith(occurrences: rows)));

  static int _index(TrainingProgram p, String slotId) {
    final i = p.adaptation!.occurrences.indexWhere((o) => o.id == slotId &&
        o.week == p.adaptation!.week && _pending(o));
    if (i < 0) throw StateError('La sesión ya no está pendiente.');
    if (p.adaptation!.bindings.containsValue(slotId)) {
      throw StateError('La sesión ya está vinculada a un entrenamiento.');
    }
    return i;
  }

  static TrainingProgram postpone(TrainingProgram program, Iterable<Routine> routines,
      String slotId, DateTime now, DateTime until) {
    final p = prepare(program, routines, now);
    final rows = p.adaptation!.occurrences.toList();
    final index = _index(p, slotId);
    if (day(until).isBefore(day(now))) throw ArgumentError('Fecha anterior a hoy.');
    final date = day(until);
    if ((p.repeatsWeekly || p.scheduleMode == ProgramScheduleMode.fixed) &&
        TrainingProgram.localWeekStart(date) != p.adaptation!.week) {
      throw ArgumentError('Recupera esta sesión dentro de la semana actual.');
    }
    if (p.adaptation!.unavailableDays.contains(date)) {
      throw StateError('La fecha está bloqueada. Corrige primero la disponibilidad.');
    }
    if (p.scheduleMode == ProgramScheduleMode.fixed) {
      _validateFixedDate(p, rows[index].id, date, now);
    }
    final slot = rows.removeAt(index).copyWith(notBefore: date,
      date: p.scheduleMode == ProgramScheduleMode.flexible ? null : date);
    rows.add(slot);
    return _replace(p, rows);
  }

  static void _validateFixedDate(TrainingProgram p, String id, DateTime date,
      DateTime now) {
    if (date.isBefore(day(now)) ||
        TrainingProgram.localWeekStart(date) != p.adaptation!.week ||
        p.adaptation!.unavailableDays.contains(date) ||
        p.completions.any((c)=>day(c.completedAt)==date) ||
        current(p).any((o)=>o.id!=id && _pending(o) &&
          (o.notBefore??o.date)==date)) {
      throw StateError('La fecha no está disponible. Elige otra o intercambia sesiones.');
    }
  }

  /// Cancel the date restriction without guessing an original position.
  /// The journal can exactly reverse a recent postponement; legacy rows
  /// instead keep their current order. Fixed slots require an explicit date.
  static TrainingProgram cancelPostponement(TrainingProgram program,
      Iterable<Routine> routines, String slotId, DateTime now,
      {DateTime? fixedDate, bool prioritize = false}) {
    final p = prepare(program, routines, now);
    final rows = p.adaptation!.occurrences.toList();
    final index = _index(p, slotId);
    if (rows[index].notBefore == null &&
        p.scheduleMode != ProgramScheduleMode.fixed) {
      throw StateError('La sesión no tiene una fecha que corregir.');
    }
    if (p.scheduleMode == ProgramScheduleMode.fixed) {
      if (fixedDate == null) throw ArgumentError('Selecciona una fecha.');
      final date = day(fixedDate);
      _validateFixedDate(p, slotId, date, now);
      rows[index] = rows[index].copyWith(date: date, clearNotBefore: true);
    } else {
      final restored=rows[index].copyWith(clearNotBefore: true, clearDate: true);
      if(prioritize) {
        rows.removeAt(index);
        final first=rows.indexWhere((o)=>o.week==p.adaptation!.week&&_pending(o));
        rows.insert(first<0?rows.length:first,restored);
      } else {
        rows[index]=restored;
      }
    }
    return _replace(p, rows);
  }

  /// Swap two pending positions, including dates; no historical row changes.
  static TrainingProgram exchange(TrainingProgram program, Iterable<Routine> routines,
      String first, String second, DateTime now) {
    final p = prepare(program, routines, now);
    final rows = p.adaptation!.occurrences.toList();
    final a = _index(p, first), b = _index(p, second);
    final x = rows[a], y = rows[b];
    rows[a] = y.copyWith(date: x.date, clearDate: x.date == null,
        notBefore: x.notBefore, clearNotBefore: x.notBefore == null);
    rows[b] = x.copyWith(date: y.date, clearDate: y.date == null,
        notBefore: y.notBefore, clearNotBefore: y.notBefore == null);
    return _replace(p, rows);
  }

  static TrainingProgram omit(TrainingProgram program, Iterable<Routine> routines,
      String slotId, DateTime now) {
    final p = prepare(program, routines, now);
    final rows = p.adaptation!.occurrences.toList();
    final index = _index(p, slotId);
    rows[index] = rows[index].copyWith(status: PlanOccurrenceStatus.omitted);
    return _replace(p, rows);
  }

  /// Recover a missed fixed slot today, optionally displacing today's slot.
  /// The original weekly template is not edited.
  static TrainingProgram recover(TrainingProgram program, Iterable<Routine> routines,
      String slotId, DateTime now, {bool shiftFollowing = false}) {
    final p = prepare(program, routines, now);
    final rows = p.adaptation!.occurrences.toList();
    final index = _index(p, slotId);
    final today = day(now);
    final state = p.adaptation!;
    if (state.unavailableDays.contains(today) ||
        state.routinePausedAt(rows[index].routineId, now) ||
        p.completions.any((c)=>day(c.completedAt)==today)) {
      throw StateError('Hoy no está disponible. Revisa la disponibilidad o la pausa.');
    }
    final fixed = p.scheduleMode == ProgramScheduleMode.fixed;
    if (fixed && !shiftFollowing) _validateFixedDate(p, slotId, today, now);
    final recovered = rows.removeAt(index).copyWith(
      notBefore: today, date: p.scheduleMode == ProgramScheduleMode.flexible ? null : today);
    if (shiftFollowing && fixed) {
      // Displace only the conflicting chain. Never invent dates beyond this
      // week or consume a blocked day. Unplaceable slots remain undated.
      final end = TrainingProgram.shiftCalendarDays(state.week, 7);
      var occupied = today;
      final future = rows.where((o)=>o.week==state.week && _pending(o) &&
        o.date!=null && !o.date!.isBefore(today)).toList()
        ..sort((a,b)=>a.date!.compareTo(b.date!));
      for (final row in future) {
        if (row.date!.isAfter(occupied)) {
          occupied = row.date!;
          continue;
        }
        if (state.bindings.containsValue(row.id)) {
          throw StateError('Hay una sesión vinculada en la fecha en conflicto.');
        }
        var next = TrainingProgram.shiftCalendarDays(occupied, 1);
        while (next.isBefore(end) &&
            (!isAvailableOn(p,routines,next) ||
             state.routinePausedAt(row.routineId,next) ||
             p.completions.any((c)=>day(c.completedAt)==next))) {
          next = TrainingProgram.shiftCalendarDays(next,1);
        }
        final i = rows.indexWhere((o)=>o.id==row.id);
        if (!next.isBefore(end)) {
          rows[i] = row.copyWith(clearDate:true,clearNotBefore:true);
          occupied = end;
        } else {
          rows[i] = row.copyWith(date:next,notBefore:next);
          occupied = next;
        }
      }
    }
    final firstPending = rows.indexWhere((o) => o.week == p.adaptation!.week && _pending(o));
    rows.insert(firstPending < 0 ? rows.length : firstPending, recovered);
    return _replace(p, rows);
  }

  /// A previous week's expired/omitted position may be explicitly recovered.
  /// Replace one unbound pending position in the current week; the displaced
  /// occurrence is omitted, never falsely completed. No unbounded debt.
  static TrainingProgram recoverPrevious(TrainingProgram program, Iterable<Routine> routines,
      String previousId, String replaceId, DateTime now) {
    final p = prepare(program, routines, now);
    final rows = p.adaptation!.occurrences.toList();
    final old = rows.indexWhere((o) => o.id == previousId && !o.archived &&
        o.week.isBefore(p.adaptation!.week) &&
        (o.status == PlanOccurrenceStatus.expired || o.status == PlanOccurrenceStatus.omitted));
    if (old < 0 || !p.routineIds.contains(rows[old].routineId)) {
      throw StateError('La sesión anterior ya no se puede recuperar.');
    }
    final index = _index(p, replaceId);
    final replaced = rows[index];
    final restored = rows[old].copyWith(week: p.adaptation!.week,
        status: PlanOccurrenceStatus.pending, date: replaced.date,
        clearDate: replaced.date == null, notBefore: day(now));
    rows[index] = replaced.copyWith(status: PlanOccurrenceStatus.omitted);
    // Retain unique occurrence identity; move rather than clone.
    rows.removeAt(old);
    final at = rows.indexWhere((o) => o.id == replaceId);
    rows.insert(at, restored);
    return _replace(p, rows);
  }

  static TrainingProgram pause(TrainingProgram program, Iterable<Routine> routines,
      DateTime now, {Set<String>? routineIds, DateTime? until}) {
    if (until != null && !until.isAfter(now)) throw ArgumentError('La pausa debe terminar después de ahora.');
    if (routineIds != null && (routineIds.isEmpty || !routineIds.every(program.routineIds.contains))) {
      throw ArgumentError('Selecciona rutinas del programa.');
    }
    final p = prepare(program, routines, now);
    final state = p.adaptation!;
    var serial = state.nextSerial;
    final targets = routineIds == null ? <String?>[null] : routineIds.cast<String?>();
    return p.copyWith(adaptation: state.copyWith(nextSerial: serial + targets.length,
      pauses: [...state.pauses, for (final id in targets)
        PlanPause(id: '${p.id}:pause:${serial++}', startedAt: now, endsAt: until, routineId: id)]));
  }

  static TrainingProgram resume(TrainingProgram program, DateTime now, {Set<String>? routineIds}) {
    final state = program.adaptation;
    if (state == null) return program;
    return program.copyWith(adaptation: state.copyWith(pauses: [
      for (final pause in state.pauses)
        if (pause.activeAt(now) && (routineIds == null ? pause.routineId == null :
            routineIds.contains(pause.routineId))) pause.endAt(now) else pause,
    ]));
  }

  /// Cancel an unexecuted change by resetting the current pending dates/order
  /// is intentionally not implicit: callers can reverse an exchange or move
  /// a pending slot. Omitted slots can be restored while the week is current.
  static TrainingProgram restoreOmitted(TrainingProgram program, Iterable<Routine> routines,
      String slotId, DateTime now) {
    final p = prepare(program, routines, now);
    final rows = p.adaptation!.occurrences.toList();
    final i = rows.indexWhere((o) => o.id == slotId && o.week == p.adaptation!.week && !o.archived &&
        o.status == PlanOccurrenceStatus.omitted);
    if (i < 0) throw StateError('La sesión no se puede recuperar.');
    rows[i] = rows[i].copyWith(status: PlanOccurrenceStatus.pending);
    return _replace(p, rows);
  }

  /// Advance only the currently offered occurrence, without editing weekdays.
  /// The original day is optional temporary unavailability, not a completion.
  static TrainingProgram advance(TrainingProgram program, Iterable<Routine> routines,
      String slotId, DateTime now, DateTime expectedDate, {bool restOriginal = true}) {
    final p = prepare(program, routines, now);
    final today = day(now), original = day(expectedDate);
    final row = p.adaptation!.occurrences[_index(p, slotId)];
    final next = nextOccurrence(p, routines, now);
    final view=ProgramWeekPlan.calculate(program:p,routines:routines,now:now);
    final rolling=p.scheduleMode!=ProgramScheduleMode.fixed&&!p.repeatsWeekly;
    final originalWeek=TrainingProgram.localWeekStart(original);
    final nextWeek=TrainingProgram.shiftCalendarDays(p.adaptation!.week,7);
    final crossesWeek=originalWeek!=p.adaptation!.week;
    if (!p.isActive || next?.id != slotId || scheduledOpportunity(p,routines,row,now) != original ||
        !original.isAfter(today) || view.goalReached || view.nextSuggestion?.occurrenceId!=slotId ||
        (crossesWeek&&(!rolling||originalWeek!=nextWeek)) ||
        p.adaptation!.occurrences.any((o)=>_pending(o)&&p.adaptation!.bindings.containsValue(o.id)) ||
        p.adaptation!.routinePausedAt(row.routineId,now) ||
        p.adaptation!.unavailableDays.contains(today) ||
        p.completions.any((c)=>day(c.completedAt)==today)) {
      throw StateError('La sesión ya no se puede adelantar a hoy.');
    }
    var result = recover(p,routines,slotId,now);
    if (restOriginal) {
      result = result.copyWith(adaptation:result.adaptation!.copyWith(
        unavailableDays:{...result.adaptation!.unavailableDays,original}.toList()..sort(),
        exceptionalAvailableDays:result.adaptation!.exceptionalAvailableDays.where((d)=>d!=original).toList()));
    }
    return result;
  }

  static bool _claimed(TrainingProgram program, String workoutId) =>
      program.completions.any((c)=>c.workoutSessionId==workoutId) ||
      (program.adaptation?.bindings[workoutId]?.isNotEmpty ?? false) ||
      (program.adaptation?.occurrences.any((o)=>o.workoutId==workoutId) ?? false);

  /// Read-only candidate check. Same-week correction only, using stored IDs
  /// and complete effective sets. Independent history is never auto-attributed.
  static bool canLinkRecorded(TrainingProgram prepared, PlanOccurrence row,
      WorkoutSession session, DateTime now, Iterable<TrainingProgram> programs) {
    final state=prepared.adaptation;
    if(!prepared.isActive || state==null || !_pending(row) || row.week!=state.week ||
        state.week!=TrainingProgram.localWeekStart(now) ||
        !current(prepared).any((o)=>o.id==row.id&&o.routineId==row.routineId&&_pending(o)) ||
        state.bindings.containsValue(row.id) || session.routineId!=row.routineId ||
        !prepared.routineIds.contains(row.routineId) ||
        session.startedAt.isBefore(prepared.startedAt) ||
        (prepared.sequenceEffectiveAt!=null && session.startedAt.isBefore(prepared.sequenceEffectiveAt!)) ||
        session.finishedAt.isBefore(session.startedAt) || session.finishedAt.isAfter(now) ||
        TrainingProgram.localWeekStart(session.finishedAt)!=state.week ||
        state.routinePausedAt(row.routineId,session.startedAt) ||
        prepared.completions.any((c)=>day(c.completedAt)==day(session.finishedAt)) ||
        _claimed(prepared,session.id) || programs.any((p)=>_claimed(p,session.id)))return false;
    return TodaysWorkoutStatus.isComplete(session);
  }

  static TrainingProgram linkRecorded(TrainingProgram program, Iterable<Routine> routines,
      String slotId, WorkoutSession session, DateTime now, Iterable<TrainingProgram> programs,
      {DateTime? restDay}) {
    final p=prepare(program,routines,now);
    final state=p.adaptation!;
    // A repeated identical request is harmless, not a second completion.
    if(state.bindings[session.id]==slotId && p.completions.any((c)=>c.workoutSessionId==session.id))return p;
    final index=_index(p,slotId);
    final row=state.occurrences[index];
    final target=targetForWeek(p,routines,now);
    if(p.completionsInLocalWeek(now).where((c)=>!c.completedAt.isAfter(now)).length>=target ||
        !canLinkRecorded(p,row,session,now,programs))throw StateError('El entrenamiento no se puede vincular.');
    final days={...state.unavailableDays};
    if(restDay!=null){
      final rest=day(restDay);
      final planned=scheduledOpportunity(p,routines,row,now);
      if(rest!=planned || !rest.isAfter(day(session.finishedAt)) ||
          rest.isBefore(day(now)) || TrainingProgram.localWeekStart(rest)!=state.week ||
          p.completions.any((c)=>day(c.completedAt)==rest))throw StateError('El día de descanso cambió.');
      days.add(rest);
    }
    final rows=state.occurrences.toList();
    rows[index]=row.copyWith(retrospective:true,
      retrospectiveRestDay:restDay!=null && !state.unavailableDays.contains(day(restDay))
        && !state.exceptionalAvailableDays.contains(day(restDay)) ? day(restDay) : null);
    final linked=p.copyWith(adaptation:state.copyWith(occurrences:rows,
      bindings:{...state.bindings,session.id:slotId},unavailableDays:days.toList()..sort(),
      exceptionalAvailableDays:state.exceptionalAvailableDays.where((d)=>!days.contains(d)).toList(),
      dismissedRecordedWorkoutIds:state.dismissedRecordedWorkoutIds.where((id)=>id!=session.id).toList()));
    return reconcile(linked,[session]);
  }

  static TrainingProgram dismissRecorded(TrainingProgram program, Iterable<Routine> routines,
      String workoutId, DateTime now) {
    final p=prepare(program,routines,now), state=p.adaptation!;
    if(state.dismissedRecordedWorkoutIds.contains(workoutId))return p;
    return p.copyWith(adaptation:state.copyWith(dismissedRecordedWorkoutIds:[...state.dismissedRecordedWorkoutIds,workoutId]));
  }

  /// Undo only an explicitly retrospective current-week attribution.
  /// Keep the independent workout and explicit availability preferences.
  static TrainingProgram unlinkRecorded(TrainingProgram program, Iterable<Routine> routines,
      String slotId, DateTime now, {bool restoreGeneratedRest = false}) {
    final p=prepare(program,routines,now), state=p.adaptation!;
    final rows=state.occurrences.toList();
    final i=rows.indexWhere((o)=>o.id==slotId&&o.week==state.week&&!o.archived&&
      o.status==PlanOccurrenceStatus.completed&&o.retrospective);
    if(i<0)throw StateError('No se puede corregir esta vinculación.');
    final id=rows[i].workoutId;
    if(id==null||state.bindings[id]!=slotId)throw StateError('Vinculación no disponible.');
    final rest = rows[i].retrospectiveRestDay;
    final clearRest = restoreGeneratedRest && rest != null && !rest.isBefore(day(now)) &&
      !rows.any((o)=>o.id!=slotId && o.retrospectiveRestDay==rest);
    rows[i]=rows[i].copyWith(status:PlanOccurrenceStatus.pending,clearWorkoutId:true,
      retrospective:false,clearRetrospectiveRestDay:true);
    return _syncPendingCursor(p.copyWith(
      completions:List.unmodifiable(p.completions.where((c)=>c.workoutSessionId!=id)),
      adaptation:state.copyWith(occurrences:rows,bindings:{...state.bindings,id:''},
        unavailableDays:clearRest?state.unavailableDays.where((d)=>d!=rest).toList():state.unavailableDays,
        dismissedRecordedWorkoutIds:{...state.dismissedRecordedWorkoutIds,id}.toList())));
  }

  static TrainingProgram bind(TrainingProgram program, Iterable<Routine> routines,
      String workoutId, String routineId, DateTime now, {String? slotId, bool independent = false}) {
    final p = prepare(program, routines, now);
    final state = p.adaptation!;
    if (state.bindings.containsKey(workoutId)) return p;
    String binding = '';
    if (!independent) {
      final target = targetForWeek(p, routines, now);
      final completed = p.completionsInLocalWeek(now).where((c) => !c.completedAt.isAfter(now)).length;
      if (target <= 0 || completed >= target) {
        throw StateError('Objetivo semanal cumplido. Entrena de forma independiente.');
      }
      final selected = slotId == null ? nextOccurrence(p, routines, now) :
          state.occurrences[_index(p, slotId)];
      if (selected == null || selected.routineId != routineId ||
          state.routinePausedAt(routineId, now) ||
          state.bindings.containsValue(selected.id)) {
        throw StateError('Adapta la planificación o inicia una sesión independiente.');
      }
      final date = scheduledOpportunity(p, routines, selected, now);
      if (date == null || date.isAfter(day(now))) {
        throw StateError('La sesión todavía no está disponible.');
      }
      binding = selected.id;
    }
    return p.copyWith(adaptation: state.copyWith(bindings: {...state.bindings, workoutId: binding}));
  }

  static bool isAvailableOn(TrainingProgram p,Iterable<Routine> routines,DateTime date) {
    final d=day(date), state=p.adaptation;
    return !(state?.unavailableDays.contains(d)??false) &&
      ((state?.exceptionalAvailableDays.contains(d)??false) ||
        ProgramScheduleProjector.isTrainingDay(p,routines,d));
  }

  /// Remaining dates only; keep actual work, pauses and original template.
  static TrainingProgram setWeeklyAvailability(TrainingProgram program,Iterable<Routine> routines,
      DateTime now,Iterable<DateTime> unavailable,Iterable<DateTime> exceptional) {
    final p=prepare(program,routines,now), state=p.adaptation!;
    final today=day(now), end=TrainingProgram.shiftCalendarDays(state.week,7);
    final blocked=unavailable.map(day).toSet(), added=exceptional.map(day).toSet();
    final completed=p.completions.map((c)=>day(c.completedAt)).toSet();
    if(blocked.intersection(added).isNotEmpty ||
      [...blocked,...added].any((d)=>d.isBefore(today)||!d.isBefore(end)||completed.contains(d)) ||
      state.occurrences.any((o)=>_pending(o)&&state.bindings.containsValue(o.id))) {
      throw StateError('La disponibilidad ya no se puede modificar.');
    }
    return p.copyWith(adaptation:state.copyWith(
      occurrences:[for(final o in state.occurrences)
        if(o.retrospectiveRestDay!=null&&!o.retrospectiveRestDay!.isBefore(today)&&o.retrospectiveRestDay!.isBefore(end)&&!blocked.contains(o.retrospectiveRestDay))
          o.copyWith(clearRetrospectiveRestDay:true) else o],
      unavailableDays:{...state.unavailableDays.where((d)=>d.isBefore(today)||!d.isBefore(end)),...blocked}.toList()..sort(),
      exceptionalAvailableDays:{...state.exceptionalAvailableDays.where((d)=>d.isBefore(today)),...added}.toList()..sort()));
  }

  /// Three-state date overrides: null = habitual, true = available,
  /// false = unavailable. Untouched dates retain their exact prior meaning.
  static bool? availabilityOverride(TrainingProgram p, DateTime date) {
    final d = day(date);
    if (p.adaptation?.unavailableDays.contains(d) ?? false) return false;
    if (p.adaptation?.exceptionalAvailableDays.contains(d) ?? false) return true;
    return null;
  }

  static TrainingProgram editAvailability(TrainingProgram program,
      Iterable<Routine> routines, DateTime now, Map<DateTime,bool?> edits) {
    final p = prepare(program,routines,now), state = p.adaptation!;
    final today = day(now);
    final end = TrainingProgram.shiftCalendarDays(state.week,7);
    final changed = {for(final e in edits.entries)
      if(availabilityOverride(p,e.key)!=e.value) day(e.key):e.value};
    if(changed.keys.any((d)=>d.isBefore(today)||!d.isBefore(end)||
      p.completions.any((c)=>day(c.completedAt)==d))) {
      throw StateError('La disponibilidad cambió.');
    }
    if(changed.isEmpty) return p;
    final blocked = state.unavailableDays.where((d)=>!d.isBefore(today)&&d.isBefore(end)).toSet();
    final exceptional = state.exceptionalAvailableDays.where((d)=>!d.isBefore(today)&&d.isBefore(end)).toSet();
    for(final e in changed.entries) {
      blocked.remove(e.key);
      exceptional.remove(e.key);
      if(e.value==false) blocked.add(e.key);
      if(e.value==true) exceptional.add(e.key);
    }
    final updated = setWeeklyAvailability(p,routines,now,blocked,exceptional);
    return updated.copyWith(adaptation:updated.adaptation!.copyWith(occurrences:[
      for(final o in updated.adaptation!.occurrences)
        if(changed.containsKey(o.retrospectiveRestDay))
          o.copyWith(clearRetrospectiveRestDay:true) else o,
    ]));
  }

  /// Swap an opportunity, not the rotation. Fixed plans move the exact slot.
  static TrainingProgram exchangeRestDay(TrainingProgram program,Iterable<Routine> routines,
      DateTime now,DateTime from,DateTime to) {
    final p=prepare(program,routines,now), state=p.adaptation!;
    final a=day(from), b=day(to), today=day(now);
    if(a.isBefore(today)||b.isBefore(today)||a==b||
        TrainingProgram.localWeekStart(a)!=state.week||TrainingProgram.localWeekStart(b)!=state.week||
        !isAvailableOn(p,routines,a)||isAvailableOn(p,routines,b) ||
        p.completions.any((c)=>day(c.completedAt)==a||day(c.completedAt)==b)||
        state.programPausedAt(now))throw StateError('Los días ya no están disponibles para intercambiar.');
    final next=setWeeklyAvailability(p,routines,now,
      {...state.unavailableDays.where((d)=>!d.isBefore(today)&&TrainingProgram.localWeekStart(d)==state.week)}..remove(b)..add(a),
      {...state.exceptionalAvailableDays.where((d)=>!d.isBefore(today)&&TrainingProgram.localWeekStart(d)==state.week)}..remove(a)..add(b));
    if(p.scheduleMode!=ProgramScheduleMode.fixed)return next;
    final candidates=current(p).where((o)=>_pending(o)&&day(o.notBefore??o.date??today)==a).toList();
    if(candidates.length!=1||current(p).any((o)=>_pending(o)&&(o.notBefore??o.date)==b))
      throw StateError('La asignación fija cambió.');
    final row=candidates.single;
    return _replace(next,[for(final o in next.adaptation!.occurrences)
      if(o.id==row.id)o.copyWith(date:b,notBefore:b) else o]);
  }

  /// Temporary availability only; does not edit weekdays or the weekly target.
  static TrainingProgram setUnavailableDays(TrainingProgram program, Iterable<Routine> routines,
      DateTime now, Iterable<DateTime> dates) {
    final p = prepare(program, routines, now);
    final week = p.adaptation!.week;
    final end = TrainingProgram.shiftCalendarDays(week, 7);
    final days = dates.map(day).toSet();
    if (days.any((d) => d.isBefore(day(now)) || !d.isBefore(end))) {
      throw ArgumentError('Selecciona días restantes de esta semana.');
    }
    return p.copyWith(adaptation: p.adaptation!.copyWith(exceptionalAvailableDays:p.adaptation!.exceptionalAvailableDays.where((d)=>!days.contains(d)).toList(),unavailableDays: {
      ...p.adaptation!.unavailableDays.where((d)=>d.isBefore(day(now))||!d.isBefore(end)),
      ...days,
    }.toList()..sort()));
  }

  /// Explicit, previewable repair of unresolved rolling slots. Never infer
  /// which old exchanges were intentional or rewrite completed workouts.
  static TrainingProgram repairRolling(TrainingProgram program, Iterable<Routine> routines,
      DateTime now, String nextRoutineId) {
    final p = prepare(program, routines, now);
    if (p.scheduleMode == ProgramScheduleMode.fixed || p.repeatsWeekly) {
      throw StateError('La reparación de rotación solo aplica a programas rotativos.');
    }
    final state = p.adaptation!;
    var cursor = p.routineIds.indexOf(nextRoutineId);
    if (cursor < 0) throw ArgumentError('Rutina fuera del programa.');
    if (state.occurrences.any((o) => _pending(o) && state.bindings.containsValue(o.id))) {
      throw StateError('Finaliza o descarta la sesión en curso antes de reparar.');
    }
    final target = targetForWeek(p, routines, now);
    final keep = current(p).where((o) => !_pending(o)).length;
    var serial = state.nextSerial;
    final rows = <PlanOccurrence>[
      for (final o in state.occurrences)
        if (o.week == state.week && _pending(o))
          o.copyWith(archived: true, status: PlanOccurrenceStatus.expired) else o,
    ];
    for (var i = keep; i < target; i++) {
      rows.add(PlanOccurrence(id: '${p.id}:occ:${serial++}', week: state.week,
        routineId: p.routineIds[cursor]));
      cursor = (cursor + 1) % p.routineIds.length;
    }
    return _syncPendingCursor(p.copyWith(adaptation: state.copyWith(
      occurrences: rows, nextSerial: serial, nextUnallocatedRotationIndex: cursor)));
  }

  /// Repair the base cycle and the next pending occurrence in one command.
  static TrainingProgram repairRotationOrder(TrainingProgram program, Iterable<Routine> routines,
      DateTime now, List<String> order, String nextRoutineId) {
    if(order.length!=program.routineIds.length || order.toSet().length!=order.length ||
        !order.every(program.routineIds.contains))throw ArgumentError('Orden de rotación inválido.');
    return repairRolling(program.copyWith(routineIds:List.unmodifiable(order),
      sequenceEffectiveAt:now),routines,now,nextRoutineId);
  }

  /// Remove orphaned reservations only after the caller checks the persisted
  /// draft and workout history. Completed/independent history stays intact.
  static TrainingProgram releaseOrphanedBindings(TrainingProgram program, Set<String> liveWorkoutIds) {
    final state = program.adaptation;
    if (state == null) return program;
    final bindings = Map<String,String>.from(state.bindings);
    final complete = program.completions.map((c) => c.workoutSessionId).toSet();
    bindings.removeWhere((id, _) => !liveWorkoutIds.contains(id) && !complete.contains(id));
    if (bindings.length == state.bindings.length) return program;
    final rows = [for (final o in state.occurrences)
      if (_pending(o) && o.week.isBefore(state.week) && state.bindings.containsValue(o.id) &&
          !bindings.containsValue(o.id)) o.copyWith(status: PlanOccurrenceStatus.expired) else o];
    return _syncPendingCursor(program.copyWith(adaptation: state.copyWith(bindings: bindings, occurrences: rows)));
  }

  /// A replacement releases precisely the old draft's reservation, not
  /// unrelated sessions. A past-week slot follows the normal expiry policy.
  static TrainingProgram releaseWorkoutBinding(TrainingProgram program, String workoutId) {
    final bindings = program.adaptation?.bindings;
    if (bindings == null || !bindings.containsKey(workoutId)) return program;
    return releaseOrphanedBindings(
        program, bindings.keys.where((id) => id != workoutId).toSet());
  }

  static TrainingProgram reconcile(TrainingProgram program, Iterable<WorkoutSession> history) {
    final state = program.adaptation!;
    final rows = state.occurrences.toList();
    final completions = program.completions.toList();
    final seen = completions.map((c) => c.workoutSessionId).toSet();
    for (final session in history) {
      final binding = state.bindings[session.id];
      if (binding == null || binding.isEmpty || seen.contains(session.id)) continue;
      if (!TodaysWorkoutStatus.isComplete(session)) continue;
      final i = rows.indexWhere((o) => o.id == binding && _pending(o) && o.routineId == session.routineId);
      if (i < 0) continue;
      final row = rows[i];
      rows[i] = row.copyWith(status: PlanOccurrenceStatus.completed, workoutId: session.id);
      completions.add(ProgramCompletion(workoutSessionId: session.id,
        routineId: row.routineId, completedAt: session.finishedAt,
        rotationIndex: program.routineIds.indexOf(row.routineId).clamp(0, program.routineIds.length).toInt(),
         programWeek: program.weekAt(session.finishedAt)));
      seen.add(session.id);
    }
    if (completions.length == program.completions.length) return program;
    return _syncPendingCursor(program.copyWith(completions: List.unmodifiable(completions),
      adaptation: state.copyWith(occurrences: rows)));
  }
  // The journal's snapshots deliberately contain current planning metadata
  // only. Undo is conditional on the exact current projection inputs.
  static String _correctionSnapshot(TrainingProgram p) {
    final state = p.adaptation!;
    return jsonEncode({
      'week':state.week.toIso8601String(),
      'rows':current(p).map((o)=>o.toJson()).toList(),
      'pauses':state.pauses.map((o)=>o.toJson()).toList(),
      'blocked':state.unavailableDays.map((d)=>d.toIso8601String()).toList(),
      'available':state.exceptionalAvailableDays.map((d)=>d.toIso8601String()).toList(),
      'bindings':{for(final e in state.bindings.entries)
        if(current(p).any((o)=>o.id==e.value))e.key:e.value},
      'cursor':state.nextUnallocatedRotationIndex,
      'target':state.initialWeekTarget,
      'template':{
        'routines':p.routineIds,'mode':p.scheduleMode.name,
        'sequence':p.sequencePolicy.name,'weekly':p.weeklySequenceRoutineIds,
        'days':p.trainingWeekdays.toList()..sort(),
        'fixed':{for(final e in p.fixedWeekdayRoutineIds.entries)e.key.toString():e.value},
        'target':p.targetSessionsPerWeek,
        'effectiveAt':p.sequenceEffectiveAt?.toIso8601String(),
      },
    });
  }

  static TrainingProgram recordChange(TrainingProgram before, TrainingProgram after,
      DateTime now, String label) {
    final a=before.adaptation, b=after.adaptation;
    if(a==null||b==null||a.week!=b.week||before.id!=after.id) return after;
    final previous=_correctionSnapshot(before), next=_correctionSnapshot(after);
    if(previous==next) return after;
    // Only operations that preserve occurrence identity and completed
    // evidence can be restored. Others appear through their specific tools.
    final ids=current(before).map((o)=>o.id).toSet();
    final nextIds=current(after).map((o)=>o.id).toSet();
    final x=jsonDecode(previous) as Map<String,dynamic>;
    final y=jsonDecode(next) as Map<String,dynamic>;
    final safe=ids.length==nextIds.length&&ids.containsAll(nextIds)&&
        jsonEncode(x['template'])==jsonEncode(y['template'])&&
        jsonEncode(x['bindings'])==jsonEncode(y['bindings'])&&
        jsonEncode(x['cursor'])==jsonEncode(y['cursor'])&&
        jsonEncode(x['target'])==jsonEncode(y['target'])&&
        jsonEncode(before.completions.map((c)=>c.toJson()).toList())==
        jsonEncode(after.completions.map((c)=>c.toJson()).toList());
    final changes=[...b.changes,PlanChange(label:label,at:now,week:b.week,
      before:safe?previous:'',after:safe?next:'')];
    return after.copyWith(adaptation:b.copyWith(changes:changes.skip(
      changes.length>12?changes.length-12:0).toList()));
  }

  static bool canUndoChange(TrainingProgram p, DateTime now, PlanChange change) {
    final state=p.adaptation;
    if(state==null||change.reverted||change.before.isEmpty||
        state.week!=TrainingProgram.localWeekStart(now)||state.week!=change.week||
        state.occurrences.any((o)=>_pending(o)&&state.bindings.containsValue(o.id))) {
      return false;
    }
    final eligible=state.changes.where((c)=>!c.reverted).toList();
    final last=eligible.isEmpty?null:eligible.last;
    if(!identical(last,change)||_correctionSnapshot(p)!=change.after)return false;
    try {
      final before=jsonDecode(change.before) as Map<String,dynamic>;
      final after=jsonDecode(change.after) as Map<String,dynamic>;
      if(before['rows'] is! List||before['pauses'] is! List||
          before['blocked'] is! List||before['available'] is! List)return false;
      // Past pause duration affects elapsed program time. Resume it rather
      // than rewriting it on a later civil day.
      return day(change.at)==day(now)||jsonEncode(before['pauses'])==jsonEncode(after['pauses']);
    } on FormatException {
      return false;
    } on TypeError {
      return false;
    }
  }

  static TrainingProgram undoChange(TrainingProgram program, Iterable<Routine> routines,
      DateTime now, DateTime changeAt, String label) {
    final p=prepare(program,routines,now), state=p.adaptation!;
    final matches=state.changes.where((c)=>c.at==changeAt&&c.label==label&&!c.reverted).toList();
    final change=matches.isEmpty?null:matches.last;
    if(change==null||!canUndoChange(p,now,change)) {
      throw StateError('El cambio ya no se puede deshacer sin afectar otros registros.');
    }
    final data=jsonDecode(change.before) as Map<String,dynamic>;
    final restored=(data['rows'] as List).map((o)=>
      PlanOccurrence.fromJson(Map<String,dynamic>.from(o as Map))).toList();
    final currentRows=current(p);
    final currentIds=currentRows.map((o)=>o.id).toSet();
    if(restored.length!=currentIds.length||restored.map((o)=>o.id).toSet().length!=currentIds.length||
        restored.any((o)=>!currentIds.contains(o.id)||o.week!=state.week||o.archived||
          currentRows.firstWhere((x)=>x.id==o.id).routineId!=o.routineId||
          (o.status==PlanOccurrenceStatus.completed||currentRows.firstWhere((x)=>x.id==o.id).status==PlanOccurrenceStatus.completed)&&
          jsonEncode(o.toJson())!=jsonEncode(currentRows.firstWhere((x)=>x.id==o.id).toJson()))) {
      throw StateError('El cambio no coincide con las sesiones actuales.');
    }
    // Keep every non-current/archived occurrence and all actual completions.
    return _replace(p.copyWith(adaptation:state.copyWith(
      pauses:(data['pauses'] as List).map((o)=>PlanPause.fromJson(Map<String,dynamic>.from(o as Map))).toList(),
      unavailableDays:(data['blocked'] as List).cast<String>().map(DateTime.parse).toList(),
      exceptionalAvailableDays:(data['available'] as List).cast<String>().map(DateTime.parse).toList(),
      changes:[for(final c in state.changes)if(identical(c,change))c.markReverted()else c],
    )),[...state.occurrences.where((o)=>!currentIds.contains(o.id)),...restored]);
  }
}
