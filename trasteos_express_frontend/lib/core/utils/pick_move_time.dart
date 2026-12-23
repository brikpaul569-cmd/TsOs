import 'package:flutter/material.dart';

/// Limits enforced by the backend.
const _minNotice = Duration(hours: 2);
const _maxDaysAhead = 59;

const moveTimeTooSoon = 'Elige una hora con al menos 2 horas de anticipación.';

bool isMoveTimeTooSoon(DateTime time) => time.isBefore(DateTime.now().add(_minNotice));

/// Asks for the date and then the time of a move. Null if the user leaves either.
Future<DateTime?> pickMoveTime(BuildContext context, {DateTime? current}) async {
  final earliest = DateTime.now().add(_minNotice);
  final date = await showDatePicker(
    context: context,
    initialDate: current != null && current.isAfter(earliest) ? current : earliest.add(const Duration(days: 1)),
    firstDate: earliest,
    lastDate: DateTime.now().add(const Duration(days: _maxDaysAhead)),
    helpText: 'Fecha del trasteo',
  );
  if (date == null || !context.mounted) return null;
  final time = await showTimePicker(
    context: context,
    initialTime: current != null ? TimeOfDay.fromDateTime(current) : const TimeOfDay(hour: 8, minute: 0),
    helpText: 'Hora de recogida',
  );
  if (time == null) return null;
  return DateTime(date.year, date.month, date.day, time.hour, time.minute);
}
