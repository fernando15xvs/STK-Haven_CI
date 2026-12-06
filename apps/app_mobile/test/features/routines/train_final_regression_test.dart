// The Mobile workflow explicitly runs test/features/routines on every push.
// Register the existing suites here as well so coverage outside that path
// cannot silently be omitted by the main gate.
import 'package:flutter_test/flutter_test.dart';
import '../../migrated_core/features/programs/presentation/training_programs_reporting_layout_test.dart' as programs;
import '../tools/training_tools_navigation_contract_test.dart' as tools;

void main() {
  group('Entrenar program management regression', programs.main);
  group('Entrenar contextual tools regression', tools.main);
}
