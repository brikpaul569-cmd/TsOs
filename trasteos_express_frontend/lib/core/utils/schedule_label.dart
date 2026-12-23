const _weekdays = ['Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb', 'Dom'];
const _months = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];

/// "22 dic 2026", in the phone's time zone.
String dateLabel(DateTime date) {
  final local = date.toLocal();
  return '${local.day} ${_months[local.month - 1]} ${local.year}';
}

/// "Hoy, 8:00 a. m." or "Vie 26 dic, 8:00 a. m.", in the phone's time zone.
String scheduleLabel(DateTime date, {DateTime? now}) {
  final local = date.toLocal();
  final today = (now ?? DateTime.now()).toLocal();
  // Compared in UTC so that a clock change does not make a day shorter.
  final days = DateTime.utc(local.year, local.month, local.day)
      .difference(DateTime.utc(today.year, today.month, today.day))
      .inDays;
  final day = switch (days) {
    0 => 'Hoy',
    1 => 'Mañana',
    _ => '${_weekdays[local.weekday - 1]} ${local.day} ${_months[local.month - 1]}',
  };
  return '$day, ${timeLabel(date)}';
}

/// "8:00 a. m.", in the phone's time zone.
String timeLabel(DateTime date) {
  final local = date.toLocal();
  final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
  final minute = local.minute.toString().padLeft(2, '0');
  return '$hour:$minute ${local.hour < 12 ? 'a. m.' : 'p. m.'}';
}
