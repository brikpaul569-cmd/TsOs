import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/presentation/screens/login_screen.dart';
import '../../features/auth/presentation/screens/register_screen.dart';
import '../../features/documents/documents_screen.dart';
import '../../features/home/presentation/screens/home_screen.dart';
import '../../features/maps/presentation/screens/tracking_map_screen.dart';
import '../../features/services/presentation/screens/request_service_screen.dart';
import '../../features/services/presentation/screens/driver_offer_screen.dart';
import '../../features/services/presentation/screens/open_moves_screen.dart';
import '../../features/welcome/welcome_screen.dart';

/// Enrutador declarativo de la aplicación con [GoRouter].
///
/// Define las rutas principales:
/// - `/welcome` → qué hace la app, solo la primera vez
/// - `/login`  → pantalla de inicio de sesión
/// - `/register` → registro de nuevo usuario
/// - `/home`  → pantalla principal post-login
/// - `/tracking/:serviceId` → mapa de seguimiento en vivo
abstract final class AppRouter {
  /// Lets a screen refresh when the user comes back to it.
  static final routeObserver = RouteObserver<ModalRoute<void>>();

  static final GoRouter router = GoRouter(
    observers: [routeObserver],
    initialLocation: '/welcome',
    debugLogDiagnostics: kDebugMode,
    routes: [
      GoRoute(
        path: '/welcome',
        name: 'welcome',
        builder: (context, state) => const WelcomeScreen(),
      ),
      GoRoute(
        path: '/login',
        name: 'login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: '/register',
        name: 'register',
        builder: (context, state) => const RegisterScreen(),
      ),
      GoRoute(
        path: '/home',
        name: 'home',
        builder: (context, state) => const HomeScreen(),
      ),
      GoRoute(
        path: '/tracking/:serviceId',
        name: 'tracking',
        builder: (context, state) {
          final serviceId = state.pathParameters['serviceId']!;
          return TrackingMapScreen(serviceId: serviceId);
        },
      ),
      GoRoute(
        path: '/request-service',
        name: 'requestService',
        builder: (context, state) {
          final args = state.extra as Map<String, dynamic>? ?? {};
          return RequestServiceScreen(
            origin: args['origin'] as LatLng?,
            destination: args['destination'] as LatLng?,
            originAddress: args['originAddress'] as String?,
            destinationAddress: args['destinationAddress'] as String?,
          );
        },
      ),
      GoRoute(
        path: '/open-moves',
        name: 'openMoves',
        builder: (context, state) => const OpenMovesScreen(),
      ),
      GoRoute(
        path: '/documents',
        name: 'documents',
        builder: (context, state) => const DocumentsScreen(),
      ),
      GoRoute(
        path: '/driver-offer',
        name: 'driverOffer',
        builder: (context, state) {
          final offerData = state.extra as Map<String, dynamic>? ?? {};
          return DriverOfferScreen(offerData: offerData);
        },
      ),
    ],
  );
}
