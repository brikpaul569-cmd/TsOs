import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_error.dart';
import '../services/data/trip.dart';

/// Two are the same place when their address is.
class Place extends Equatable {
  final String address;
  final LatLng location;

  const Place(this.address, this.location);

  @override
  List<Object?> get props => [address];
}

class PlacesRemoteDatasource {
  final ApiClient apiClient;

  PlacesRemoteDatasource({required this.apiClient});

  Future<List<Place>> saved() async {
    final response = await apiClient.dio.get('/account/places');
    return [
      for (final json in response.data as List)
        Place(
          json['address'] as String,
          LatLng((json['latitude'] as num).toDouble(), (json['longitude'] as num).toDouble()),
        ),
    ];
  }

  Future<void> save(List<Place> places) => apiClient.dio.put('/account/places', data: {
        'places': [
          for (final Place(:address, :location) in places)
            {'address': address, 'latitude': location.latitude, 'longitude': location.longitude},
        ],
      });
}

class PlacesState extends Equatable {
  /// Null until they load. Saving replaces them all, so nothing is saved before that.
  final List<Place>? saved;
  final List<Place> recent;

  const PlacesState({this.saved, this.recent = const []});

  /// What to offer before typing anything.
  List<Place> get suggestions => {...?saved, ...recent}.toList();

  bool isSaved(Place place) => saved?.contains(place) ?? false;

  @override
  List<Object?> get props => [saved, recent];
}

/// Addresses a client chose to keep, and the ones of their latest moves.
class PlacesCubit extends Cubit<PlacesState> {
  /// Mirrors the backend.
  static const _maxSaved = 10;
  static const _maxRecent = 5;

  final PlacesRemoteDatasource datasource;
  bool _isSaving = false;

  PlacesCubit({required this.datasource}) : super(const PlacesState());

  Future<void> load() async {
    try {
      final saved = await datasource.saved();
      if (!isClosed) emit(PlacesState(saved: saved, recent: state.recent));
    } catch (_) {
      // Addresses can still be typed.
    }
  }

  void useTrips(List<Trip> trips) {
    final recent = {
      for (final trip in trips) ...[
        if (trip.originAddress.isNotEmpty) Place(trip.originAddress, trip.origin),
        if (trip.destinationAddress.isNotEmpty) Place(trip.destinationAddress, trip.destination),
      ],
    };
    emit(PlacesState(saved: state.saved, recent: recent.take(_maxRecent).toList()));
    if (state.saved == null) load();
  }

  /// Keeps it, or forgets it if it was kept. Returns what went wrong, if anything.
  Future<String?> toggle(Place place) async {
    final before = state.saved;
    if (before == null || _isSaving) return null;
    final isSaved = before.contains(place);
    if (!isSaved && before.length >= _maxSaved) return 'Puedes guardar hasta $_maxSaved direcciones.';
    final after = isSaved ? before.where((other) => other != place).toList() : [place, ...before];
    _isSaving = true;
    emit(PlacesState(saved: after, recent: state.recent));
    try {
      await datasource.save(after);
      return null;
    } catch (e) {
      if (!isClosed) emit(PlacesState(saved: before, recent: state.recent));
      return apiErrorMessage(e);
    } finally {
      _isSaving = false;
    }
  }
}
