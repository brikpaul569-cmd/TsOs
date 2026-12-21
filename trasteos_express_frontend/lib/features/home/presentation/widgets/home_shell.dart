import 'package:flutter/material.dart';
import '../../../../core/config/app_theme.dart';
import '../../../auth/domain/entities/user_entity.dart';
import 'profile_tab.dart';
import 'trips_tab.dart';

/// Main sections behind the bottom bar. [home] stays alive while another tab is open:
/// it holds the map and the driver's live session.
class HomeShell extends StatefulWidget {
  final UserEntity user;
  final Widget home;

  const HomeShell({super.key, required this.user, required this.home});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _tab = 0);
      },
      child: Scaffold(
        // The inner screens make room for the keyboard themselves.
        resizeToAvoidBottomInset: false,
        body: IndexedStack(
          index: _tab,
          children: [
            widget.home,
            // Built on each visit, so they always load fresh data.
            _tab == 1 ? const TripsTab() : const SizedBox.shrink(),
            _tab == 2 ? ProfileTab(user: widget.user) : const SizedBox.shrink(),
          ],
        ),
        bottomNavigationBar: keyboardOpen
            ? null
            : SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppSpacing.radiusFull),
                    child: MediaQuery.removePadding(
                      context: context,
                      removeBottom: true,
                      child: NavigationBar(
                        selectedIndex: _tab,
                        onDestinationSelected: (tab) => setState(() => _tab = tab),
                        destinations: const [
                          NavigationDestination(
                            icon: Icon(Icons.home_outlined),
                            selectedIcon: Icon(Icons.home_rounded),
                            label: 'Inicio',
                          ),
                          NavigationDestination(
                            icon: Icon(Icons.local_shipping_outlined),
                            selectedIcon: Icon(Icons.local_shipping),
                            label: 'Viajes',
                          ),
                          NavigationDestination(
                            icon: Icon(Icons.person_outline),
                            selectedIcon: Icon(Icons.person),
                            label: 'Perfil',
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
