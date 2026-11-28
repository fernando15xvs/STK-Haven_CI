import 'package:core/domain/models/body_measurement.dart';

typedef BodyValueSelector = double? Function(BodyMeasurement);
typedef BodyValueValidator = bool Function(double);

/// One dated source per field; never synthesizes a complete body record.
class BodyValueObservation {
  const BodyValueObservation({required this.recordId,required this.date,required this.value});
  final String recordId;
  final DateTime date;
  final double value;
}

class BodyValueComparison {
  const BodyValueComparison(this.latest,this.previous);
  final BodyValueObservation latest;
  final BodyValueObservation? previous;
  double? get difference => previous == null ? null : latest.value - previous!.value;
}

/// Pure, read-only chronological index. Equal timestamps use the record ID
/// as deterministic tie breaker, never as an earlier comparison date.
/// An optional cutoff can be supplied by consumers with an observation clock.
class BodyMeasurementHistory {
  BodyMeasurementHistory(Iterable<BodyMeasurement> records,{DateTime? asOf})
      : _records = List.unmodifiable(records.where((r)=>asOf==null || !r.date.isAfter(asOf))
          .toList()..sort((a,b) {
            final date=a.date.compareTo(b.date);
            return date!=0?date:a.id.compareTo(b.id);
          }));
  final List<BodyMeasurement> _records;

  static bool positive(double value) => value.isFinite && value>0;
  static bool bodyFat(double value) => positive(value)&&value<=100;

  List<BodyValueObservation> observations(BodyValueSelector select,{BodyValueValidator? valid}) {
    final accept=valid??positive;
    return List.unmodifiable([
      for(final row in _records)
        if(select(row) case final double value when positive(value)&&accept(value))
          BodyValueObservation(recordId:row.id,date:row.date,value:value),
    ]);
  }
  /// Last actual observation per local calendar day, using the same stable
  /// timestamp/record-ID ordering as the field-level history.
  List<BodyValueObservation> dailyObservations(BodyValueSelector select,
      {BodyValueValidator? valid}) {
    final byDay=<DateTime,BodyValueObservation>{};
    for(final value in observations(select,valid:valid)){
      final local=value.date.toLocal();
      byDay[DateTime(local.year,local.month,local.day)]=value;
    }
    return List.unmodifiable(byDay.values);
  }

  BodyValueComparison? latest(BodyValueSelector select,{BodyValueValidator? valid}) {
    final values=observations(select,valid:valid);
    if(values.isEmpty)return null;
    final current=values.last;
    BodyValueObservation? previous;
    for(final candidate in values.reversed.skip(1)){
      if(candidate.date.isBefore(current.date)){previous=candidate;break;}
    }
    return BodyValueComparison(current,previous);
  }
  static double? waistHipRatio(BodyMeasurement row) {
    final waist=row.waistCm, hips=row.hipsCm;
    return waist!=null&&hips!=null&&positive(waist)&&positive(hips)
      ? waist/hips : null;
  }
}
