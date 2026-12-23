/// "800 m" or "3.2 km".
String distanceLabel(num km) {
  final meters = (km * 10).round() * 100;
  return meters < 1000 ? '${meters < 100 ? 100 : meters} m' : '${km.toStringAsFixed(1)} km';
}

/// "20 min" or "1 h 5 min".
String durationLabel(int minutes) {
  if (minutes < 60) return '$minutes min';
  final rest = minutes % 60;
  return '${minutes ~/ 60} h${rest == 0 ? '' : ' $rest min'}';
}
