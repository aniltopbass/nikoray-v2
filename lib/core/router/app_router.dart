import 'package:go_router/go_router.dart';
import '../../features/dashboard/dashboard_screen.dart';
import '../../features/protocols/protocols_screen.dart';
import '../../features/payload/payload_screen.dart';
import '../../features/dns/dns_screen.dart';
import '../../features/config/config_screen.dart';
import '../../features/logs/logs_screen.dart';
import '../../features/settings/settings_screen.dart';
import '../../features/tools/tools_screen.dart';
import '../../features/about/about_screen.dart';
import '../../features/proxified/proxified_screen.dart';
import '../../features/response_checker/response_checker_screen.dart';
import '../../features/ip_hunter/ip_hunter_screen.dart';
import '../../shared/widgets/main_shell.dart';

final appRouter = GoRouter(
  initialLocation: '/',
  routes: [
    ShellRoute(
      builder: (context, state, child) => MainShell(child: child),
      routes: [
        GoRoute(path: '/',                builder: (c, s) => const DashboardScreen()),
        GoRoute(path: '/config',          builder: (c, s) => const ConfigScreen()),
        GoRoute(path: '/tools',           builder: (c, s) => const ToolsScreen()),
        GoRoute(path: '/settings',        builder: (c, s) => const SettingsScreen()),
        GoRoute(path: '/protocols',       builder: (c, s) => const ProtocolsScreen()),
        GoRoute(path: '/payload',         builder: (c, s) => const PayloadScreen()),
        GoRoute(path: '/dns',             builder: (c, s) => const DnsScreen()),
        GoRoute(path: '/logs',            builder: (c, s) => const LogsScreen()),
        GoRoute(path: '/about',           builder: (c, s) => const AboutScreen()),
        GoRoute(path: '/proxified',       builder: (c, s) => const ProxifiedScreen()),
        GoRoute(path: '/checker',         builder: (c, s) => const ResponseCheckerScreen()),
        GoRoute(path: '/iphunter',        builder: (c, s) => const IpHunterScreen()),
      ],
    ),
  ],
);
