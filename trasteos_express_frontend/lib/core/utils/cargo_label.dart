/// "Piso 3 sin ascensor", or null at street level, where there is nothing to climb.
String? floorLabel(Object? floor, Object? hasElevator) =>
    floor is num && floor > 1 ? 'Piso ${floor.toInt()} ${hasElevator == true ? 'con' : 'sin'} ascensor' : null;

/// "Nevera", "Cama × 2" from the items as the backend sends them.
List<String> largeItemLabels(Object? items) => [
      if (items is List)
        for (final item in items)
          if (item is Map && item['type'] != null)
            (item['quantity'] as num? ?? 1) > 1 ? '${item['type']} × ${item['quantity']}' : '${item['type']}',
    ];
