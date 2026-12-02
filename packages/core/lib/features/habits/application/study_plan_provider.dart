import 'study_plan_catalog.dart';
import 'package:core/database/hive/hive_boxes.dart';
import 'package:core/domain/models/study_plan.dart';
import 'package:core/features/habits/data/study_plan_repository.dart';
import 'package:riverpod/riverpod.dart';
import 'package:hive/hive.dart';
import 'package:uuid/uuid.dart';

final studyPlanRepositoryProvider = Provider<StudyPlanRepository>((ref) {
  return StudyPlanRepository(Hive.box<dynamic>(HiveBoxes.habitTasks));
});

final studyPlanEnrollmentsProvider = NotifierProvider<
    StudyPlanEnrollmentsNotifier,
    List<StudyPlanEnrollment>>(StudyPlanEnrollmentsNotifier.new);

class StudyPlanEnrollmentsNotifier
    extends Notifier<List<StudyPlanEnrollment>> {
  static const Uuid _uuid = Uuid();
  StudyPlanRepository get _repository=>ref.read(studyPlanRepositoryProvider);

  @override
  List<StudyPlanEnrollment> build() {
    ref.watch(studyPlanRepositoryProvider);
    return _repository.getEnrollments();
  }

  Future<void> _tail=Future.value();
  Future<T> _serialize<T>(Future<T> Function() operation){
    final next=_tail.then((_)=>operation());_tail=next.then<void>((_) {},onError:(Object _,StackTrace __){});return next;
  }
  Future<StudyPlanEnrollment> enroll(String planId) => _serialize(()async {
    final plan=StudyPlanCatalog.byId(planId);
    if(plan==null)throw ArgumentError('Plan no disponible');
    final existing=state.where((e)=>e.planId==planId&&!e.isComplete(plan.steps.length)).firstOrNull;
    if(existing!=null)return existing;
    final now = DateTime.now();
    final enrollment = StudyPlanEnrollment(
      id: _uuid.v4(),
      planId: planId,
      startedAt: now,
      updatedAt: now,
    );
    await _repository.save(enrollment);
    state = _repository.getEnrollments();
    return enrollment;
  });

  Future<void> setPaused(String enrollmentId, bool paused) => _serialize(()async {
    final current = _find(enrollmentId);
    if (current == null) return;
    await _repository.save(
      current.copyWith(
        paused: paused,
        updatedAt: DateTime.now(),
      ),
    );
    state = _repository.getEnrollments();
  });

  Future<void> completeStep(
    String enrollmentId,
    int stepIndex,
  ) => _serialize(()async {
    if (stepIndex < 0) return;
    final current = _find(enrollmentId);
    if (current == null||current.paused) return;
    final plan=StudyPlanCatalog.byId(current.planId);
    if(plan==null||stepIndex>=plan.steps.length)return;
    if(current.completedStepIndices.contains(stepIndex)){await _repository.clearDraft(enrollmentId,stepIndex);return;}

    final completed = Set<int>.from(current.completedStepIndices)
      ..add(stepIndex);
    await _repository.save(
      current.copyWith(
        completedStepIndices: completed,
        updatedAt: DateTime.now(),
      ),
    );
    state = _repository.getEnrollments();
    await _repository.clearDraft(enrollmentId,stepIndex);
  });

  StudyPlanEnrollment? _find(String id) {
    for (final item in state) {
      if (item.id == id) return item;
    }
    return null;
  }
}
