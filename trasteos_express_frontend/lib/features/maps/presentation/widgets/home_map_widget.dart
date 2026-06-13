import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../../../core/config/app_constants.dart';
import '../cubit/map_cubit.dart';

class HomeMapWidget extends StatefulWidget {
  const HomeMapWidget({super.key});

  @override
  State<HomeMapWidget> createState() => _HomeMapWidgetState();
}

class _HomeMapWidgetState extends State<HomeMapWidget> {
  MapCubit? _mapCubit;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _mapCubit ??= context.read<MapCubit>();
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<MapCubit, MapState>(
      builder: (context, state) {
        return GoogleMap(
          initialCameraPosition: const CameraPosition(
            target: LatLng(AppConstants.bogotaLat, AppConstants.bogotaLng),
            zoom: AppConstants.defaultZoom,
          ),
          markers: state.markers,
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
