import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every working set exposes an accessible menu including delete', () {
    final source = File(
      'lib/features/workout/presentation/active_workout_page_content.dart',
    ).readAsStringSync();
    expect(source, contains("tooltip: 'Acciones de la serie'"));
    expect(source, contains("value: 'delete'"));
    final rowStart = source.indexOf("tooltip: 'Acciones de la serie'");
    final rowEnd = source.indexOf('Widget _unilateralRow(', rowStart);
    expect(rowStart, greaterThanOrEqualTo(0));
    expect(rowEnd, greaterThan(rowStart));
    final menu = source.substring(rowStart, rowEnd);
    expect(menu, matches(RegExp(
      r"value: 'delete',\s*child: AppMenuLabel\(icon: Icons.delete_outline, label: 'Eliminar serie', destructive: true\)",
    )));
    expect(menu, matches(RegExp(
      r"if \(outcome == 'delete'\)\s*\{\s*_confirmRemoveSet\(\);",
    )));
    expect(menu, contains('BoxConstraints(minWidth: 44, minHeight: 44)'));
    // Both kinds of set still use the shared action menu.
    expect(source, contains('_outcomeMenu(set.completed)'));
    expect(source, contains('_outcomeMenu(done)'));
    final label = File('lib/core/theme/components/app_menu_label.dart').readAsStringSync();
    expect(label, contains('semanticsLabel: label'));
    expect(label, contains('destructive ? colors.error'));
    expect(source, contains('Future<void> _confirmRemoveSet()'));
    expect(source, contains('onLongPress: _confirmRemoveSet'));
    expect(source, contains('live.exercises[widget.exIndex].instanceId'));
  });
}
