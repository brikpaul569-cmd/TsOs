import 'package:flutter/material.dart';
import '../../../../core/config/app_theme.dart';
import '../../../../core/widgets/app_button.dart';

class RatingDraft {
  final int stars;
  final List<String> tags;
  final String comment;

  const RatingDraft({required this.stars, required this.tags, required this.comment});
}

/// Asks for a rating of the other side of the trip. Null if they skip it.
Future<RatingDraft?> showRatingSheet(BuildContext context, {required bool isDriver, String? name}) =>
    showModalBottomSheet<RatingDraft>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppColors.surface,
      builder: (_) => _RatingSheet(isDriver: isDriver, name: name),
    );

class _RatingSheet extends StatefulWidget {
  final bool isDriver;
  final String? name;

  const _RatingSheet({required this.isDriver, required this.name});

  @override
  State<_RatingSheet> createState() => _RatingSheetState();
}

class _RatingSheetState extends State<_RatingSheet> {
  static const _aboutDriver = {
    'PUNCTUAL': 'Puntual',
    'CAREFUL': 'Cuidadoso',
    'FRIENDLY': 'Amable',
    'GOOD_VEHICLE': 'Buen vehículo',
  };
  static const _driverProblems = {
    'LATE': 'Llegó tarde',
    'DAMAGED_ITEMS': 'Daños',
    'RUDE': 'Mal trato',
    'EXTRA_CHARGE': 'Cobró de más',
  };
  static const _aboutClient = {
    'EVERYTHING_READY': 'Todo listo',
    'AS_DESCRIBED': 'Como lo describió',
    'FRIENDLY': 'Amable',
    'PUNCTUAL': 'Puntual',
  };
  static const _clientProblems = {
    'NOT_READY': 'No estaba listo',
    'NOT_AS_DESCRIBED': 'Había más cosas',
    'RUDE': 'Mal trato',
    'PAYMENT_PROBLEM': 'Problema con el pago',
  };

  int _stars = 0;
  final Set<String> _tags = {};
  final _comment = TextEditingController();

  bool get _wentWell => _stars >= 4;

  Map<String, String> get _options => switch ((widget.isDriver, _wentWell)) {
        (false, true) => _aboutDriver,
        (false, false) => _driverProblems,
        (true, true) => _aboutClient,
        (true, false) => _clientProblems,
      };

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  void _rate(int stars) => setState(() {
        // Praise and complaints do not mix.
        if ((stars >= 4) != _wentWell) _tags.clear();
        _stars = stars;
      });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final name = widget.name ?? (widget.isDriver ? 'tu cliente' : 'tu conductor');
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg,
        AppSpacing.lg + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('¿Cómo te fue con $name?', textAlign: TextAlign.center, style: text.headlineSmall),
          const SizedBox(height: AppSpacing.xs),
          Text('Solo verá su promedio, no lo que respondas aquí.', textAlign: TextAlign.center, style: text.bodySmall),
          const SizedBox(height: AppSpacing.md),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var star = 1; star <= 5; star++)
                IconButton(
                  iconSize: 40,
                  padding: const EdgeInsets.all(4),
                  tooltip: star == 1 ? '1 estrella' : '$star estrellas',
                  isSelected: star <= _stars,
                  icon: const Icon(Icons.star_outline_rounded, color: AppColors.textTertiary),
                  selectedIcon: const Icon(Icons.star_rounded, color: AppColors.primary),
                  onPressed: () => _rate(star),
                ),
            ],
          ),
          if (_stars > 0) ...[
            const SizedBox(height: AppSpacing.md),
            Text(_wentWell ? '¿Qué estuvo bien?' : '¿Qué falló?', style: text.titleMedium),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              children: [
                for (final MapEntry(key: tag, value: label) in _options.entries)
                  FilterChip(
                    label: Text(label),
                    selected: _tags.contains(tag),
                    showCheckmark: false,
                    selectedColor: AppColors.accent,
                    onSelected: (selected) => setState(() => selected ? _tags.add(tag) : _tags.remove(tag)),
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _comment,
              maxLength: 300,
              minLines: 1,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Comentario (opcional)'),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          AppButton(
            label: 'Enviar calificación',
            onPressed: _stars == 0
                ? null
                : () => Navigator.of(context).pop(
                      RatingDraft(stars: _stars, tags: _tags.toList(), comment: _comment.text.trim()),
                    ),
          ),
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Ahora no')),
        ],
      ),
    );
  }
}
