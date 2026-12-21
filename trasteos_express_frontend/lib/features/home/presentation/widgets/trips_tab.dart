import 'package:flutter/material.dart';
import '../../../../core/config/app_theme.dart';
import '../../../services/presentation/widgets/trips_section.dart';

class TripsTab extends StatelessWidget {
  const TripsTab({super.key});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Viajes', style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: AppSpacing.md),
            const TripsSection(showHistory: true),
          ],
        ),
      ),
    );
  }
}
