import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:trasteos_express_frontend/features/maps/presentation/route_line.dart';

void main() {
  test("decodes the example of Google's polyline documentation", () {
    expect(decodePolyline('_p~iF~ps|U_ulLnnqC_mqNvxq`@'), const [
      LatLng(38.5, -120.2),
      LatLng(40.7, -120.95),
      LatLng(43.252, -126.453),
    ]);
  });
}
