import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/about/about_screen.dart';
import '../../features/home/home_screen.dart';
import '../../features/logs/logs_screen.dart';
import '../../features/profiles/profile_editor_screen.dart';
import '../../features/profiles/profiles_screen.dart';
import '../../features/profiles/qr_scan_screen.dart';
import '../../features/profiles/subscriptions_screen.dart';
import '../../features/settings/settings_detail_screens.dart';
import '../../features/settings/settings_screen.dart';
import '../../features/tools/diagnostic_tools.dart';
import '../../features/tools/network_tools.dart';
import '../../features/tools/tools_screen.dart';
import '../demo.dart';
import '../providers/settings_provider.dart';
import '../providers/subscription_provider.dart';
import '../services/vpn_channel.dart';
import '../theme/app_theme.dart';

final _rootKey = GlobalKey<NavigatorState>();

final appRouter = GoRouter(
  navigatorKey: _rootKey,
  initialLocation: '/',
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => _MainShell(shell: shell),
      branches: [
        StatefulShellBranch(routes: [
          GoRoute(
            path: '/',
            builder: (c, s) => HomeScreen(
              demoConnect: s.uri.queryParameters['demo'] == 'connected',
              demoSheet: s.uri.queryParameters['sheet'],
            ),
          ),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(
            path: '/profiles',
            builder: (c, s) => ProfilesScreen(demoSheet: s.uri.queryParameters['sheet']),
          ),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(path: '/tools', builder: (c, s) => const ToolsScreen()),
        ]),
        StatefulShellBranch(routes: [
          GoRoute(path: '/settings', builder: (c, s) => const SettingsScreen()),
        ]),
      ],
    ),
    GoRoute(path: '/logs', builder: (c, s) => const LogsScreen()),
    GoRoute(path: '/about', builder: (c, s) => const AboutScreen()),
    GoRoute(path: '/subscriptions', builder: (c, s) => const SubscriptionsScreen()),
    GoRoute(
      path: '/profile/new',
      builder: (c, s) => ProfileEditorScreen(protocol: s.uri.queryParameters['protocol'] ?? 'vless'),
    ),
    GoRoute(
      path: '/profile/:id',
      builder: (c, s) => ProfileEditorScreen(configId: s.pathParameters['id']),
    ),
    GoRoute(path: '/tools/host-checker', builder: (c, s) => const HostCheckerScreen()),
    GoRoute(path: '/tools/tcp-ping', builder: (c, s) => const TcpPingScreen()),
    GoRoute(path: '/tools/dns', builder: (c, s) => const DnsLookupScreen()),
    GoRoute(path: '/tools/ip-info', builder: (c, s) => const IpInfoScreen()),
    GoRoute(path: '/tools/speed', builder: (c, s) => const SpeedTestScreen()),
    GoRoute(path: '/tools/payload', builder: (c, s) => const PayloadGeneratorScreen()),
    GoRoute(path: '/tools/ip-hunter', builder: (c, s) => const IpHunterScreen()),
    GoRoute(path: '/tools/hotspot', builder: (c, s) => const HotspotScreen()),
    GoRoute(path: '/tools/hwid', builder: (c, s) => const HwidScreen()),
    GoRoute(path: '/settings/apps', builder: (c, s) => const AppFilterScreen()),
    GoRoute(path: '/settings/rules', builder: (c, s) => const RoutingRulesScreen()),
    GoRoute(path: '/settings/dns', builder: (c, s) => const DnsSettingsScreen()),
    GoRoute(path: '/settings/fragment', builder: (c, s) => const FragmentSettingsScreen()),
    GoRoute(path: '/settings/geo', builder: (c, s) => const GeoDataScreen()),
    GoRoute(path: '/scan', builder: (c, s) => const QrScanScreen()),
  ],
);

class _MainShell extends ConsumerStatefulWidget {
  const _MainShell({required this.shell});
  final StatefulNavigationShell shell;

  @override
  ConsumerState<_MainShell> createState() => _MainShellState();
}

class _MainShellState extends ConsumerState<_MainShell> {
  Timer? _timer;
  Timer? _first;

  @override
  void initState() {
    super.initState();
    VpnChannel.setNativePrefs({'connectOnBoot': ref.read(settingsProvider).connectOnBoot}).catchError((_) {});
    _first = Timer(const Duration(seconds: 4), _autoUpdate);
    _timer = Timer.periodic(const Duration(minutes: 30), (_) => _autoUpdate());
  }

  /// Refreshes subscriptions older than the configured interval.
  Future<void> _autoUpdate() async {
    if (kShots || !mounted) return;
    final hours = ref.read(settingsProvider).subAutoUpdateHours;
    if (hours <= 0) return;
    final n = ref.read(subscriptionProvider.notifier);
    for (final s in [...ref.read(subscriptionProvider)]) {
      final age = s.updatedAt == null ? null : DateTime.now().difference(s.updatedAt!);
      if (age == null || age.inHours >= hours) await n.refresh(s.id);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _first?.cancel();
    super.dispose();
  }

  StatefulNavigationShell get shell => widget.shell;

  static const _tabs = [
    (Icons.shield_outlined, Icons.shield_rounded, 'Bağlan'),
    (Icons.public_outlined, Icons.public_rounded, 'Profiller'),
    (Icons.grid_view_outlined, Icons.grid_view_rounded, 'Araçlar'),
    (Icons.tune_outlined, Icons.tune_rounded, 'Ayarlar'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: NkColors.bg,
      body: shell,
      bottomNavigationBar: DecoratedBox(
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: NkColors.divider))),
        child: NavigationBar(
          selectedIndex: shell.currentIndex,
          animationDuration: NkMotion.normal,
          onDestinationSelected: (i) {
            HapticFeedback.selectionClick();
            shell.goBranch(i, initialLocation: i == shell.currentIndex);
          },
          destinations: [
            for (final t in _tabs) NavigationDestination(icon: Icon(t.$1), selectedIcon: Icon(t.$2), label: t.$3),
          ],
        ),
      ),
    );
  }
}
