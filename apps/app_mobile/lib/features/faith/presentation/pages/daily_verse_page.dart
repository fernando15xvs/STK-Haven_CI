import 'package:gym_tracker/core/theme/components/app_summary_controls.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:gym_tracker/core/theme/components/app_filter_controls.dart';
import 'package:gym_tracker/core/theme/components/action_navigation_group.dart';
import 'package:core/features/faith/application/daily_verse_provider.dart';
import 'package:core/features/faith/data/contextual_passage_catalog.dart';
import 'package:core/features/faith/application/bible_reader_provider.dart';
import 'package:gym_tracker/features/faith/presentation/widgets/contextual_passage_details.dart';
import 'bible_reader_page.dart';
import 'package:core/features/faith/services/verse_widget_sync.dart';
import 'package:core/features/faith/application/reflection_journal_provider.dart';
import 'reflection_history_page.dart';

class DailyVersePage extends ConsumerStatefulWidget {
  const DailyVersePage({super.key, this.openDailyMessage = false});
  final bool openDailyMessage;

  @override
  ConsumerState<DailyVersePage> createState() => _DailyVersePageState();
}

class _DailyVersePageState extends ConsumerState<DailyVersePage> {
  bool _saving = false;
  bool _openingChapter = false;
  String? _routeMood;

  Future<void> _readChapter(String book, int chapter) async {
    if (_openingChapter) return;
    _openingChapter = true;
    try {
      await ref.read(bibleReaderProvider.future);
      if (!mounted) return;
      await ref.read(bibleReaderProvider.notifier).selectBook(book);
      if (!mounted) return;
      await ref.read(bibleReaderProvider.notifier).selectChapter(chapter);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => const BibleReaderPage(),
      ));
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo abrir el capítulo.')),
      );
    } finally {
      _openingChapter = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = AppUiTokens.of(context);
    final stateAsync = ref.watch(dailyVerseProvider);
    final mood = _routeMood ?? (widget.openDailyMessage ? 'General' : stateAsync.value?.mood ?? 'General');
    final moodAsync = mood == 'General'
        ? null
        : ref.watch(moodPassageProvider(mood));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Reflexión diaria'),
        backgroundColor: AppColors.of(context).background,
        elevation: 0,
        actions: [
          IconButton(
            tooltip: 'Mis reflexiones',
            icon: Icon(Icons.bookmarks_outlined,color:AppColors.of(context).primary),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ReflectionHistoryPage()),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: SecondaryScreenInsets.scrollPadding(context,
          tokens.pageInsets(top: tokens.itemGap, bottom: tokens.sectionGap)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '¿Cómo te sientes?',
              style: AppTypography.labelLarge.copyWith(
                color: AppColors.of(context).textSecondary,
              ),
            ),
            SizedBox(height: tokens.itemGap),
            stateAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => Center(child: TextButton(
                onPressed: () => ref.invalidate(dailyVerseProvider),
                child: const Text('Reintentar reflexión'),
              )),
              data: (state) => Wrap(
                spacing: tokens.itemGap/2,
                runSpacing: tokens.itemGap/2,
                children: ContextualPassageCatalog.moodOptions.map((m) {
                  final isSelected = mood == m;
                  return AppFilterChoice(
                    label: Text(m),
                    selected: isSelected,
                    accentSelection: true,
                    onSelected: (selected) {
                      if (selected) {
                        setState(() => _routeMood = m);
                        ref.read(dailyVerseProvider.notifier).changeMood(m);
                      }
                    },
                  );
                }).toList(),
              ),
            ),
            SizedBox(height: tokens.itemGap),
            Text(
              mood == 'General'
                  ? 'Mensaje del día: permanece igual hasta mañana.'
                  : 'Reflexión para tu estado de ánimo. El Mensaje de hoy en Inicio no cambia.',
              style: AppTypography.bodySmall.copyWith(
                color: AppColors.of(context).textSecondary,
              ),
            ),
            SizedBox(height: tokens.sectionGap),
            stateAsync.when(
              loading: () => const SizedBox.shrink(),
              error: (err, stack) => const SizedBox(),
              data: (state) {
                if (state.isLoading || (mood != 'General' &&
                    moodAsync?.isLoading == true)) {
                  return const Center(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: CircularProgressIndicator(),
                    ),
                  );
                }
                final verse = mood == 'General'
                    ? state.verse
                    : moodAsync?.value;
                if (mood != 'General' && moodAsync?.hasError == true) {
                  return TextButton.icon(onPressed: () => ref.invalidate(moodPassageProvider(mood)),
                    icon: const Icon(Icons.refresh),label: const Text('Reintentar reflexión'));
                }
                if (verse == null) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 32),
                      child: Text(
                        mood == 'General'
                            ? 'Preparando el contenido...\nVuelve en un momento.'
                            : 'No se encontró un pasaje para este estado de ánimo. Prueba otra opción o vuelve a General.',
                        textAlign: TextAlign.center,
                        style: AppTypography.bodyMedium.copyWith(
                          color: AppColors.of(context).textSecondary,
                        ),
                      ),
                    ),
                  );
                }

                final saved = ref.watch(reflectionJournalProvider).any(
                  (entry) => entry.savedOn(verse, DateTime.now()),
                );

                return Column(
                  children: [
                    PremiumCard(
                      padding: EdgeInsets.all(tokens.cardPadding),
                      child: Column(
                        children: [
                          Text(
                            '“${verse.text}”',
                            style: AppTypography.bodyLarge.copyWith(
                              height: 1.5, fontStyle: FontStyle.italic,
                            ),
                            textAlign: TextAlign.start,
                          ),
                          SizedBox(height: tokens.itemGap),
                          Text(
                            verse.reference,
                            style: AppTypography.bodyMedium.copyWith(
                              color: AppColors.of(context).primary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          SizedBox(height: tokens.itemGap),
                          const AppDecorativeDivider(),
                          ContextualPassageDetails(
                            verse: verse,
                            compact: true,
                            onReadChapter: () => _readChapter(verse.book, verse.chapter),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: tokens.itemGap),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.tonalIcon(
                        onPressed: saved || _saving ? null : () async {
                          setState(() => _saving = true);
                          try {
                            await ref.read(reflectionJournalProvider.notifier)
                                .saveVerse(verse, mood);
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Reflexión guardada.')),
                            );
                          } catch (_) {
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('No se pudo guardar. Inténtalo de nuevo.')),
                            );
                          } finally {
                            if (mounted) setState(() => _saving = false);
                          }
                        },
                        icon: Icon(saved ? Icons.bookmark_added_outlined : Icons.bookmark_add_outlined),
                        label: Text(saved ? 'Guardada en mis reflexiones' :
                            _saving ? 'Guardando…' : 'Guardar reflexión'),
                      ),
                    ),
                  ],
                );
              },
            ),
            if (VerseWidgetSync.isSupportedPlatform) ...[
              SizedBox(height: tokens.sectionGap),
              ActionNavigationGroup(children:[
                ActionNavigationTile(
                  icon: Icons.widgets_outlined,
                  title: 'Widget del versículo',
                  subtitle: 'Cómo añadirlo a tu dispositivo',
                  onTap: () async {
                    final ios = Theme.of(context).platform == TargetPlatform.iOS;
                    final diagnostics = ios ? await VerseWidgetSync.diagnostics() : null;
                    if (!context.mounted) return;
                    final message = !ios
                        ? 'Mantén pulsada la pantalla de inicio, abre Widgets y añade STK Haven. La pantalla de bloqueo depende del dispositivo.'
                        : diagnostics == null
                            ? 'Mantén pulsada la pantalla de bloqueo, toca Personalizar y añade el widget STK Haven. No se pudo comprobar su instalación.'
                            : diagnostics['extensionBundled'] != true
                                ? 'La extensión no está incluida. En Sideloadly desactiva Remove App Extensions. No elimines la app.'
                                : diagnostics['appGroupAvailable'] != true
                                    ? 'El widget está incluido, pero la firma no permite el App Group compartido. Revisa los perfiles de firma.'
                                    : 'Mantén pulsada la pantalla de bloqueo, toca Personalizar y añade el widget rectangular STK Haven.';
                    await showDialog<void>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Añadir widget'),
                        scrollable: true,
                        content: Text(message),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(ctx),
                              child: const Text('Entendido')),
                        ],
                      ),
                    );
                  },
                ),
              ]),
            ],
          ],
        ),
      ),
    );
  }
}

