import 'package:intl/intl.dart';

final _cop = NumberFormat.decimalPattern('es_CO');

/// Formats an amount in Colombian pesos, for example `$45.000`.
String formatCop(num? amount) => '\$${_cop.format(amount ?? 0)}';
