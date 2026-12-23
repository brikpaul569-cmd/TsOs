import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/config/app_theme.dart';
import '../../../places/places_cubit.dart';
import '../cubit/map_cubit.dart';

class MapSearchBar extends StatefulWidget {
  final String hintText;
  final bool isOrigin;
  final Function(Map<String, dynamic>)? onSelected;

  const MapSearchBar({super.key, required this.hintText, this.isOrigin = true, this.onSelected});

  @override
  State<MapSearchBar> createState() => _MapSearchBarState();
}

class _MapSearchBarState extends State<MapSearchBar> {
  final _controller = TextEditingController();
  final _scroll = ScrollController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _controller.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Shows the start of a long address, which tells more than its end.
  void _write(String address) {
    _controller.text = address;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) _scroll.jumpTo(0);
    });
  }

  Future<void> _select(Map<String, dynamic> item) async {
    final chosen = item['description']?.toString() ?? item['mainText']?.toString() ?? '';
    _write(chosen);
    FocusScope.of(context).unfocus();
    final cubit = context.read<MapCubit>();
    final found = await cubit.selectSuggestion(item, isOrigin: widget.isOrigin);
    if (!mounted) return;
    if (found) {
      widget.onSelected?.call(item);
      return;
    }
    // The user has moved on to another address.
    if (_controller.text != chosen) return;
    // Show what is really selected, never an address without coordinates.
    final state = cubit.state;
    _write((widget.isOrigin ? state.originAddress : state.destinationAddress) ?? '');
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('No pudimos ubicar esa dirección. Intenta de nuevo.')),
    );
  }

  Future<void> _selectPlace(Place place) async {
    _write(place.address);
    _focus.unfocus();
    await context.read<MapCubit>().selectPlace(place.location, place.address, isOrigin: widget.isOrigin);
  }

  Future<void> _toggle(Place place) async {
    final messenger = ScaffoldMessenger.of(context);
    final problem = await context.read<PlacesCubit>().toggle(place);
    if (problem != null) messenger.showSnackBar(SnackBar(content: Text(problem)));
  }

  /// The address on screen, once it is known where it is.
  Place? _chosen(MapState state) {
    final location = widget.isOrigin ? state.origin : state.destination;
    final address = widget.isOrigin ? state.originAddress : state.destinationAddress;
    return location != null && address != null && address.isNotEmpty && address == _controller.text
        ? Place(address, location)
        : null;
  }

  Widget? _star(PlacesState places, Place? place) {
    if (place == null || places.saved == null) return null;
    final isSaved = places.isSaved(place);
    return IconButton(
      icon: Icon(isSaved ? Icons.star_rounded : Icons.star_outline_rounded),
      tooltip: isSaved ? 'Quitar de guardadas' : 'Guardar dirección',
      onPressed: () => _toggle(place),
    );
  }

  @override
  Widget build(BuildContext context) {
    final places = context.watch<PlacesCubit>().state;
    final chosen = _chosen(context.watch<MapCubit>().state);
    final offered = _focus.hasFocus && _controller.text.isEmpty ? places.suggestions : const <Place>[];
    return Column(
      children: [
        TextField(
          controller: _controller,
          focusNode: _focus,
          scrollController: _scroll,
          onChanged: (val) {
            context.read<MapCubit>().onSearchTextChanged(val, isOrigin: widget.isOrigin);
            // The offered addresses and the star depend on the text.
            setState(() {});
          },
          decoration: InputDecoration(
            hintText: widget.hintText,
            prefixIcon: Icon(
              widget.isOrigin ? Icons.trip_origin : Icons.location_on,
              color: AppColors.primary,
            ),
            suffixIcon: _star(places, chosen),
          ),
        ),
        if (offered.isNotEmpty)
          Card(
            margin: const EdgeInsets.only(top: 4),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 200),
              child: ListView(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                children: [
                  for (final place in offered)
                    ListTile(
                      leading: Icon(places.isSaved(place) ? Icons.bookmark_outline : Icons.history),
                      title: Text(place.address, maxLines: 1, overflow: TextOverflow.ellipsis),
                      trailing: _star(places, place),
                      onTap: () => _selectPlace(place),
                    ),
                ],
              ),
            ),
          ),
        BlocBuilder<MapCubit, MapState>(
          builder: (context, state) {
            if (state.suggestions.isEmpty || state.suggestionsForOrigin != widget.isOrigin) {
              return const SizedBox.shrink();
            }

            return Card(
              margin: const EdgeInsets.only(top: 4),
              // Bounded: an unbounded list overflows the card once the keyboard opens.
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 200),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: state.suggestions.length,
                  itemBuilder: (context, i) {
                    final item = state.suggestions[i];
                    return ListTile(
                      title: Text(item['mainText'] ?? ''),
                      subtitle: Text(item['description'] ?? '', maxLines: 1),
                      onTap: () => _select(item),
                    );
                  },
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}
