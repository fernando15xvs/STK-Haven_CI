import 'package:riverpod/riverpod.dart';
import 'package:hive/hive.dart';
import '../../../../database/hive/hive_boxes.dart';
import '../../../../database/hive/models/hive_personal_record.dart';
import 'package:core/features/workout/data/personal_record_repository.dart';

final personalRecordRepositoryProvider = Provider<PersonalRecordRepository>((ref) {
  final box = Hive.box<HivePersonalRecord>(HiveBoxes.personalRecords);
  // A PR may be written after its workout or independently during import.
  final sub=box.watch().listen((_)=>ref.invalidateSelf());
  ref.onDispose(sub.cancel);
  return PersonalRecordRepository(box);
});
