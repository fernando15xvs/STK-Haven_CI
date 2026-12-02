import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

/// One mobile picker family. Bounds and domain rules remain with each caller.
/// The locale override also supports isolated routes and widget harnesses.
class AppDatePicker {
  const AppDatePicker._();
  // Spanish calendar convention: Monday is the first day of the week.
  static const locale = Locale('es', 'ES');

  static Widget _localized(BuildContext context, Widget? child) => Localizations.override(
    context: context, locale: locale, delegates: GlobalMaterialLocalizations.delegates, child: child);

  static DateTime _date(DateTime value) => DateUtils.dateOnly(value);
  static DateTime _bounded(DateTime value, DateTime first, DateTime last) {
    final day = _date(value);
    return day.isBefore(first) ? first : day.isAfter(last) ? last : day;
  }
  static Future<DateTime?> show({required BuildContext context,
    required DateTime firstDate, required DateTime lastDate,
    required DateTime initialDate, String? helpText}) {
    final first = _date(firstDate), last = _date(lastDate);
    return showDatePicker(context: context, firstDate: first, lastDate: last,
      initialDate: _bounded(initialDate, first, last), locale: locale,
      builder: _localized,
      helpText: helpText, cancelText: 'Cancelar', confirmText: 'Aceptar');
  }
}

class AppDateRangePicker {
  const AppDateRangePicker._();
  static Future<DateTimeRange?> show({required BuildContext context,
    required DateTime firstDate, required DateTime lastDate,
    DateTimeRange? initialDateRange}) {
    final first = AppDatePicker._date(firstDate), last = AppDatePicker._date(lastDate);
    final initial = initialDateRange == null ? null : DateTimeRange(
      start: AppDatePicker._bounded(initialDateRange.start, first, last),
      end: AppDatePicker._bounded(initialDateRange.end, first, last));
    return showDateRangePicker(context: context, firstDate: first, lastDate: last,
      initialDateRange: initial, locale: AppDatePicker.locale, builder: AppDatePicker._localized,
      cancelText: 'Cancelar', confirmText: 'Aceptar', saveText: 'Guardar');
  }
}

class AppTimePicker {
  const AppTimePicker._();
  static Future<TimeOfDay?> show({required BuildContext context, required TimeOfDay initialTime}) =>
    showTimePicker(context: context, initialTime: initialTime,
      cancelText: 'Cancelar', confirmText: 'Aceptar',
      builder: (context, child) => Localizations.override(context: context,
        locale: const Locale('es','PE'), delegates: GlobalMaterialLocalizations.delegates, child: child));
}
