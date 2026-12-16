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
    (Icons.shield_outlined, 'Bağlan'),
    (Icons.public_rounded, 'Profiller'),
    (Icons.grid_view_rounded, 'Araçlar'),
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
        minimum: const EdgeInsets.only(bottom: 10),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(NkRadius.pill),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
              child: Container(
                height: 66,
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(NkRadius.pill),
                  color: const Color(0xD9141519),
                  border: Border.all(color: const Color(0x1FFFFFFF)),
                ),
                child: LayoutBuilder(builder: (context, box) {
                  final w = box.maxWidth / _tabs.length;
                  return Stack(children: [
                    AnimatedPositioned(
                      duration: NkMotion.normal,
                      curve: Curves.easeOutBack,
                      left: w * shell.currentIndex,
                      top: 0,
                      bottom: 0,
                      width: w,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: NkColors.accent,
                          borderRadius: BorderRadius.circular(NkRadius.pill),
                        ),
                      ),
                    ),
                    Row(children: [
                      for (var i = 0; i < _tabs.length; i++)
                        Expanded(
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
                    ]),
                  ]);
                }),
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
    final c = selected ? NkColors.onAccent : NkColors.text2;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          AnimatedScale(
            scale: selected ? 1.06 : 1,
            duration: NkMotion.fast,
            child: Icon(icon, size: 22, color: c),
          ),
          const SizedBox(height: 2),
          Text(label,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.fade,
              style: TextStyle(
                  fontFamily: NkText.family,
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: c)),
        ]),
      ),
    );
  }
}
