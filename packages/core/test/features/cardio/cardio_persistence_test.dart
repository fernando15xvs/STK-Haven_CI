import 'package:core/features/cardio/domain/cardio_record.dart';
import 'package:test/test.dart';

void main() {
  CardioRecord record(String id) => CardioRecord(
    id: id,
    machine: CardioMachineSnapshot(type: CardioMachineType.other),
    summaryDurationSeconds: 60,
  );

  test('legacy missing field and empty list remain empty', () {
    expect(CardioRecordCodec.decode(null), isEmpty);
    expect(CardioRecordCodec.decodeStorage(null), isEmpty);
    expect(CardioRecordCodec.encodeStorage([]), isNull);
  });

  test('codec preserves identities and rejects duplicate records', () {
    final records = [record('a'), record('b')];
    final encoded = CardioRecordCodec.encodeStorage(records);
    final decoded = CardioRecordCodec.decodeStorage(encoded);
    expect(decoded.map((r) => r.toJson()).toList(), records.map((r) => r.toJson()).toList());
    expect(() => CardioRecordCodec.encode([record('a'), record('a')]), throwsArgumentError);
    expect(() => CardioRecordCodec.decode([record('a').toJson(), record('a').toJson()]), throwsArgumentError);
  });

  test('invalid stored data is not silently replaced by empty history', () {
    expect(() => CardioRecordCodec.decodeStorage('{}'), throwsFormatException);
    expect(() => CardioRecordCodec.decodeStorage('[null]'), throwsFormatException);
  });
}
