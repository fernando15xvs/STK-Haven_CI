import 'package:riverpod/riverpod.dart';
import 'package:hive/hive.dart';

import '../../../database/hive/hive_boxes.dart';
import 'recovery_storage_lease.dart';

enum RecoveryStatus { ready, moderate, low }

extension RecoveryStatusLabel on RecoveryStatus {
  String get label => switch (this) {
        RecoveryStatus.ready => 'Listo para entrenar',
        RecoveryStatus.moderate => 'Recuperación moderada',
        RecoveryStatus.low => 'Recuperación baja',
      };
}

class RecoveryCheckIn {
  final DateTime date;
  final int energy;
  final int sleep;
  final int stress;
  final int soreness;
  final DateTime updatedAt;
  final List<String> fatiguedAreas;
  final bool painReported;
  /// Opaque link only; private text is never stored in Hive or sent to Coach.
  final String? privateNoteId;

  const RecoveryCheckIn({
    required this.date,
    required this.energy,
    required this.sleep,
    required this.stress,
    required this.soreness,
    required this.updatedAt,
    this.fatiguedAreas = const [],
    this.painReported = false,
    this.privateNoteId,
  });

  int get score {
    final positive = energy + sleep + (6 - stress) + (6 - soreness);
    final raw = ((positive / 20) * 100).round();
    return _bounded(raw, min: 0, max: 100);
  }

  RecoveryStatus get status {
    if (painReported || energy == 1 || soreness == 5) return RecoveryStatus.low;
    if (score >= 75 && soreness < 4 && energy > 2 && stress < 5) return RecoveryStatus.ready;
    if (score >= 55) return RecoveryStatus.moderate;
    return RecoveryStatus.low;
  }

  String get recommendation => painReported
      ? 'Evita los movimientos que provoquen dolor y busca valoración profesional si es intenso o persistente.'
      : switch (status) {
        RecoveryStatus.ready =>
          'Tu recuperación acompaña el plan. Mantén la sesión prevista y progresa si la técnica se siente sólida.',
        RecoveryStatus.moderate =>
          'Puedes entrenar, pero prioriza técnica y RIR. Evita forzar un PR si las primeras series se sienten pesadas.',
        RecoveryStatus.low =>
          'Conviene bajar la exigencia hoy: reduce volumen o intensidad y prioriza recuperación y buena ejecución.',
      };

  Map<String, dynamic> toMap() => {
        'date': date.toIso8601String(),
        'energy': energy,
        'sleep': sleep,
        'stress': stress,
        'soreness': soreness,
        'updatedAt': updatedAt.toIso8601String(),
        'fatiguedAreas': fatiguedAreas,
        'painReported': painReported,
        if(privateNoteId!=null) 'privateNoteId':privateNoteId,
      };

  factory RecoveryCheckIn.fromMap(Map<dynamic, dynamic> map) {
    final rawDate = DateTime.tryParse('${map['date']}') ?? DateTime.now();
    return RecoveryCheckIn(
      date: DateTime(rawDate.year, rawDate.month, rawDate.day),
      energy: _rating(map['energy']),
      sleep: _rating(map['sleep']),
      stress: _rating(map['stress']),
      soreness: _rating(map['soreness']),
      updatedAt: DateTime.tryParse('${map['updatedAt']}') ?? DateTime.now(),
      fatiguedAreas: List.unmodifiable((map['fatiguedAreas'] is List ? map['fatiguedAreas'] as List : const []).whereType<String>()),
      painReported: map['painReported'] == true,
      privateNoteId: map['privateNoteId'] is String &&
          (map['privateNoteId'] as String).isNotEmpty ? map['privateNoteId'] as String : null,
    );
  }

  static int _rating(dynamic value) {
    final parsed = value is int ? value : int.tryParse('$value') ?? 3;
    return _bounded(parsed, min: 1, max: 5);
  }

  static int _bounded(int value, {required int min, required int max}) {
    if (value < min) return min;
    if (value > max) return max;
    return value;
  }
}

final recoveryProvider =
    NotifierProvider<RecoveryNotifier, RecoveryCheckIn?>(RecoveryNotifier.new);

// History changes independently of today's check-in (including null -> null).
// Both consumers observe upstream providers; the writer never invalidates a
// downstream provider that depends on itself.
final _recoveryHistoryRevisionProvider =
    NotifierProvider<_RecoveryHistoryRevision, int>(_RecoveryHistoryRevision.new);

class _RecoveryHistoryRevision extends Notifier<int> {
  @override
  int build() => 0;
  void bump() => state++;
}

class RecoveryNotifier extends Notifier<RecoveryCheckIn?> {
  Box<dynamic> get _box => Hive.box(HiveBoxes.recovery);
  Object? get storageIdentity => Hive.isBoxOpen(HiveBoxes.recovery)?RecoveryStorageLease(_box):null;
  bool matchesStorage(Object? expected) => expected is RecoveryStorageLease &&
      Hive.isBoxOpen(HiveBoxes.recovery) && expected.matches(_box);
  Future<void> _pending=Future<void>.value();

  @override
  RecoveryCheckIn? build() => Hive.isBoxOpen(HiveBoxes.recovery) ? _readFor(DateTime.now()) : null;

  Future<void> save({
    required int energy,
    required int sleep,
    required int stress,
    required int soreness,
    List<String> fatiguedAreas = const [],
    bool painReported = false,
    DateTime? date,
    Object? expectedStorage,
    String? privateNoteId,
    bool replacePrivateNote = false,
  }) async {
    final box=_box;
    if(expectedStorage!=null&&(expectedStorage is! RecoveryStorageLease||!expectedStorage.matches(box)))throw StateError('La cuenta cambió.');
    final now = DateTime.now();
    final day=date?.toLocal()??now;
    if(DateTime(day.year,day.month,day.day).isAfter(DateTime(now.year,now.month,now.day)))throw ArgumentError('Fecha futura.');
    final entryDate=DateTime(day.year,day.month,day.day);
    await _enqueue(box,() async {
    final entry = RecoveryCheckIn(
      date: entryDate,
      energy: RecoveryCheckIn._bounded(energy, min: 1, max: 5),
      sleep: RecoveryCheckIn._bounded(sleep, min: 1, max: 5),
      stress: RecoveryCheckIn._bounded(stress, min: 1, max: 5),
      soreness: RecoveryCheckIn._bounded(soreness, min: 1, max: 5),
      updatedAt: now,
      fatiguedAreas: List.unmodifiable(fatiguedAreas),
      painReported: painReported,
      privateNoteId:replacePrivateNote?privateNoteId:_readFor(entryDate)?.privateNoteId,
    );
    await box.put(_key(entry.date),entry.toMap());
    });
  }

  Future<void> clearToday() async {
    final now = DateTime.now();
    final box=_box;
    await _enqueue(box,()=>box.delete(_key(now)));
  }

  Future<void> _enqueue(Box<dynamic> box,Future<void> Function() write){
    final lease=RecoveryStorageLease(box);
    final task=_pending.then((_)async{
      if(!ref.mounted||!Hive.isBoxOpen(HiveBoxes.recovery)||!lease.matches(_box))throw StateError('La cuenta cambió.');
      await write();
      if(ref.mounted&&Hive.isBoxOpen(HiveBoxes.recovery)&&lease.matches(_box)){
        state=_readFor(DateTime.now());
        ref.read(_recoveryHistoryRevisionProvider.notifier).bump();
      }
    });
    _pending=task.then<void>((_) {},onError:(Object _,StackTrace __){});
    return task;
  }

  List<RecoveryCheckIn> recent({int? limit = 14}) {
    final entries = <RecoveryCheckIn>[];
    if(!Hive.isBoxOpen(HiveBoxes.recovery))return const [];
    for (final value in _box.values) {
      if (value is Map) {
        try {
          entries.add(RecoveryCheckIn.fromMap(value));
        } catch (_) {
          // Ignore malformed local values rather than breaking the dashboard.
        }
      }
    }
    entries.sort((a, b) => b.date.compareTo(a.date));
    return List.unmodifiable(limit==null?entries:entries.take(limit));
  }

  RecoveryCheckIn? _readFor(DateTime date) {
    final value = _box.get(_key(date));
    if (value is! Map) return null;
    try {
      return RecoveryCheckIn.fromMap(value);
    } catch (_) {
      return null;
    }
  }

  String _key(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }
}

final recoveryHistoryProvider = Provider<List<RecoveryCheckIn>>((ref) {
  ref.watch(recoveryProvider);
  ref.watch(_recoveryHistoryRevisionProvider);
  return ref.read(recoveryProvider.notifier).recent(limit: null);
});

