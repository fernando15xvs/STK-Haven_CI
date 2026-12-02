import 'package:gym_tracker/core/theme/components/app_empty_state.dart';
import 'package:gym_tracker/core/theme/app_date_text.dart';
import 'package:gym_tracker/core/theme/components/app_date_picker.dart';
import 'package:gym_tracker/core/layout/mobile_content_frame.dart';
import 'package:core/core/services/personal_motivational_reminder_service.dart';
import 'package:core/database/hive/hive_boxes.dart';
import 'package:core/features/profile/data/personal_reminder_repository.dart';
import 'package:core/features/profile/domain/personal_reminder_settings.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';
import 'package:hive_flutter/hive_flutter.dart';

class PersonalReminderPage extends StatefulWidget {
  const PersonalReminderPage({super.key});

  @override
  State<PersonalReminderPage> createState() => _PersonalReminderPageState();
}

class _PersonalReminderPageState extends State<PersonalReminderPage> {
  late final PersonalReminderRepository _repository;
  List<PersonalReminderMessage> _messages = [];
  int _interval = 60;
  int _startMinute=480,_endMinute=1320;
  bool _allowExit=false,_confirmingExit=false;
  bool _enabled = false;
  bool _showMessage = false;
  bool _busy = false;
  bool _dirty = false;
  String? _notice;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _repository = PersonalReminderRepository(
      Hive.box(HiveBoxes.personalReminders),
    );
    _reset(_repository.read());
  }

  void _reset(PersonalReminderSettings settings) {
    _messages = settings.messages.toList();
    _interval = settings.intervalMinutes;
    _startMinute=settings.messages.isEmpty&&settings.startMinute==0&&settings.endMinute==1440?480:settings.startMinute;
    _endMinute=settings.messages.isEmpty&&settings.startMinute==0&&settings.endMinute==1440?1320:settings.endMinute;
    _enabled = settings.enabled;
    _showMessage = settings.showMessageInNotification;
    _dirty = false;
  }

  PersonalReminderSettings get _draft => PersonalReminderSettings(
    messages: _messages,
    intervalMinutes: _interval,
    startMinute:_startMinute,endMinute:_endMinute,
    enabled: _enabled,
    showMessageInNotification: _showMessage,
  );

  void _feedback(String value, {bool error = false}) {
    if (!mounted) return;
    setState(() { _notice = value; _error = error; });
  }

  void _update(VoidCallback change) {
    if (_busy) return;
    setState(() {
      change();
      _dirty = true;
      _notice = null;
    });
  }

  Future<void> _editMessage({int? index}) async {
    if (_busy || (index == null &&
        _messages.length >= PersonalReminderSettings.maxMessages)) return;
    final original = index == null ? null : _messages[index];
    final edited = await showDialog<PersonalReminderMessage>(
      context: context,
      builder: (_) => _PersonalReminderEditorDialog(original: original),
    );
    if (edited == null || !mounted) return;
    _update(() {
      if (index == null) {
        _messages.add(edited);
      } else {
        _messages[index] = edited;
      }
    });
  }

  void _move(int index, int direction) {
    final target = index + direction;
    if (target < 0 || target >= _messages.length) return;
    _update(() {
      final item = _messages.removeAt(index);
      _messages.insert(target, item);
    });
  }

  Future<void> _removeMessage(int index) async {
    if (_busy) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Quitar mensaje'),
        content: const Text('El mensaje se quitará de la rotación '
            'cuando guardes los cambios.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Quitar')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    _update(() {
      _messages.removeAt(index);
      if (_messages.isEmpty) _enabled = false;
    });
  }

  Future<void> _save() async {
    if (_busy || kIsWeb) return;
    final candidate = _draft;
    if (!candidate.isValid) {
      _feedback('Añade al menos un mensaje válido para activar los avisos.',
          error: true);
      return;
    }
    setState(() { _busy = true; _notice = null; });
    try {
      if (candidate.enabled &&
          !await PersonalMotivationalReminderService.requestPermission()) {
        _feedback('Activa las notificaciones de STK Haven en el teléfono.',
            error: true);
        return;
      }
      await PersonalMotivationalReminderService.synchronize(candidate);
      await _repository.write(candidate);
      if (mounted) setState(() => _dirty = false);
      _feedback(candidate.enabled
          ? 'Notificaciones activadas. Se enviará un mensaje cada ' +
              candidate.intervalMinutes.toString() + ' minutos.'
          : 'Mensajes guardados correctamente. Notificaciones desactivadas: '
              'no recibirás avisos hasta que las actives y guardes.');
    } catch (error) {
      // Never leave an outdated sensitive lock-screen preview scheduled.
      try {
        await PersonalMotivationalReminderService.cancel();
        await _repository.write(candidate.copyWith(enabled: false));
      } catch (_) {
        // Show an error rather than pretending cancellation succeeded.
      }
      if (mounted) setState(() { _enabled = false; _dirty = true; });
      _feedback(error is StateError ? error.message.toString()
          : 'No pudimos actualizar las notificaciones. Revisa los permisos del dispositivo.', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _checkScheduledNotifications() async {
    if (kIsWeb || _busy) return;
    setState(() => _busy = true);
    try {
      final settings = _repository.read();
      final expected = PersonalMotivationalReminderService.expectedSlots(settings);
      final actual = await PersonalMotivationalReminderService.pendingSlots();
      _feedback(expected == 0
          ? 'No hay mensajes programados. Activa «Recibir notificaciones '
              'de mis mensajes» y pulsa el botón de guardar.'
          : actual == expected
              ? 'Avisos confirmados en el dispositivo: $actual de $expected.'
              : 'Solo hay $actual de $expected avisos programados. '
                  'Revisa las notificaciones de STK Haven en Ajustes del teléfono '
                  'y vuelve a guardar la rotación.',
          error: expected > 0 && actual != expected);
    } catch (_) {
      _feedback('No fue posible consultar los avisos de iOS/Android.',
          error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _preview(PersonalReminderMessage item) async {
    if (_busy || kIsWeb) return;
    setState(() => _busy = true);
    try {
      if (!await PersonalMotivationalReminderService.requestPermission()) {
        _feedback('Activa las notificaciones en los ajustes del dispositivo.',
            error: true);
        return;
      }
      await PersonalMotivationalReminderService.showPreview(_draft, item);
      _feedback('Notificación de prueba enviada.');
    } catch (_) {
      _feedback('No se pudo mostrar la notificación de prueba.', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteAll() async {
    if (_busy || kIsWeb) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Borrar todos mis mensajes'),
        content: const Text('Se borrarán de este dispositivo '
            'y se cancelarán todas sus notificaciones.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Borrar todos')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await PersonalMotivationalReminderService.cancel();
      await _repository.clear();
      if (mounted) setState(() => _reset(PersonalReminderSettings()));
      _feedback('Todos los mensajes fueron borrados y los avisos cancelados.');
    } catch (_) {
      _feedback('No se pudo completar el borrado.', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickTime(bool start)async{
    final value=start?_startMinute:_endMinute;
    final selected=await AppTimePicker.show(context:context,initialTime:TimeOfDay(hour:(value~/60)%24,minute:value%60));
    if(selected==null||!mounted)return;
    final minutes=selected.hour*60+selected.minute;
    final candidate=!start&&minutes==0?1440:minutes;
    if(start?candidate>=_endMinute:candidate<=_startMinute){
      _feedback('El inicio debe ser anterior al fin.',error:true);return;
    }
    _update((){if(start){_startMinute=candidate;}else{_endMinute=candidate;}});
  }

  Future<void> _confirmExit(bool didPop)async{
    if(didPop||_busy||_allowExit||!_dirty||_confirmingExit)return;
    _confirmingExit=true;
    try{
      final discard=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
        title:const Text('¿Descartar cambios?'),content:const Text('Los mensajes guardados se conservarán.'),
        actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Seguir editando')),
          FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Descartar'))]));
      if(discard==true&&mounted){setState(()=>_allowExit=true);WidgetsBinding.instance.addPostFrameCallback((_){if(mounted)Navigator.pop(context);});}
    }finally{_confirmingExit=false;}
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final ui=AppUiTokens.of(context);
    return PopScope(canPop:_allowExit||(!_dirty&&!_busy),onPopInvokedWithResult:(didPop,_)=>_confirmExit(didPop),child:Scaffold(
      appBar: AppBar(title: const Text('Mis mensajes personales')),
      body: SafeArea(bottom: false, child: Center(child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 780),
        child: ListView(
          padding: SecondaryScreenInsets.scrollPadding(context, AppUiTokens.of(context).pageInsets()),
          children: [
            if(_messages.isNotEmpty)PremiumCard(
              padding:ui.compactCardInsets,
              child: Padding(
                padding: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      secondary: Icon(_enabled
                          ? Icons.notifications_active_outlined
                          : Icons.notifications_off_outlined),
                      title: const Text('Recibir notificaciones de mis mensajes'),
                      subtitle: Text(
                        _messages.isEmpty
                            ? 'Primero añade un mensaje para poder activar los avisos.'
                            : _enabled
                                ? 'Recibirás un mensaje cada $_interval minutos después de guardar.'
                                : 'Desactivado: tus mensajes están guardados, pero no se enviarán avisos.',
                      ),
                      value: _enabled && !kIsWeb,
                      onChanged: _busy || kIsWeb || _messages.isEmpty
                          ? null
                          : (value) => _update(() => _enabled = value),
                    ),
                    const Padding(
                      padding: EdgeInsets.only(left: 4, right: 4),
                      child: Text('Guarda los cambios para aplicarlos.'),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(height:ui.sectionGap),
            Row(children: [
              Expanded(child: Text(
                'Mis mensajes (' + _messages.length.toString() + '/' +
                    PersonalReminderSettings.maxMessages.toString() + ')',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold))),
              OutlinedButton.icon(
                onPressed: _busy ||
                    _messages.length >= PersonalReminderSettings.maxMessages
                    ? null : () => _editMessage(),
                icon: const Icon(Icons.add),
                label: const Text('Añadir'),
              ),
            ]),
            SizedBox(height:ui.itemGap),
            if (_messages.isEmpty)
              const AppEmptyState(icon:Icons.favorite_border,title:'Aún no hay mensajes',description:'Añade tu primer mensaje personal. Los avisos son opcionales.'),
            for (var i = 0; i < _messages.length; i++) ...[
              PremiumCard(
                padding:EdgeInsets.zero,
                key: ValueKey('personal-message-' + i.toString()),
                child: ExpansionTile(
                  leading: CircleAvatar(child: Text((i + 1).toString())),
                  title: Text(_messages[i].title, maxLines: 2,
                    overflow: TextOverflow.ellipsis),
                  subtitle: const Text('Toca para leer el mensaje completo'),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: SelectableText(_messages[i].message),
                    ),
                    const SizedBox(height: 10),
                    Wrap(spacing: 2, runSpacing: 2, children: [
                      IconButton(
                        tooltip: 'Mover arriba',
                        onPressed: _busy || i == 0
                            ? null : () => _move(i, -1),
                        icon: const Icon(Icons.arrow_upward)),
                      IconButton(
                        tooltip: 'Mover abajo',
                        onPressed: _busy || i == _messages.length - 1
                            ? null : () => _move(i, 1),
                        icon: const Icon(Icons.arrow_downward)),
                      IconButton(
                        tooltip: 'Editar',
                        onPressed: _busy ? null : () => _editMessage(index: i),
                        icon: const Icon(Icons.edit_outlined)),
                      IconButton(
                        tooltip: 'Probar notificación',
                        onPressed: _busy || kIsWeb
                            ? null : () => _preview(_messages[i]),
                        icon: const Icon(Icons.notifications_outlined)),
                      IconButton(
                        tooltip: 'Eliminar mensaje',
                        onPressed: _busy ? null : () => _removeMessage(i),
                        icon: const Icon(Icons.delete_outline)),
                    ]),
                  ],
                ),
              ),
            ],
            if(_messages.isNotEmpty)...[
            SizedBox(height:ui.sectionGap),
            Text('Frecuencia de las notificaciones',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 30, label: Text('30 min')),
                ButtonSegment(value: 60, label: Text('1 hora')),
                ButtonSegment(value: 120, label: Text('2 h')),
              ],
              selected: {_interval},
              onSelectionChanged: _busy ? null
                : (values) => _update(() => _interval = values.first),
            ),
            ListTile(contentPadding:EdgeInsets.zero,title:const Text('Desde'),trailing:Text(AppDateText.clock(_startMinute)),onTap:_busy?null:()=>_pickTime(true)),
            ListTile(contentPadding:EdgeInsets.zero,title:const Text('Hasta'),trailing:Text(AppDateText.clock(_endMinute)),onTap:_busy?null:()=>_pickTime(false)),
            const SizedBox(height: 14),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Mostrar el contenido en la notificación'),
              subtitle: const Text(
                'Privacidad únicamente: no activa ni desactiva los avisos. '
                'Si lo habilitas, el título y un fragmento del mensaje '
                'podrán aparecer en la pantalla bloqueada.',
              ),
              value: _showMessage,
              onChanged: _busy ? null
                : (value) => _update(() => _showMessage = value),
            ),
            if (_messages.isNotEmpty)
              PremiumCard(child: Padding(
                padding: EdgeInsets.zero,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Así se verá el primer aviso',
                        style: theme.textTheme.titleMedium),
                    const SizedBox(height: 10),
                    Text(_draft.notificationTitleFor(_messages.first),
                        style: const TextStyle(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text(_draft.notificationBodyFor(_messages.first)),
                    const SizedBox(height: 6),
                    Text('Los mensajes completos se leen aquí, '
                        'no en la notificación.',
                      style: theme.textTheme.bodySmall),
                  ],
                ),
              )),
            ],
            SizedBox(height:ui.itemGap),
            if (kIsWeb)
              const Text('Los avisos se programan únicamente en Android e iOS. '
                  'No hay notificaciones periódicas en la web.'),
            const Text('El sistema puede retrasar las alertas por '
                'restricciones de batería. La secuencia se distribuye '
                'por turnos y el ciclo diario vuelve a comenzar cada día.'),
            if (_dirty)
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Text('Tienes cambios sin guardar.',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            if (_notice != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Semantics(liveRegion: true,
                  child: Text(_notice!, style: TextStyle(
                    color: _error ? colors.error : colors.primary,
                    fontWeight: FontWeight.w600))),
              ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _busy || kIsWeb ? null : _save,
              icon: const Icon(Icons.save_outlined),
              label: const Text('Guardar cambios'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52)),
            ),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 4, children: [
              OutlinedButton.icon(
                onPressed: _busy || kIsWeb
                    ? null : _checkScheduledNotifications,
                icon: const Icon(Icons.fact_check_outlined),
                label: const Text('Verificar avisos'),
              ),
              TextButton.icon(
                onPressed: _busy || kIsWeb || (_messages.isEmpty&&!_dirty) ? null : _deleteAll,
                icon: const Icon(Icons.delete_forever_outlined),
                label: const Text('Borrar todos'),
              ),
            ]),
            const SizedBox(height: 12),
            Text('Estos mensajes son personales y permanecen '
                'en este dispositivo. Si recibir tantos avisos '
                'te resulta abrumador, puedes desactivar los avisos sin borrar tus mensajes.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant)),
          ],
        ),
      ))),
    ));
  }
}


class _PersonalReminderEditorDialog extends StatefulWidget {
  final PersonalReminderMessage? original;
  const _PersonalReminderEditorDialog({this.original});

  @override
  State<_PersonalReminderEditorDialog> createState() =>
      _PersonalReminderEditorDialogState();
}

class _PersonalReminderEditorDialogState
    extends State<_PersonalReminderEditorDialog> {
  final _key = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _message;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.original?.title ?? '');
    _message = TextEditingController(text: widget.original?.message ?? '');
  }

  @override
  void dispose() {
    _title.dispose();
    _message.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.original == null ? 'Nuevo mensaje' : 'Editar mensaje'),
    content: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 550),
      child: SingleChildScrollView(
        child: Form(
          key: _key,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(
              controller: _title,
              textCapitalization: TextCapitalization.sentences,
              maxLength: PersonalReminderMessage.maxTitleLength,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Título',
                hintText: 'Por qué quiero seguir adelante',
                prefixIcon: Icon(Icons.title_rounded),
                border: OutlineInputBorder(),
              ),
              validator: (v) => PersonalReminderMessage.validateTitle(v ?? ''),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _message,
              keyboardType: TextInputType.multiline,
              textInputAction: TextInputAction.newline,
              textCapitalization: TextCapitalization.sentences,
              maxLength: PersonalReminderMessage.maxMessageLength,
              minLines: 5,
              maxLines: 12,
              decoration: const InputDecoration(
                labelText: 'Mensaje completo',
                hintText: 'Hoy vuelvo a elegir lo que me hace bien...',
                alignLabelWithHint: true,
                border: OutlineInputBorder(),
              ),
              validator: (v) =>
                  PersonalReminderMessage.validateMessage(v ?? ''),
            ),
          ]),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: () {
          if (_key.currentState?.validate() != true) return;
          Navigator.pop(context, PersonalReminderMessage(
            title: _title.text.trim(),
            message: _message.text.trim(),
          ));
        },
        child: Text(widget.original == null ? 'Añadir' : 'Guardar cambios'),
      ),
    ],
  );
}
