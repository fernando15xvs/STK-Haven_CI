import 'package:core/domain/models/user_experience_profile.dart';

String dailyActivityLabel(DailyActivityLevel level) => switch (level) {
  DailyActivityLevel.mostlySeated => 'Mayormente sentado',
  DailyActivityLevel.light => 'Ligeramente activo',
  DailyActivityLevel.moderate => 'Moderadamente activo',
  DailyActivityLevel.high => 'Muy activo',
  DailyActivityLevel.physicalWork => 'Trabajo físico exigente',
};

String dailyActivityDescription(DailyActivityLevel level) => switch (level) {
  DailyActivityLevel.mostlySeated => 'Estudio, oficina o poco movimiento.',
  DailyActivityLevel.light => 'Camino ocasionalmente durante el día.',
  DailyActivityLevel.moderate => 'Camino y me muevo con frecuencia.',
  DailyActivityLevel.high => 'Paso gran parte del día en movimiento.',
  DailyActivityLevel.physicalWork => 'Trabajo físico o movimiento prolongado.',
};
