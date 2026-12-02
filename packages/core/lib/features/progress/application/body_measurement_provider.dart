import 'package:core/core/services/backup_service.dart';
import '../services/measurement_reminder_service.dart';
import 'package:riverpod/riverpod.dart';
import 'package:hive/hive.dart';
import '../../../database/hive/hive_boxes.dart';
import '../../../database/hive/models/hive_body_measurement.dart';
import '../../../domain/models/body_measurement.dart';
import '../data/body_measurement_repository.dart';

final bodyMeasurementRepositoryProvider = Provider<BodyMeasurementRepository>((
  ref,
) {
  final box = Hive.box<HiveBodyMeasurement>(HiveBoxes.bodyMeasurements);
  return BodyMeasurementRepository(box);
});

final bodyMeasurementProvider =
    NotifierProvider<BodyMeasurementNotifier, List<BodyMeasurement>>(
      BodyMeasurementNotifier.new,
    );

class BodyMeasurementNotifier extends Notifier<List<BodyMeasurement>> {
  late BodyMeasurementRepository _repository;
  Future<void>? _pending;

  Future<T> _serialize<T>(Future<T> Function() operation) async {
    final previous=_pending;
    final result=previous==null?operation():previous.then((_)=>operation());
    final tail=result.then<void>((_) {},onError:(Object _,StackTrace __){});
    _pending=tail;
    try {return await result;} finally {
      await tail;
      if(identical(_pending,tail))_pending=null;
    }
  }

  @override
  List<BodyMeasurement> build() {
    _repository = ref.watch(bodyMeasurementRepositoryProvider);
    // Observe independent writes, not only mutations from this notifier.
    final repository=_repository;
    final sub=repository.watchChanges().listen((_) {
      if (!BackupService.isRestoreInProgress) state=repository.getAllMeasurements();
    });
    ref.onDispose(sub.cancel);
    return repository.getAllMeasurements();
  }

  Future<String?> saveMeasurement(BodyMeasurement measurement) => _serialize(() async {
    if(measurement.date.isAfter(DateTime.now()))throw ArgumentError('Fecha futura');
    await _repository.saveMeasurement(measurement);
    state = _repository.getAllMeasurements();
    try {
      await MeasurementReminderService.synchronize(state);
      return null;
    } catch (_) {
      return 'Las medidas se guardaron, pero no se pudo actualizar el recordatorio. Revísalo en Perfil → Notificaciones.';
    }
  });

  Future<String?> deleteMeasurement(String id) => _serialize(() async {
    await _repository.deleteMeasurement(id);
    state = _repository.getAllMeasurements();
    try {
      await MeasurementReminderService.synchronize(state);
      return null;
    } catch (_) {
      return 'Las medidas se guardaron, pero no se pudo actualizar el recordatorio. Revísalo en Perfil → Notificaciones.';
    }
  });
}
