import 'package:gym_tracker/core/theme/components/app_filter_controls.dart';
import 'package:gym_tracker/core/theme/components/app_menu_label.dart';
import 'package:gym_tracker/core/theme/components/app_context_menu.dart';
import 'package:gym_tracker/core/theme/components/app_search_field.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:core/features/faith/application/reflection_journal_provider.dart';
import 'package:core/features/faith/data/reflection_journal_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:intl/intl.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';

class ReflectionHistoryPage extends ConsumerStatefulWidget {
  const ReflectionHistoryPage({super.key});

  @override
  ConsumerState<ReflectionHistoryPage> createState() =>
      _ReflectionHistoryPageState();
}

class _ReflectionHistoryPageState extends ConsumerState<ReflectionHistoryPage> {
  final TextEditingController _search = TextEditingController();
  String? _mood;
  static const _pageSize = 30;
  int _limit = _pageSize;

  Future<void> _editNote(ReflectionJournalEntry entry) async {
    var note = entry.note;
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Nota personal'),
        scrollable: true,
        content: TextFormField(
          initialValue: note,
          onChanged: (value) => note = value,
          autofocus: true,
          keyboardType: TextInputType.multiline,
          textInputAction: TextInputAction.newline,
          minLines: 3,
          maxLines: 6,
          maxLength: 500,
          decoration: const InputDecoration(
            hintText: '¿Qué quieres recordar de esta reflexión?',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, note),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    if (value != null && mounted) {
      try {
        await ref.read(reflectionJournalProvider.notifier).updateNote(entry.id, value);
      } catch (_) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo guardar la nota.')),
        );
      }
    }
  }

  Future<void> _delete(ReflectionJournalEntry entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar reflexión'),
        content: const Text('Se eliminará también la nota personal asociada.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      try {
        await ref.read(reflectionJournalProvider.notifier).delete(entry.id);
      } catch (_) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo eliminar la reflexión.')),
        );
      }
    }
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final entries = ref.watch(reflectionJournalProvider);
    final moods = entries.map((entry) => entry.mood).toSet().toList()..sort();
    final activeMood = moods.contains(_mood) ? _mood : null;
    _mood=activeMood;
    final query = _search.text.trim().toLowerCase();
    final filtered = entries
        .where((entry) {
          if (activeMood != null && entry.mood != activeMood) return false;
          if (query.isEmpty) return true;
          return entry.verseText.toLowerCase().contains(query) ||
              entry.verseReference.toLowerCase().contains(query) ||
              entry.note.toLowerCase().contains(query) ||
              entry.mood.toLowerCase().contains(query);
        })
        .toList(growable: false);

    final tokens = AppUiTokens.of(context);
    final visible = filtered.take(_limit).toList(growable: false);
    return Scaffold(
      appBar: AppBar(title: const Text('Mis reflexiones')),
      body: CustomScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          SliverPadding(
            padding: SecondaryScreenInsets.scrollPadding(context,
                AppSpacing.pagePadding.copyWith(top: tokens.itemGap, bottom: tokens.sectionGap)),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  if (entries.isEmpty) return const _EmptyState();
                  if (index == 0) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AppSearchField(
                          controller: _search,
                          hint: 'Buscar texto, cita o nota',
                          onChanged: (_) => setState(() => _limit = _pageSize),
                        ),
                        SizedBox(height: tokens.itemGap),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              AppFilterChoice(
                                label: const Text('Todas'),
                                selected: activeMood == null,
                                accentSelection: true,
                                onSelected: (_) => setState(() {
                                  _mood = null;
                                  _limit = _pageSize;
                                }),
                              ),
                              for (final mood in moods) ...[
                                const SizedBox(width: AppSpacing.xs),
                                AppFilterChoice(
                                  label: Text(mood),
                                  selected: activeMood == mood,
                                  accentSelection: true,
                                  onSelected: (_) => setState(() {
                                    _mood = mood;
                                    _limit = _pageSize;
                                  }),
                                ),
                              ],
                            ],
                          ),
                        ),
                        SizedBox(height: tokens.itemGap),
                        Text(filtered.length == 1 ? '1 reflexión' : '${filtered.length} reflexiones',
                          style: AppTypography.bodySmall.copyWith(
                            color: AppColors.of(context).textSecondary,
                          )),
                        SizedBox(height: tokens.itemGap),
                      ],
                    );
                  }
                  if (filtered.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.all(AppSpacing.md),
                      child: Column(
                        children: [
                          const Text('No hay reflexiones que coincidan con estos filtros.',
                            textAlign: TextAlign.center),
                          TextButton(onPressed: () {
                            _search.clear();
                            setState(() {
                              _mood = null;
                              _limit = _pageSize;
                            });
                          }, child: const Text('Limpiar filtros')),
                        ],
                      ),
                    );
                  }
                  if (index > visible.length) {
                    return TextButton(
                      onPressed: () => setState(() => _limit += _pageSize),
                      child: const Text('Cargar más reflexiones'),
                    );
                  }
                  final entry = visible[index - 1];
                  return Padding(
                    key: ValueKey(entry.id),
                    padding: EdgeInsets.only(bottom: tokens.itemGap),
                    child: _ReflectionCard(entry: entry,
                      onEdit: () => _editNote(entry), onDelete: () => _delete(entry)),
                  );
                },
                childCount: entries.isEmpty ? 1 : filtered.isEmpty ? 2 :
                    1 + visible.length + (filtered.length > _limit ? 1 : 0),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.auto_stories_outlined,
              size: 52,
              color: AppColors.of(context).textSecondary,
            ),
            const SizedBox(height: 14),
            Text(
              'Todavía no guardaste reflexiones.',
              style: AppTypography.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              'Guarda un pasaje desde Reflexión diaria o La Biblia y añade una nota si lo deseas. Puedes consultarlo sin conexión.',
              style: AppTypography.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

class _ReflectionCard extends StatefulWidget {
  final ReflectionJournalEntry entry;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  const _ReflectionCard({required this.entry, required this.onEdit, required this.onDelete});

  @override
  State<_ReflectionCard> createState() => _ReflectionCardState();
}
class _ReflectionCardState extends State<_ReflectionCard> {
  bool expanded = false;
  @override
  Widget build(BuildContext context) {
    final entry = widget.entry;
    final tokens = AppUiTokens.of(context);
    return PremiumCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: AppColors.of(context).primaryFaded,
                  borderRadius: AppRadius.sm_,
                ),
                child: Text(
                  entry.mood,
                  style: AppTypography.labelMedium.copyWith(
                    color: AppColors.of(context).primary,
                  ),
                ),
              )),
              const SizedBox(width: 8),
              Expanded(child: Text(
                DateFormat('dd MMM yyyy', 'es').format(entry.createdAt),
                style: AppTypography.bodySmall,
                textAlign: TextAlign.end,
              )),
              AppContextMenu<String>(
                tooltip: 'Opciones de reflexión',
                onSelected: (value) {
                  if (value == 'note') widget.onEdit();
                  if (value == 'delete') widget.onDelete();
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'note', child: AppMenuLabel(icon: Icons.edit_outlined,label:'Editar nota')),
                  PopupMenuDivider(height:1),
                  PopupMenuItem(value: 'delete', child: AppMenuLabel(icon: Icons.delete_outline,label:'Eliminar',destructive:true)),
                ],
              ),
            ],
          ),
          SizedBox(height: tokens.itemGap/2),
          Text(
            '“${entry.verseText}”',
            style: AppTypography.bodyLarge.copyWith(height: 1.5),
            maxLines: expanded ? null : 3,
            overflow: expanded ? TextOverflow.visible : TextOverflow.ellipsis,
          ),
          const SizedBox(height: 8),
          Text(
            entry.verseReference,
            style: AppTypography.labelMedium.copyWith(
              color: AppColors.of(context).primary,
            ),
          ),
          TextButton.icon(onPressed:()=>setState(()=>expanded=!expanded),
            icon:Icon(expanded?Icons.expand_less:Icons.expand_more),
            label:Text(expanded?'Mostrar menos':'Leer reflexión')),
          if (entry.note.isNotEmpty && !expanded)
            Text('Nota personal registrada',style:AppTypography.bodySmall),
          if (entry.note.isNotEmpty && expanded) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.of(context).background,
                borderRadius: AppRadius.md_,
              ),
              child: Text(entry.note, style: AppTypography.bodyMedium),
            ),
          ],
        ],
      ),
    );
  }
}

