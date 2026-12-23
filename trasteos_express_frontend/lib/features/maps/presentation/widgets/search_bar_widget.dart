import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/config/app_theme.dart';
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

  @override
  void dispose() {
    _controller.dispose();
    _scroll.dispose();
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

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        TextField(
          controller: _controller,
          scrollController: _scroll,
          onChanged: (val) =>
              context.read<MapCubit>().onSearchTextChanged(val, isOrigin: widget.isOrigin),
          decoration: InputDecoration(
            hintText: widget.hintText,
            prefixIcon: Icon(
              widget.isOrigin ? Icons.trip_origin : Icons.location_on,
              color: AppColors.primary,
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
