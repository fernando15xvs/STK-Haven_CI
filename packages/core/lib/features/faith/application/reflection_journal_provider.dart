import 'package:core/database/hive/hive_boxes.dart';
import 'package:core/features/workout/data/workout_operation_guard.dart';
import 'package:core/domain/models/verse.dart';
import 'package:core/domain/models/hive_favorite_verse.dart';
import 'package:core/features/faith/data/reflection_journal_repository.dart';
import 'package:riverpod/riverpod.dart';
import 'package:hive/hive.dart';

final reflectionJournalRepositoryProvider = Provider<ReflectionJournalRepository>((ref) {
  return ReflectionJournalRepository(
    Hive.box(HiveBoxes.metadata),
    favorites: Hive.isBoxOpen(HiveBoxes.favoriteVerses)
        ? Hive.box<HiveFavoriteVerse>(HiveBoxes.favoriteVerses) : null,
  );
});

final reflectionJournalProvider =
    NotifierProvider<ReflectionJournalNotifier, List<ReflectionJournalEntry>>(
  ReflectionJournalNotifier.new,
);

class ReflectionJournalNotifier extends Notifier<List<ReflectionJournalEntry>> {
  @override
  List<ReflectionJournalEntry> build() {
    return ref.read(reflectionJournalRepositoryProvider).getEntries();
  }

  Future<void> saveVerse(Verse verse, String mood, {
    bool onceAcrossDays = false,
  }) async {
    await _mutate((repository) => repository.saveVerse(
        verse: verse, mood: mood, onceAcrossDays: onceAcrossDays));
  }

  Future<void> updateNote(String id, String note) async {
    await _mutate((repository) => repository.updateNote(id, note));
  }

  Future<void> delete(String id) async {
    await _mutate((repository) => repository.delete(id));
  }

  Future<void> _mutate(Future<List<ReflectionJournalEntry>> Function(
      ReflectionJournalRepository) write) async {
    final epoch = WorkoutOperationGuard.captureStorageEpoch();
    final repository = ref.read(reflectionJournalRepositoryProvider);
    await write(repository);
    if (!ref.mounted) return;
    try { WorkoutOperationGuard.requireStorageEpoch(epoch); }
    on StateError { return; }
    state = repository.getEntries();
  }
}

class FaithQuickAction {
  final String label;
  final String prompt;

  const FaithQuickAction(this.label, this.prompt);
}

const havenFaithQuickActions = <FaithQuickAction>[
  FaithQuickAction(
    'Reflexionar',
    'Ayúdame a reflexionar con calma sobre mi día desde una perspectiva de fe y con preguntas breves.',
  ),
  FaithQuickAction(
    'Gratitud',
    'Guíame en una breve reflexión de gratitud por las cosas buenas de hoy.',
  ),
  FaithQuickAction(
    'Ánimo',
    'Compárteme un mensaje breve de ánimo basado en valores de fe, esperanza y perseverancia.',
  ),
  FaithQuickAction(
    'Oración',
    'Ayúdame a redactar una oración breve y sencilla para este momento.',
  ),
];
