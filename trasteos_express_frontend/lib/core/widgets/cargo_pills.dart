import 'package:flutter/material.dart';
import '../config/app_theme.dart';
import '../enums/payment_method.dart';
import '../utils/cargo_label.dart';
import '../utils/distance_label.dart';
import '../utils/vehicle_label.dart';
import 'app_badge.dart';

/// How much driving a move takes. Shows only what is known.
class DistancePills extends StatelessWidget {
  /// From the driver to the pickup, in a straight line.
  final num? pickupMeters;
  final num? km;
  final num? minutes;

  const DistancePills({super.key, this.pickupMeters, this.km, this.minutes});

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        children: [
          if (pickupMeters != null)
            AppPill(icon: Icons.near_me_outlined, label: 'Recogida a ${distanceLabel(pickupMeters! / 1000)}'),
          if (km != null)
            AppPill(
              icon: Icons.route_outlined,
              label: ['Recorrido ${distanceLabel(km!)}', if (minutes != null) durationLabel(minutes!.round())].join(' · '),
            ),
        ],
      );
}

/// What a driver needs to know before taking a move. [cargo] is the backend's inventory summary.
class CargoPills extends StatelessWidget {
  final Object? vehicleType;
  final Object? helpersCount;
  final Object? paymentMethod;
  final Map<dynamic, dynamic> cargo;

  const CargoPills({
    super.key,
    required this.vehicleType,
    required this.helpersCount,
    required this.paymentMethod,
    required this.cargo,
  });

  @override
  Widget build(BuildContext context) {
    final pickupFloor = floorLabel(cargo['floorOrigin'], cargo['elevatorOrigin']);
    final payment = PaymentMethod.fromString(paymentMethod);
    final deliveryFloor = floorLabel(cargo['floorDestination'], cargo['elevatorDestination']);
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        AppPill(icon: payment.icon, label: 'Paga ${payment.phrase}'),
        AppPill(icon: Icons.local_shipping_outlined, label: vehicleLabel(vehicleType)),
        AppPill(
          icon: Icons.people_outline,
          label: switch (helpersCount) {
            null || 0 => 'Sin ayudantes',
            1 => '1 ayudante',
            _ => '$helpersCount ayudantes',
          },
        ),
        if (pickupFloor != null)
          AppPill(icon: Icons.stairs_outlined, label: 'Recogida: ${pickupFloor.toLowerCase()}'),
        if (deliveryFloor != null)
          AppPill(icon: Icons.stairs_outlined, label: 'Entrega: ${deliveryFloor.toLowerCase()}'),
        for (final item in largeItemLabels(cargo['largeItems'])) AppPill(icon: Icons.chair_outlined, label: item),
        if (cargo['hasFragileItems'] == true)
          const AppPill(icon: Icons.wine_bar_outlined, label: 'Objetos frágiles'),
      ],
    );
  }
}
