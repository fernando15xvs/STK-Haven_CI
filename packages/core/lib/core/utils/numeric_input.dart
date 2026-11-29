/// Pure numeric input syntax shared by editors. A missing/invalid value
/// is never converted into zero. Domain ranges remain with each feature.
abstract final class NumericInput {
  static final _integer = RegExp(r'^[0-9]+$');
  static final _decimal = RegExp(r'^(?:[0-9]+(?:[.,][0-9]*)?|[.,][0-9]+)$');
  static final _decimalDraft = RegExp(r'^[0-9]*(?:[.,][0-9]*)?$');

  static bool acceptsDraft(String text, {bool integer = false}) =>
      text.isEmpty || (integer ? _integer.hasMatch(text) : _decimalDraft.hasMatch(text));

  static int? parseInteger(String text) {
    final value = text.trim();
    return _integer.hasMatch(value) ? int.tryParse(value) : null;
  }

  static double? parseDecimal(String text) {
    final value = text.trim();
    if (!_decimal.hasMatch(value)) return null;
    final parsed = double.tryParse(value.replaceAll(',', '.'));
    return parsed != null && parsed.isFinite ? parsed : null;
  }
}
