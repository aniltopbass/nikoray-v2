import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';

class MainShell extends StatelessWidget {
  final Widget child;
  const MainShell({super.key, required this.child});

  static const _tabs = [
    (icon: Icons.home_rounded, label: 'Anasayfa', path: '/'),
    (icon: Icons.wifi_tethering_rounded, label: 'Protokol', path: '/protocols'),
    (icon: Icons.code_rounded, label: 'Payload', path: '/payload'),
    (icon: Icons.dns_rounded, label: 'DNS', path: '/dns'),
    (icon: Icons.folder_rounded, label: 'Config', path: '/config'),
    (icon: Icons.terminal_rounded, label: 'Loglar', path: '/logs'),
    (icon: Icons.settings_rounded, label: 'Ayarlar', path: '/settings'),
  ];

  int _selectedIndex(BuildContext context) {
    final loc = GoRouterState.of(context).matchedLocation;
    final idx = _tabs.indexWhere((t) => t.path == loc);
    return idx < 0 ? 0 : idx;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: child,
      bottomNavigationBar: NavigationBar(
        backgroundColor: AppColors.surface,
        indicatorColor: AppColors.primary.withAlpha(38),
        selectedIndex: _selectedIndex(context),
        onDestinationSelected: (i) => context.go(_tabs[i].path),
        labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
        destinations: _tabs.map((t) => NavigationDestination(
          icon: Icon(t.icon, color: AppColors.textHint),
          selectedIcon: Icon(t.icon, color: AppColors.primary),
          label: t.label,
        )).toList(),
      ),
    );
  }
}
