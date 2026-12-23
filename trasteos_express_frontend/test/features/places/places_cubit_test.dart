import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:mocktail/mocktail.dart';
import 'package:trasteos_express_frontend/features/places/places_cubit.dart';
import 'package:trasteos_express_frontend/features/services/data/trip.dart';

class MockDatasource extends Mock implements PlacesRemoteDatasource {}

void main() {
  const home = Place('Calle 45', LatLng(4.6, -74));
  const office = Place('Carrera 7', LatLng(4.7, -74));
  late MockDatasource datasource;
  late PlacesCubit cubit;

  setUp(() {
    datasource = MockDatasource();
    when(() => datasource.save(any())).thenAnswer((_) async {});
    cubit = PlacesCubit(datasource: datasource);
  });
  tearDown(() => cubit.close());

  Trip trip(String origin, String destination) => Trip.fromJson({
        '_id': 'x',
        'status': 'COMPLETED',
        'origin': {'coordinates': [-74, 4.6]},
        'destination': {'coordinates': [-74, 4.7]},
        'originAddress': origin,
        'destinationAddress': destination,
      });

  test('offers the kept ones first, then the recent ones, without repeating', () async {
    when(() => datasource.saved()).thenAnswer((_) async => [office]);
    await cubit.load();
    cubit.useTrips([trip('Calle 45', 'Carrera 7'), trip('Calle 45', 'Calle 100')]);
    expect(cubit.state.suggestions.map((p) => p.address), ['Carrera 7', 'Calle 45', 'Calle 100']);
  });

  test('saves nothing before knowing what was kept, or it would be lost', () async {
    when(() => datasource.saved()).thenThrow(Exception('offline'));
    await cubit.load();
    await cubit.toggle(home);
    verifyNever(() => datasource.save(any()));
  });

  test('keeps and forgets an address, and goes back if it could not be saved', () async {
    when(() => datasource.saved()).thenAnswer((_) async => [office]);
    await cubit.load();
    expect(await cubit.toggle(home), isNull);
    expect(cubit.state.saved, [home, office]);
    expect(await cubit.toggle(office), isNull);
    expect(cubit.state.saved, [home]);

    when(() => datasource.save(any())).thenThrow(Exception('offline'));
    expect(await cubit.toggle(home), isNotNull);
    expect(cubit.state.saved, [home]);
  });

  test('says when there is no room for more', () async {
    when(() => datasource.saved())
        .thenAnswer((_) async => [for (var i = 0; i < 10; i++) Place('$i', const LatLng(4, -74))]);
    await cubit.load();
    expect(await cubit.toggle(home), contains('10'));
    verifyNever(() => datasource.save(any()));
  });
}
