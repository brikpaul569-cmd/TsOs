import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../../../core/config/app_constants.dart';
import '../cubit/map_cubit.dart';
import '../map_pins.dart';
import '../map_style.dart';

class HomeMapWidget extends StatefulWidget {
  const HomeMapWidget({super.key});

  @override
  State<HomeMapWidget> createState() => _HomeMapWidgetState();
}

class _HomeMapWidgetState extends State<HomeMapWidget> {
  MapCubit? _mapCubit;
  Map<String, BitmapDescriptor> _pins = const {};

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_mapCubit != null) return;
    _mapCubit = context.read<MapCubit>();
    loadMapPins(MediaQuery.devicePixelRatioOf(context)).then((pins) {
      if (mounted) setState(() => _pins = pins);
    });
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<MapCubit, MapState>(
      builder: (context, state) {
        return GoogleMap(
          style: mapStyle,
          initialCameraPosition: const CameraPosition(
            target: LatLng(AppConstants.bogotaLat, AppConstants.bogotaLng),
            zoom: AppConstants.defaultZoom,
          ),
          markers: withPins(state.markers, _pins),
          polylines: state.polylines,
          myLocationButtonEnabled: false,
          zoomControlsEnabled: false,
          compassEnabled: false,
          mapToolbarEnabled: false,
          onMapCreated: (controller) {
            context.read<MapCubit>().attachMapController(controller);
          },
        );
      },
    );
  }

  @override
  void dispose() {
    _mapCubit?.detachMapController();
    super.dispose();
  }
}
