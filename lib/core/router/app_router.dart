import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/about/about_screen.dart';
import '../../features/logs/logs_screen.dart';
import '../../features/profiles/groups_screen.dart';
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

final _rootKey = GlobalKey<NavigatorState>();

final appRouter = GoRouter(
  navigatorKey: _rootKey,
  initialLocation: '/',
  routes: [
    GoRoute(
      path: '/',
      builder: (c, s) => _Root(
        child: ProfilesScreen(
          demoConnect: s.uri.queryParameters['demo'] == 'connected',
          demoSheet: s.uri.queryParameters['sheet'],
        ),
      ),
    ),
    GoRoute(path: '/tools', builder: (c, s) => const ToolsScreen()),
    GoRoute(path: '/settings', builder: (c, s) => const SettingsScreen()),
    GoRoute(path: '/groups', builder: (c, s) => const GroupsScreen()),
    GoRoute(path: '/logs', builder: (c, s) => const LogsScreen()),
    GoRoute(path: '/about', builder: (c, s) => const AboutScreen()),
    GoRoute(path: '/subscriptions', builder: (c, s) => const SubscriptionsScreen()),
    GoRoute(
      path: '/profile/new',
      builder: (c, s) => ProfileEditorScreen(
        protocol: s.uri.queryParameters['protocol'] ?? 'vless',
        group: s.uri.queryParameters['group'],
      ),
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

/// Start page: keeps subscriptions fresh for as long as the app is open.
class _Root extends ConsumerStatefulWidget {
  const _Root({required this.child});
  final Widget child;

  @override
  ConsumerState<_Root> createState() => _RootState();
}

class _RootState extends ConsumerState<_Root> {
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

  @override
  Widget build(BuildContext context) => widget.child;
}
