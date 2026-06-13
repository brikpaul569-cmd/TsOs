import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../cubit/map_cubit.dart';

class MapSearchBar extends StatelessWidget {
  final String hintText;
  final bool isOrigin;
  final Function(Map<String, dynamic>)? onSelected;

  const MapSearchBar({super.key, required this.hintText, this.isOrigin = true, this.onSelected});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Card(
          elevation: 4,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          child: TextField(
            onChanged: (val) => context.read<MapCubit>().onSearchTextChanged(val),
            decoration: InputDecoration(
              hintText: hintText,
              prefixIcon: const Icon(Icons.location_on, color: Colors.redAccent),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(vertical: 15),
            ),
          ),
        ),
        BlocBuilder<MapCubit, MapState>(
          builder: (context, state) {
            if (state.suggestions.isEmpty) return const SizedBox.shrink();
            
            return Container(
              margin: const EdgeInsets.only(top: 4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 8)],
              ),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: state.suggestions.length,
                itemBuilder: (context, i) {
                  final item = state.suggestions[i];
                  return ListTile(
                    title: Text(item['mainText'] ?? ''),
                    subtitle: Text(item['description'] ?? '', maxLines: 1),
                    onTap: () {
                      context.read<MapCubit>().selectSuggestion(item, isOrigin: isOrigin);
                      if (onSelected != null) onSelected!(item);
                    },
                  );
                },
              ),
            );
          },
        ),
      ],
    );
  }
}