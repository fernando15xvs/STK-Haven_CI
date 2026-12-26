import 'package:gym_tracker/core/theme/components/app_filter_field.dart';
import 'package:gym_tracker/core/theme/components/app_date_picker.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:core/domain/models/coach_program_assignment.dart';
import 'package:core/domain/models/training_program.dart';
import 'package:core/features/coach/application/coach_program_assignment_provider.dart';
import 'package:core/features/coach/application/coach_program_revision_acceptance_provider.dart';
import 'package:gym_tracker/features/coach/presentation/pages/coach_program_revision_review_page.dart';
import 'package:core/features/identity/application/app_identity_provider.dart';
import 'package:core/features/programs/application/providers/training_program_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class CoachProgramAssignmentsPage extends ConsumerStatefulWidget {
  final String? clientUserId;
  final String? clientDisplayName;
  final String? relationshipId;
  final bool canAssign;

  const CoachProgramAssignmentsPage({
    super.key,
    this.clientUserId,
    this.clientDisplayName,
    this.relationshipId,
    this.canAssign = false,
  });

  @override
  ConsumerState<CoachProgramAssignmentsPage> createState() =>
      _CoachProgramAssignmentsPageState();
}

class _CoachProgramAssignmentsPageState
    extends ConsumerState<CoachProgramAssignmentsPage> with WidgetsBindingObserver {
  bool _requestedInitialLoad = false;
  late final String? _viewerId;
  @override void initState(){super.initState();_viewerId=ref.read(appIdentityProvider).userId;WidgetsBinding.instance.addObserver(this);}
  @override void dispose(){WidgetsBinding.instance.removeObserver(this);super.dispose();}
  @override void didChangeAppLifecycleState(AppLifecycleState state){if(mounted&&state==AppLifecycleState.resumed&&ModalRoute.of(context)?.isCurrent==true&&ref.read(appIdentityProvider).userId==_viewerId){ref.read(coachProgramAssignmentsProvider.notifier).refresh();}}

  void _scheduleRefresh(bool signedIn) {
    if (!signedIn || _requestedInitialLoad) return;
    _requestedInitialLoad = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(coachProgramAssignmentsProvider.notifier).refresh();
    });
  }

  @override
  Widget build(BuildContext context) {
    final identity = ref.watch(appIdentityProvider);
    final state = ref.watch(coachProgramAssignmentsProvider);
    final userId = identity.userId;
    if(!identity.signedIn || userId!=_viewerId) return Scaffold(appBar:AppBar(title:const Text('Programas asignados')),body:const Center(child:Text('La sesión cambió. Vuelve a Coach.')));
    final localPrograms = ref.watch(trainingProgramListProvider);
    _scheduleRefresh(identity.signedIn);

    ref.listen(coachProgramAssignmentsProvider, (previous, next) {
      if (next.message == null || next.message == previous?.message) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(next.message!)),
      );
    });

    final assignments = widget.clientUserId == null
        ? state.assignments
        : state.assignments
            .where((item) => item.clientUserId == widget.clientUserId && (widget.relationshipId==null||item.relationshipId==widget.relationshipId))
            .toList(growable: false);

    final canAssignToSelectedClient = widget.canAssign && widget.clientUserId != null && userId != widget.clientUserId && identity.signedIn;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.clientDisplayName?.trim().isNotEmpty == true
              ? 'Programas · ${widget.clientDisplayName}'
              : 'Programas asignados',
        ),
      ),
      floatingActionButton: widget.clientUserId != null &&
              identity.signedIn &&
              canAssignToSelectedClient
          ? FloatingActionButton.extended(
              onPressed: state.busy
                  ? null
                  : () => _showAssignDialog(
                        localPrograms: localPrograms,
                      ),
              icon: const Icon(Icons.send_outlined),
              label: const Text('Asignar'),
            )
          : null,
      body: SafeArea(bottom: false, 
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: RefreshIndicator(
              onRefresh: () async {
                await ref
                    .read(coachProgramAssignmentsProvider.notifier)
                    .refresh();
              },
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: SecondaryScreenInsets.scrollPadding(context, const EdgeInsets.fromLTRB(20, 20, 20, 110)),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Text(
                        'Las asignaciones contienen solo el programa prescrito. '
                        'No copian historial, PRs, medidas ni memoria de ejercicios '
                        'del entrenador.',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (!identity.signedIn)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(20),
                        child: Text(
                          'Se necesita una cuenta permanente para recibir o '
                          'asignar programas.',
                        ),
                      ),
                    )
                  else if (state.operation ==
                          CoachProgramAssignmentOperation.loading &&
                      assignments.isEmpty)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.all(30),
                        child: CircularProgressIndicator(),
                      ),
                    )
                  else if (assignments.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(20),
                        child: Text('No hay programas asignados todavía.'),
                      ),
                    )
                  else
                    for (final assignment in assignments) ...[
                      _AssignmentSummaryCard(
                        assignment: assignment,
                        currentUserId: userId,
                        busy: state.busy,
                        onOpen: () => _openAssignment(assignment),
                      ),
                      const SizedBox(height: 10),
                    ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showAssignDialog({
    required List<TrainingProgram> localPrograms,
  }) async {
    final clientUserId = widget.clientUserId;
    if (clientUserId == null) return;
    if (localPrograms.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Primero crea un programa local para poder asignarlo.'),
        ),
      );
      return;
    }

    var selectedProgramId = localPrograms.first.id;
    var startsOn = DateTime.now();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Asignar programa'),
          content: SizedBox(
            width: 520,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AppSelectFormField<String>(
                  initialValue: selectedProgramId,
                  decoration: const InputDecoration(
                    labelText: 'Programa local',
                  ),
                  items: [
                    for (final program in localPrograms)
                      DropdownMenuItem(
                        value: program.id,
                        child: Text(program.name),
                      ),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    setDialogState(() => selectedProgramId = value);
                  },
                ),
                const SizedBox(height: 16),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.calendar_today_outlined),
                  title: const Text('Fecha de inicio'),
                  subtitle: Text(_dateLabel(startsOn)),
                  trailing: const Icon(Icons.edit_calendar_outlined),
                  onTap: () async {
                    final selected = await AppDatePicker.show(
                      context: context,
                      firstDate: DateTime.now()
                          .subtract(const Duration(days: 1)),
                      lastDate: DateTime.now()
                          .add(const Duration(days: 365)),
                      initialDate: startsOn,
                    );
                    if (selected != null) {
                      setDialogState(() => startsOn = selected);
                    }
                  },
                ),
                const SizedBox(height: 8),
                const Text(
                  'Se enviará una instantánea del programa. Cambiar tu copia '
                  'local después no modifica lo que el cliente ya recibió.',
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Asignar'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || !mounted || ref.read(appIdentityProvider).userId!=_viewerId) return;
    await ref
        .read(coachProgramAssignmentsProvider.notifier)
        .assignLocalProgram(
          clientUserId: clientUserId,
          programId: selectedProgramId,
          startsOn: startsOn,
        );
  }

  Future<void> _openAssignment(
    CoachProgramAssignmentSummary summary,
  ) async {
    final assignment = await ref
        .read(coachProgramAssignmentsProvider.notifier)
        .openAssignment(summary.id);
    if (!mounted || assignment == null || ref.read(appIdentityProvider).userId!=_viewerId) return;

    final userId = ref.read(appIdentityProvider).userId;
    final isClient = assignment.summary.isClient(userId);
    final canAccept = isClient &&
        assignment.summary.status == AssignedProgramStatus.assigned;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(assignment.summary.name),
        content: SizedBox(
          width: 620,
          height: MediaQuery.sizeOf(context).height * 0.62,
          child: ListView(
            children: [
              _ProgramMetadata(assignment: assignment),
              if (isClient) ...[
                const SizedBox(height: 14),
                _ClientRevisionStateCard(
                  assignmentId: assignment.summary.id,
                ),
              ],
              const SizedBox(height: 14),
              for (final routine in assignment.routines) ...[
                Card(
                  child: ExpansionTile(
                    title: Text(routine.name),
                    subtitle: Text(
                      '${routine.exercises.length} ejercicio(s)',
                    ),
                    children: [
                      for (final exercise in routine.exercises)
                        ListTile(
                          title: Text(exercise.name),
                          subtitle: Text(
                            '${exercise.targetSets} × '
                            '${exercise.targetRepsMin}-'
                            '${exercise.targetRepsMax} · '
                            'descanso ${exercise.restSeconds}s',
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
              ],
              if (assignment.notes.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  'Notas',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 4),
                Text(assignment.notes),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cerrar'),
          ),
          if (canAccept)
            FilledButton.icon(
              onPressed: () async {
                Navigator.pop(dialogContext);
                await _confirmInstall(summary.id);
              },
              icon: const Icon(Icons.download_done_outlined),
              label: const Text('Aceptar e instalar'),
            ),
        ],
      ),
    );
  }

  Future<void> _confirmInstall(String assignmentId) async {
    final activate = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Instalar programa'),
        content: const Text(
          '¿Quieres instalarlo como tu programa activo? '
          'Tu historial anterior se conserva; solo cambia cuál programa '
          'queda activo para las próximas sesiones.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancelar'),
          ),
          OutlinedButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Instalar sin activar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Instalar y activar'),
          ),
        ],
      ),
    );

    if (activate == null || !mounted || ref.read(appIdentityProvider).userId!=_viewerId) return;
    await ref
        .read(coachProgramAssignmentsProvider.notifier)
        .acceptAndInstall(
          assignmentId,
          activate: activate,
        );
  }
}

class _ClientRevisionStateCard extends ConsumerWidget {
  final String assignmentId;

  const _ClientRevisionStateCard({
    required this.assignmentId,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(coachProgramRevisionStateProvider(assignmentId));
    final installing = ref.watch(
      coachProgramAssignmentsProvider.select(
        (value) =>
            value.operation ==
                CoachProgramAssignmentOperation.installingRevision ||
            value.operation ==
                CoachProgramAssignmentOperation.checkingRevisionInstall,
      ),
    );
    return state.when(
      loading: () => const Card(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Row(
            children: [
              SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              SizedBox(width: 12),
              Expanded(child: Text('Comprobando revisiones…')),
            ],
          ),
        ),
      ),
      error: (_, _) => Card(
        child: ListTile(
          leading: const Icon(Icons.sync_problem_outlined),
          title: const Text('No se pudieron comprobar las revisiones'),
          trailing: IconButton(
            tooltip: 'Reintentar',
            onPressed: () =>
                ref.invalidate(coachProgramRevisionStateProvider(assignmentId)),
            icon: const Icon(Icons.refresh),
          ),
        ),
      ),
      data: (value) {
        if (value == null) return const SizedBox.shrink();

        final latestRevisionId = value.latestRevisionId;
        if (value.hasPendingRevision &&
            value.canAcceptLatest &&
            latestRevisionId != null) {
          return Card(
            child: ListTile(
              leading: const Icon(Icons.new_releases_outlined),
              title: Text(
                'Revisión ${value.latestRevisionNumber} disponible',
              ),
              subtitle: const Text(
                'Revísala y acéptala explícitamente. '
                'Aceptar no instala ni cambia tu programa local.',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => CoachProgramRevisionReviewPage(
                      assignmentId: assignmentId,
                      revisionId: latestRevisionId,
                    ),
                  ),
                );
              },
            ),
          );
        }

        final acceptedRevisionNumber = value.acceptedRevisionNumber;
        final acceptedRevisionId = value.acceptedRevisionId;
        if (acceptedRevisionNumber != null && acceptedRevisionId != null) {
          final installed = ref.watch(
            coachProgramInstalledRevisionProvider((
              assignmentId: assignmentId,
              revisionId: acceptedRevisionId,
            )),
          );
          return Card(
            child: ListTile(
              leading: installing
                  ? const SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(
                      installed
                          ? Icons.download_done_outlined
                          : Icons.cloud_download_outlined,
                    ),
              title: Text(
                installed
                    ? 'Revisión $acceptedRevisionNumber instalada'
                    : 'Revisión $acceptedRevisionNumber aceptada',
              ),
              subtitle: Text(
                installed
                    ? 'Esta revisión ya está instalada en este dispositivo. '
                        'Puedes reinstalarla de forma segura si lo necesitas.'
                    : value.revisionAccessActive
                        ? 'Aceptada en tu cuenta y pendiente de instalar en '
                            'este dispositivo. Puedes reintentar sin volver '
                            'a aceptarla.'
                        : 'Aceptada en tu cuenta y recuperable en este '
                            'dispositivo aunque el acceso del coach haya '
                            'cambiado.',
              ),
              trailing: IconButton(
                tooltip: installed
                    ? 'Reinstalar revisión'
                    : 'Instalar revisión aceptada',
                onPressed: installing
                    ? null
                    : () => _installAcceptedRevision(
                          context,
                          ref,
                          acceptedRevisionNumber,
                        ),
                icon: Icon(
                  installed
                      ? Icons.refresh_outlined
                      : Icons.download_outlined,
                ),
              ),
            ),
          );
        }

        return const SizedBox.shrink();
      },
    );
  }

  Future<void> _installAcceptedRevision(
    BuildContext context,
    WidgetRef ref,
    int revisionNumber,
  ) async {
    final activate = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Instalar revisión $revisionNumber'),
        content: const Text(
          'Se instalará exactamente la revisión que ya aceptaste. '
          'Si esta misma revisión ya está instalada, se reutilizará la copia '
          'local existente en lugar de crear un duplicado.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancelar'),
          ),
          OutlinedButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Instalar sin activar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Instalar y activar'),
          ),
        ],
      ),
    );
    if (activate == null || !context.mounted) return;

    final notifier =
        ref.read(coachProgramAssignmentsProvider.notifier);
    final assessment =
        await notifier.assessAcceptedRevisionInstall(assignmentId);
    if (!context.mounted) return;
    if (assessment == null) {
      final result = ref.read(coachProgramAssignmentsProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.message ??
                'No se pudo comprobar la copia local del programa.',
          ),
        ),
      );
      return;
    }

    var confirmLocalChanges = false;
    if (assessment.requiresLocalChangeConfirmation) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Cambios locales detectados'),
          content: SizedBox(
            width: 540,
            child: ListView(
              shrinkWrap: true,
              children: [
                Text(
                  assessment.installedRevisionNumber == null
                      ? 'La copia instalada anteriormente no puede '
                          'verificarse automáticamente.'
                      : 'La copia de la revisión '
                          '${assessment.installedRevisionNumber} tiene '
                          'cambios locales:',
                ),
                const SizedBox(height: 12),
                for (final change in assessment.localChanges)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('• '),
                        Expanded(child: Text(change)),
                      ],
                    ),
                  ),
                const SizedBox(height: 10),
                const Text(
                  'Tus cambios se conservarán en la copia anterior. '
                  'La revisión nueva se instalará como una copia separada '
                  'administrada por tu coach.',
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Conservar y cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Instalar revisión nueva'),
            ),
          ],
        ),
      );
      if (confirmed != true || !context.mounted) return;
      confirmLocalChanges = true;
    }

    final success = await notifier.installAcceptedRevision(
      assignmentId,
      activate: activate,
      confirmLocalChanges: confirmLocalChanges,
    );
    if (!context.mounted) return;
    final result = ref.read(coachProgramAssignmentsProvider);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.message ??
              (success
                  ? 'Revisión instalada.'
                  : 'No se pudo instalar la revisión.'),
        ),
      ),
    );
  }
}

class _AssignmentSummaryCard extends StatelessWidget {
  final CoachProgramAssignmentSummary assignment;
  final String? currentUserId;
  final bool busy;
  final VoidCallback onOpen;

  const _AssignmentSummaryCard({
    required this.assignment,
    required this.currentUserId,
    required this.busy,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    final asCoach = assignment.isCoach(currentUserId);
    return Card(
      child: ListTile(
        leading: Icon(
          asCoach ? Icons.upload_outlined : Icons.download_outlined,
        ),
        title: Text(assignment.name),
        subtitle: Text(
          [
            asCoach ? 'Asignado por ti' : 'Asignado por entrenador',
            '${assignment.durationWeeks} semanas',
            'Inicio ${_dateLabel(assignment.startsOn)}',
          ].join(' · '),
        ),
        trailing: Chip(label: Text(_statusLabel(assignment.status))),
        onTap: busy ? null : onOpen,
      ),
    );
  }
}

class _ProgramMetadata extends StatelessWidget {
  final CoachProgramAssignment assignment;

  const _ProgramMetadata({required this.assignment});

  @override
  Widget build(BuildContext context) {
    final weekdays = assignment.summary.trainingWeekdays.toList()..sort();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${assignment.summary.durationWeeks} semanas',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
        Text('Inicio: ${_dateLabel(assignment.summary.startsOn)}'),
        if (weekdays.isNotEmpty)
          Text(
            'Días: ${weekdays.map(_weekdayLabel).join(', ')}',
          ),
        const SizedBox(height: 8),
        const Text(
          'Al instalar se crean IDs locales nuevos. '
          'El historial previo no se reescribe.',
        ),
      ],
    );
  }
}

String _statusLabel(AssignedProgramStatus status) => switch (status) {
      AssignedProgramStatus.assigned => 'Pendiente',
      AssignedProgramStatus.accepted => 'Aceptado',
      AssignedProgramStatus.archived => 'Archivado',
    };

String _weekdayLabel(int weekday) => switch (weekday) {
      DateTime.monday => 'Lun',
      DateTime.tuesday => 'Mar',
      DateTime.wednesday => 'Mié',
      DateTime.thursday => 'Jue',
      DateTime.friday => 'Vie',
      DateTime.saturday => 'Sáb',
      DateTime.sunday => 'Dom',
      _ => '?',
    };

String _dateLabel(DateTime value) {
  final day = value.day.toString().padLeft(2, '0');
  final month = value.month.toString().padLeft(2, '0');
  return '$day/$month/${value.year}';
}
