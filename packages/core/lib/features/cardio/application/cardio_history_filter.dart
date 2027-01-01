import 'package:core/domain/models/workout_session.dart';
import 'package:core/features/cardio/domain/cardio_record.dart';

/// Inclusive local calendar dates. Each result refers to the original record
/// and original session, even when only one observation in a mixed session matches.
final class CardioHistoryFilter {
  final CardioMachineType? type;
  final String? gymId, machineId;
  final bool withoutGym;
  final DateTime? fromDay, throughDay;

  const CardioHistoryFilter({this.type,this.gymId,this.machineId,
    this.withoutGym=false,this.fromDay,this.throughDay});

  bool matches(WorkoutSession session, CardioRecord record) {
    if (type!=null && record.machine.type!=type) return false;
    if (withoutGym && record.machine.gymId!=null) return false;
    if (gymId!=null && record.machine.gymId!=gymId) return false;
    if (machineId!=null && record.machine.machineId!=machineId) return false;
    final time=session.finishedAt.toLocal();
    if (fromDay!=null && time.isBefore(DateTime(fromDay!.year,fromDay!.month,fromDay!.day))) return false;
    if (throughDay!=null && !time.isBefore(DateTime(throughDay!.year,throughDay!.month,throughDay!.day+1))) return false;
    return true;
  }

  List<CardioRecord> recordsIn(WorkoutSession session)=>List.unmodifiable(
    session.cardioRecords.where((record)=>matches(session,record)));
}
