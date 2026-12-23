import 'package:flutter/material.dart';

/// How the client pays the driver. The app does not charge anything.
enum PaymentMethod {
  cash('CASH', 'Efectivo', 'en efectivo', Icons.payments_outlined),
  nequi('NEQUI', 'Nequi', 'por Nequi', Icons.smartphone_outlined),
  daviplata('DAVIPLATA', 'Daviplata', 'por Daviplata', Icons.smartphone_outlined);

  final String value;
  final String label;

  /// Completes "Paga $ 80.000 …".
  final String phrase;
  final IconData icon;

  const PaymentMethod(this.value, this.label, this.phrase, this.icon);

  static PaymentMethod fromString(Object? value) =>
      values.firstWhere((method) => method.value == value, orElse: () => cash);
}
