import 'package:go_router/go_router.dart';
import '../../features/dashboard/dashboard_screen.dart';
import '../../features/protocols/protocols_screen.dart';
import '../../features/payload/payload_screen.dart';
import '../../features/dns/dns_screen.dart';
import '../../features/config/config_screen.dart';
import '../../features/logs/logs_screen.dart';
import '../../features/settings/settings_screen.dart';
import '../../shared/widgets/main_shell.dart';

final appRouter = GoRouter(
  initialLocation: '/',
  routes: [
    ShellRoute(
      builder: (context, state, child) => MainShell(child: child),
      routes: [
        GoRoute(path: '/', builder: (c, s) => const DashboardScreen()),
        GoRoute(path: '/protocols', builder: (c, s) => const ProtocolsScreen()),
        GoRoute(path: '/payload', builder: (c, s) => const PayloadScreen()),
        GoRoute(path: '/dns', builder: (c, s) => const DnsScreen()),
        GoRoute(path: '/config', builder: (c, s) => const ConfigScreen()),
        GoRoute(path: '/logs', builder: (c, s) => const LogsScreen()),
        GoRoute(path: '/settings', builder: (c, s) => const SettingsScreen()),
      ],
    ),
  ],
);
