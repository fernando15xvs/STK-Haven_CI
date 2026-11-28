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

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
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

  Future<void> _dismiss(String id) async {
    setState(() => _dismissed = {..._dismissed, id});
    // Cap storage growth; keep only recent dismissed evidence identities.
    final current = _dismissed.toList();
    if (current.length > 80) {
      _dismissed = current.skip(current.length - 80).toSet();
    }
    await _prefs?.setStringList(_dismissedKey, _dismissed.toList());
  }

  Future<void> _restore() async {
    setState(() => _dismissed = {});
    await _prefs?.remove(_dismissedKey);
  }

  @override
  Widget build(BuildContext context) {
    final visible = widget.insights
        .where((item) => !_dismissed.contains(item.id))
        .toList(growable: false);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('OBSERVACIONES DEL ENTRENAMIENTO',
            style: theme.textTheme.titleSmall),
        const SizedBox(height: 5),
        Text('Lecturas automáticas de tus registros. No son diagnósticos '
            'ni recomendaciones obligatorias.',
            style: theme.textTheme.bodySmall),
        const SizedBox(height: 12),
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
          for (final insight in visible)
            Padding(
              key: ValueKey('insight_${insight.id}'),
              padding: const EdgeInsets.only(bottom: 10),
              child: PremiumCard(
                padding: EdgeInsets.zero,
                child: ExpansionTile(
                  key: ValueKey('expand_${insight.id}'),
                  tilePadding: AppUiTokens.of(context).compactCardInsets,
                  childrenPadding: EdgeInsets.fromLTRB(
                    AppUiTokens.of(context).cardPadding,0,
                    AppUiTokens.of(context).cardPadding,8),
                  leading: Icon(switch(insight.type) {
                    ProgressInsightType.consistency => Icons.event_available_outlined,
                    ProgressInsightType.exercise => Icons.show_chart_outlined,
                    ProgressInsightType.muscle => Icons.layers_outlined,
                  },color:theme.colorScheme.primary),
                  title: Text(insight.title,style:AppTypography.headlineSmall),
                  subtitle: Text(insight.periodLabel,style:AppTypography.bodySmall),
                  trailing: Row(mainAxisSize:MainAxisSize.min,children:[
                    IconButton(key:ValueKey('dismiss_${insight.id}'),
                      tooltip:'Descartar',onPressed:()=>_dismiss(insight.id),
                      icon:const Icon(Icons.close,size:18)),
                    const Icon(Icons.expand_more),
                  ]),
                  children:[
                    Align(alignment:Alignment.centerLeft,child:Text(insight.explanation)),
                    const SizedBox(height:8),
                    Align(alignment:Alignment.centerLeft,child:Text('Evidencia: ${insight.evidence}',
                      style:theme.textTheme.bodySmall)),
                  ],
                ),
              ),
            ),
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
