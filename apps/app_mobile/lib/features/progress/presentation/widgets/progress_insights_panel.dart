import 'package:gym_tracker/core/theme/components/app_context_menu.dart';
import 'package:core/features/progress/application/progress_insight_calculator.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:gym_tracker/core/theme/app_colors.dart';
import 'package:gym_tracker/core/theme/components/premium_card.dart';

/// No new tab: these observations only appear inside Progreso > Resumen.
/// Dismissal IDs are local, scoped to filter/evidence and never sent to cloud.
class ProgressInsightsPanel extends StatefulWidget {
  const ProgressInsightsPanel({super.key, required this.insights});

  final List<ProgressInsight> insights;

  @override
  State<ProgressInsightsPanel> createState() => _ProgressInsightsPanelState();
}

class _ProgressInsightsPanelState extends State<ProgressInsightsPanel> {
  static const _dismissedKey = 'progress_insights.dismissed.v1';
  SharedPreferences? _prefs;
  Set<String> _dismissed = {};
  bool _loading = true;
  // Only retain an in-flight tail, never a settled Future from an older route
  // or test zone. Reads still wait for outstanding persistence.
  static Future<void>? _writes;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final pending = _writes;
      if (pending != null) await pending;
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        _prefs = prefs;
        _dismissed = prefs.getStringList(_dismissedKey)?.toSet() ?? {};
        _loading = false;
      });
    } catch (_) {
      // Storage failure should not hide observations or crash Progreso.
      if (mounted) setState(() => _loading = false);
    }
  }

  // Serialize writes even across route recreation. Keep immediate UI feedback
  // and show a recoverable message if persistent storage is unavailable.
  Future<void> _persist(Set<String> snapshot) async {
    final prefs=_prefs;
    if(prefs==null)return;
    Future<void> write() async {
      final ok=snapshot.isEmpty
        ? await prefs.remove(_dismissedKey)
        : await prefs.setStringList(_dismissedKey,snapshot.toList());
      if(!ok)throw StateError('No se pudo guardar');
    }
    final previous = _writes;
    final result = previous == null ? write() : previous.then((_) => write());
    final tail = result.then<void>((_) {},onError:(Object _,StackTrace __){});
    _writes = tail;
    try { await result; }
    catch (_) {
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content:Text('No se pudo guardar la preferencia.')));
    } finally {
      // Never clear a newer queued write; release this tail once settled.
      await tail;
      if (identical(_writes, tail)) _writes = null;
    }
  }

  Future<void> _dismiss(String id) async {
    final current=[..._dismissed,id];
    final snapshot=current.skip(current.length>80?current.length-80:0).toSet();
    setState(()=>_dismissed=snapshot);
    await _persist(snapshot);
  }

  Future<void> _restore() async {
    setState(()=>_dismissed={});
    await _persist({});
  }

  @override
  Widget build(BuildContext context) {
    final visible = widget.insights
        .where((item) => !_dismissed.contains(item.id))
        .toList(growable: false);
    final theme = Theme.of(context);
    final colors = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header:true,child:Text('Observaciones',
            style: AppTypography.headlineSmall)),
        const SizedBox(height: AppSpacing.xs),
        Text('Basadas en tus registros; no son diagnósticos.',
            style: theme.textTheme.bodySmall),
        SizedBox(height: AppUiTokens.of(context).itemGap),
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(14),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (widget.insights.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Text(
              'Todavía no hay evidencia suficiente en este período '
              'para generar observaciones fiables.',
            ),
          )
        else if (visible.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: Text('Has descartado las observaciones disponibles.'),
          )
        else
          PremiumCard(padding:EdgeInsets.zero,child:Column(children:[
            for (final (index,insight) in visible.indexed) ...[
              if(index>0)const Divider(height:1),
              KeyedSubtree(key:ValueKey('insight_${insight.id}'),child:ExpansionTile(
                  key: ValueKey('expand_${insight.id}'),
                  shape: const Border(),
                  collapsedShape: const Border(),
                  tilePadding: AppUiTokens.of(context).compactCardInsets,
                  childrenPadding: EdgeInsets.fromLTRB(
                    AppUiTokens.of(context).cardPadding,0,
                    AppUiTokens.of(context).cardPadding,8),
                  leading: Icon(switch(insight.type) {
                    ProgressInsightType.consistency => Icons.event_available_outlined,
                    ProgressInsightType.exercise => Icons.show_chart_outlined,
                    ProgressInsightType.muscle => Icons.layers_outlined,
                  },color:colors.primary),
                  title: Text(insight.title,style:AppTypography.bodyMedium.copyWith(fontWeight:FontWeight.w600)),
                  children:[
                    Align(alignment:Alignment.centerLeft,child:Text(insight.evidence,style:AppTypography.bodyMedium)),
                    SizedBox(height:AppUiTokens.of(context).itemGap/2),
                    Align(alignment:Alignment.centerLeft,child:Text(insight.periodLabel,style:theme.textTheme.bodySmall)),
                    const SizedBox(height:AppSpacing.sm),
                    Align(alignment:Alignment.centerLeft,child:Text(insight.explanation)),
                    Align(alignment:Alignment.centerRight,child:AppContextMenu<String>(
                      key:ValueKey('dismiss_${insight.id}'),tooltip:'Opciones de observación',
                      onSelected:(_)=>_dismiss(insight.id),
                      itemBuilder:(_)=>const [PopupMenuItem(value:'dismiss',child:Text('Descartar'))],
                    )),
                  ],
                )),
            ],
          ])),
        if (!_loading && _dismissed.isNotEmpty)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              key: const ValueKey('restore_progress_insights'),
              onPressed: _restore,
              child: const Text('Restablecer observaciones descartadas'),
            ),
          ),
      ],
    );
  }
}
