import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'core/di/injection_container.dart' as di;
import 'core/config/app_router.dart';
import 'core/config/app_theme.dart';
import 'core/observers/app_bloc_observer.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // ── Orientación: solo portrait ──
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  // ── Estilo de la barra de estado ──
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      systemNavigationBarColor: Colors.white,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );

  // ── Inyección de dependencias ──
  await di.initializeDependencies();

  // ── Observer global de BLoC (debug) ──
  Bloc.observer = AppBlocObserver();

  runApp(const TrasteoExpressApp());
}

/// Raíz de la aplicación Trasteos Express.
///
/// Configura [MaterialApp.router] con go_router para navegación
/// declarativa y el tema hiper-premium de la marca.
class TrasteoExpressApp extends StatelessWidget {
  const TrasteoExpressApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'Trasteos Express',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      // Date and time pickers, among others, come from Flutter in the phone's language.
      locale: const Locale('es', 'CO'),
      supportedLocales: const [Locale('es', 'CO')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: AppRouter.router,
    );
  }
}
