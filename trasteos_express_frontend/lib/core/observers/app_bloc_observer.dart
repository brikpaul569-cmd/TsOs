import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/foundation.dart';

/// Observer global que loguea transiciones y errores de todos los Cubits/Blocs.
///
/// Solo imprime en modo debug para no contaminar producción.
class AppBlocObserver extends BlocObserver {
  @override
  void onTransition(Bloc bloc, Transition transition) {
    super.onTransition(bloc, transition);
    if (kDebugMode) {
      debugPrint(
        '[Bloc] ${bloc.runtimeType} | '
        '${transition.currentState.runtimeType} → ${transition.nextState.runtimeType}',
      );
    }
  }

  @override
  void onError(BlocBase bloc, Object error, StackTrace stackTrace) {
    super.onError(bloc, error, stackTrace);
    if (kDebugMode) {
      debugPrint('[Bloc Error] ${bloc.runtimeType}: $error');
      debugPrint(stackTrace.toString());
    }
  }

  @override
  void onChange(BlocBase bloc, Change change) {
    super.onChange(bloc, change);
    if (kDebugMode) {
      debugPrint(
        '[Cubit] ${bloc.runtimeType} | '
        '${change.currentState.runtimeType} → ${change.nextState.runtimeType}',
      );
    }
  }
}
