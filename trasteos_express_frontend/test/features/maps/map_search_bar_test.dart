import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:mocktail/mocktail.dart';
import 'package:trasteos_express_frontend/features/maps/data/datasources/maps_remote_datasource.dart';
import 'package:trasteos_express_frontend/features/maps/presentation/cubit/map_cubit.dart';
import 'package:trasteos_express_frontend/features/maps/presentation/widgets/search_bar_widget.dart';
import 'package:trasteos_express_frontend/features/places/places_cubit.dart';

class MockMapsDatasource extends Mock implements MapsRemoteDatasource {}

class MockPlacesDatasource extends Mock implements PlacesRemoteDatasource {}

void main() {
  late MockPlacesDatasource places;

  setUp(() {
    places = MockPlacesDatasource();
    when(() => places.saved()).thenAnswer((_) async => []);
    when(() => places.save(any())).thenAnswer((_) async {});
  });

  testWidgets('offers the kept addresses before typing, and keeps or forgets them', (tester) async {
    final datasource = MockMapsDatasource();
    when(() => places.saved()).thenAnswer((_) async => [const Place('Calle 45, Bogotá', LatLng(4.6, -74))]);
    final map = MapCubit(mapsDatasource: datasource);
    addTearDown(map.close);
    await tester.pumpWidget(MaterialApp(
      home: MultiBlocProvider(
        providers: [
          BlocProvider.value(value: map),
          BlocProvider(create: (_) => PlacesCubit(datasource: places)..load()),
        ],
        child: const Scaffold(body: MapSearchBar(hintText: 'Recogida')),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.byType(ListTile), findsNothing);

    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Calle 45, Bogotá'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Calle 45, Bogotá'), findsOneWidget);
    expect(map.state.origin, const LatLng(4.6, -74));
    expect(map.state.originAddress, 'Calle 45, Bogotá');
    verifyNever(() => datasource.getPlaceDetails(any()));

    await tester.tap(find.byTooltip('Quitar de guardadas'));
    await tester.pumpAndSettle();
    verify(() => places.save([])).called(1);
    expect(find.byTooltip('Guardar dirección'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Otra');
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byTooltip('Guardar dirección'), findsNothing);
    await tester.enterText(find.byType(TextField), '');
    await tester.pump(const Duration(milliseconds: 600));
  });

  testWidgets('suggestions belong to the edited field, which shows the choice', (tester) async {
    final datasource = MockMapsDatasource();
    when(() => datasource.getAutocomplete(any())).thenAnswer((_) async => [
          {'placeId': 'p', 'mainText': 'Calle 100', 'description': 'Calle 100, Bogotá'},
        ]);
    // Whole numbers arrive as int and used to crash the cast.
    when(() => datasource.getPlaceDetails(any())).thenAnswer((_) async => {
          'location': {'lat': 4, 'lng': -74},
        });

    await tester.pumpWidget(MaterialApp(
      home: MultiBlocProvider(
        providers: [
          BlocProvider(create: (_) => MapCubit(mapsDatasource: datasource)),
          BlocProvider(create: (_) => PlacesCubit(datasource: places)..load()),
        ],
        child: const Scaffold(
          body: Column(children: [
            MapSearchBar(hintText: 'Recogida'),
            MapSearchBar(hintText: 'Entrega', isOrigin: false),
          ]),
        ),
      ),
    ));

    await tester.enterText(find.byType(TextField).last, 'Calle');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(find.byType(ListTile), findsOneWidget);

    await tester.tap(find.byType(ListTile));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Calle 100, Bogotá'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // A place that cannot be resolved must not look selected.
    when(() => datasource.getAutocomplete(any())).thenAnswer((_) async => [
          {'placeId': 'x', 'mainText': 'Perdida', 'description': 'Perdida, Bogotá'},
        ]);
    when(() => datasource.getPlaceDetails('x')).thenAnswer((_) async => null);
    await tester.enterText(find.byType(TextField).last, 'Perd');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    await tester.tap(find.byType(ListTile));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Calle 100, Bogotá'), findsOneWidget);
    expect(find.textContaining('No pudimos ubicar'), findsOneWidget);
  });

  testWidgets('a long address shows its start once chosen', (tester) async {
    const address = 'Carrera 7 # 60-10, edificio Los Cerros, Chapinero, Bogotá';
    final datasource = MockMapsDatasource();
    when(() => datasource.getAutocomplete(any())).thenAnswer((_) async => [
          {'placeId': 'p', 'mainText': 'Carrera 7', 'description': address},
        ]);
    when(() => datasource.getPlaceDetails(any())).thenAnswer((_) async => {
          'location': {'lat': 4, 'lng': -74},
        });
    await tester.pumpWidget(MaterialApp(
      home: MultiBlocProvider(
        providers: [
          BlocProvider(create: (_) => MapCubit(mapsDatasource: datasource)),
          BlocProvider(create: (_) => PlacesCubit(datasource: places)..load()),
        ],
        child: const Scaffold(body: Center(child: SizedBox(width: 280, child: MapSearchBar(hintText: 'Entrega')))),
      ),
    ));
    await tester.enterText(find.byType(TextField), address);
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    await tester.tap(find.byType(ListTile));
    await tester.pumpAndSettle();

    final field = find.descendant(of: find.byType(TextField), matching: find.byType(Scrollable));
    final position = tester.state<ScrollableState>(field).position;
    expect(position.maxScrollExtent, greaterThan(0));
    expect(position.pixels, 0);
  });
}
