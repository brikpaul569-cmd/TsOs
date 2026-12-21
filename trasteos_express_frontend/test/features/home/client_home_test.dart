import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:trasteos_express_frontend/core/di/injection_container.dart';
import 'package:trasteos_express_frontend/core/enums/user_role.dart';
import 'package:trasteos_express_frontend/features/auth/domain/entities/user_entity.dart';
import 'package:trasteos_express_frontend/features/auth/domain/usecases/get_cached_user_usecase.dart';
import 'package:trasteos_express_frontend/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:trasteos_express_frontend/features/home/presentation/screens/home_screen.dart';
import 'package:trasteos_express_frontend/features/maps/presentation/widgets/search_bar_widget.dart';
import 'package:trasteos_express_frontend/features/services/data/services_remote_datasource.dart';

class MockDatasource extends Mock implements ServicesRemoteDatasource {}

class MockGetCachedUser extends Mock implements GetCachedUserUseCase {}

const client = UserEntity(
  id: 'c1',
  name: 'Ana Ruiz',
  email: 'e',
  phone: 'p',
  role: UserRole.user,
  isApproved: true,
  isActiveDriver: false,
);

void main() {
  testWidgets('the client can reach the address fields on a small phone', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    FlutterSecureStorage.setMockInitialValues({});
    await initializeDependencies();
    sl.allowReassignment = true;
    final datasource = MockDatasource();
    when(() => datasource.list()).thenAnswer((_) async => []);
    sl.registerSingleton<ServicesRemoteDatasource>(datasource);
    final getCachedUser = MockGetCachedUser();
    when(() => getCachedUser()).thenAnswer((_) async => const Right(client));
    sl.registerSingleton<GetCachedUserUseCase>(getCachedUser);

    await tester.pumpWidget(BlocProvider(
      create: (_) => sl<AuthCubit>(),
      child: const MaterialApp(home: HomeScreen()),
    ));
    // Each animation starts on its own frame.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }

    expect(find.text('Hola, Ana'), findsOneWidget);
    expect(find.byType(MapSearchBar).hitTestable(), findsNWidgets(2));
    await tester.pumpWidget(const SizedBox());
  });
}
