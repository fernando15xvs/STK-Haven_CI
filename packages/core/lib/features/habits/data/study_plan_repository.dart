import 'package:core/core/services/local_restore_write_gate.dart';
import 'package:core/domain/models/study_plan.dart';
import 'package:hive/hive.dart';

class StudyPlanRepository {
  static const String enrollmentPrefix = 'study_plan::';

  final Box<dynamic> _box;

  StudyPlanRepository(this._box);

  List<StudyPlanEnrollment> getEnrollments() {
    final result = <StudyPlanEnrollment>[];
    for (final key in _box.keys) {
      if (key is! String || !key.startsWith(enrollmentPrefix)) continue;
      final raw = _box.get(key);
      if (raw is! Map) continue;
      try {
        final item = StudyPlanEnrollment.fromJson(
          Map<String, dynamic>.from(raw),
        );
        if (item.id.isEmpty || item.planId.isEmpty) continue;
        result.add(item);
      } catch (_) {
        // Ignore malformed local entries.
      }
    }
    result.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return result;
  }

  // Runtime draft has no private text and is excluded from general backups.
  String _draftKey(String enrollmentId,int stepIndex)=>'runtime::study_draft:$enrollmentId:$stepIndex';
  ({int seconds,bool read,String? habitId}) loadDraft(String enrollmentId,int stepIndex){
    final raw=_box.get(_draftKey(enrollmentId,stepIndex));
    if(raw is! Map)return (seconds:0,read:false,habitId:null);
    return (seconds:((raw['seconds'] as num?)?.toInt()??0).clamp(0,86400).toInt(),read:raw['read']==true,habitId:raw['habitId'] is String?raw['habitId'] as String:null);
  }
  Future<void> saveDraft(String enrollmentId,int stepIndex,{required int seconds,required bool read,String? habitId})=>LocalRestoreWriteGate.run(()=>_box.put(_draftKey(enrollmentId,stepIndex),{'seconds':seconds.clamp(0,86400).toInt(),'read':read,'habitId':habitId}));
  Future<void> clearDraft(String enrollmentId,int stepIndex)=>LocalRestoreWriteGate.run(()=>_box.delete(_draftKey(enrollmentId,stepIndex)));
  Future<void> save(StudyPlanEnrollment enrollment) {
    return LocalRestoreWriteGate.run(() => _box.put(
      '$enrollmentPrefix${enrollment.id}',
      enrollment.toJson(),
    ));
  }
}
