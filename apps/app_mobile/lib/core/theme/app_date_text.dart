/// Spanish display dates for every mobile route, independent of inherited
/// locale in dialogs and test harnesses. Dates are not parsed or persisted here.
abstract final class AppDateText {
  static const months=['enero','febrero','marzo','abril','mayo','junio','julio','agosto','septiembre','octubre','noviembre','diciembre'];
  static const shortMonths=['ene','feb','mar','abr','may','jun','jul','ago','sept','oct','nov','dic'];
  static const weekdays=['lunes','martes','miércoles','jueves','viernes','sábado','domingo'];
  /// Wall-clock minutes; 1440 is the end of a full-day window.
  static String clock(int minute)=>'${(minute~/60).toString().padLeft(2,'0')}:${(minute%60).toString().padLeft(2,'0')}';
  static String monthYear(DateTime value){
    final d=value.toLocal();
    return '${months[d.month-1]} ${d.year}';
  }
  static String medium(DateTime value){
    final d=value.toLocal();
    return '${weekdays[d.weekday-1]}, ${d.day} ${shortMonths[d.month-1]}';
  }
  static String full(DateTime value){
    final d=value.toLocal();
    return '${weekdays[d.weekday-1]}, ${d.day} de ${months[d.month-1]} de ${d.year}';
  }
  static String short(DateTime value){
    final d=value.toLocal();
    return '${d.day} ${shortMonths[d.month-1]}';
  }
}
