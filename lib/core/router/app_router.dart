import 'dart:async';
import 'dart:ui' show ImageFilter;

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
    GoRoute(path: '/tools/http-ping', builder: (c, s) => const HttpPingScreen()),
    GoRoute(path: '/tools/port-scan', builder: (c, s) => const PortScanScreen()),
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
    (Icons.power_settings_new_rounded, 'Bağlan'),
    (Icons.dns_rounded, 'Profiller'),
    (Icons.handyman_rounded, 'Araçlar'),
    (Icons.tune_rounded, 'Ayarlar'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: NkColors.bg,
      extendBody: true,
      body: shell,
      bottomNavigationBar: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 12),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(NkRadius.xl),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
              child: Container(
                height: 68,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(NkRadius.xl),
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xCC1A1B20), Color(0xE60E0F12)],
                  ),
                  border: Border.all(color: NkColors.border),
                ),
                child: Row(
                  children: [
                    for (var i = 0; i < _tabs.length; i++)
                      Expanded(
                        flex: shell.currentIndex == i ? 12 : 7,
                        child: _NavItem(
                          icon: _tabs[i].$1,
                          label: _tabs[i].$2,
                          selected: shell.currentIndex == i,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            shell.goBranch(i, initialLocation: i == shell.currentIndex);
                          },
                        ),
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

class _NavItem extends StatelessWidget {
  const _NavItem({required this.icon, required this.label, required this.selected, required this.onTap});
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Center(
        child: AnimatedContainer(
          duration: NkMotion.normal,
          curve: NkMotion.curve,
          // fixed heights: the child swaps instantly while size animates, so
          // both layouts must fit every in-between frame without overflow
          height: selected ? 42 : 52,
          alignment: Alignment.center,
          padding: EdgeInsets.symmetric(horizontal: selected ? 12 : 2),
          decoration: BoxDecoration(
            gradient: selected ? NkColors.accentGradient : null,
            borderRadius: BorderRadius.circular(18),
            boxShadow: selected ? NkShadow.glow(NkColors.accent, .35, 18) : null,
          ),
          child: selected
              ? Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(icon, size: 19, color: NkColors.onAccent),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(label,
                        maxLines: 1,
                        overflow: TextOverflow.fade,
                        softWrap: false,
                        style: const TextStyle(
                            fontFamily: NkText.family, fontSize: 12.5, fontWeight: FontWeight.w800, color: NkColors.onAccent)),
                  ),
                ])
              : Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(icon, size: 22, color: NkColors.text3),
                  const SizedBox(height: 3),
                  Text(label,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.fade,
                      style: const TextStyle(
                          fontFamily: NkText.family, fontSize: 11, fontWeight: FontWeight.w600, color: NkColors.text3)),
                ]),
        ),
      ),
    );
  }
}
