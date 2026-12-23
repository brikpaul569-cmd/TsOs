import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:trasteos_express_frontend/features/maps/data/datasources/maps_remote_datasource.dart';
import 'package:trasteos_express_frontend/features/maps/presentation/cubit/map_cubit.dart';
import 'package:trasteos_express_frontend/features/maps/presentation/widgets/search_bar_widget.dart';

class MockMapsDatasource extends Mock implements MapsRemoteDatasource {}

void main() {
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
      home: BlocProvider(
        create: (_) => MapCubit(mapsDatasource: datasource),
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
      home: BlocProvider(
        create: (_) => MapCubit(mapsDatasource: datasource),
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
