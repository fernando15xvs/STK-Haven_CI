import 'package:hive/hive.dart';
import '../../../database/hive/models/hive_body_measurement.dart';
import '../../../domain/models/body_measurement.dart';

class BodyMeasurementRepository {
  final Box<HiveBodyMeasurement> _box;

  BodyMeasurementRepository(this._box);

  Stream<BoxEvent> watchChanges() => _box.watch();

  List<BodyMeasurement> getAllMeasurements() {
    return _box.values.map((h) => h.toDomain()).toList()
      ..sort((a,b){final date=b.date.compareTo(a.date);return date==0?b.id.compareTo(a.id):date;}); // descending
  }

  Future<void> saveMeasurement(BodyMeasurement measurement) async {
    final hiveModel = HiveBodyMeasurement.fromDomain(measurement);
    await _box.put(measurement.id, hiveModel);
  }

  Future<void> deleteMeasurement(String id) async {
    await _box.delete(id);
  }
}
