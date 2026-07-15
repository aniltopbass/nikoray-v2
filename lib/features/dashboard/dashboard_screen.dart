import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/vpn_config.dart';
import '../../core/providers/connection_provider.dart';
import '../../core/theme/app_theme.dart';
import '../../shared/widgets/stat_card.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  String _formatDuration(Duration duration) {
    final h = duration.inHours.toString().padLeft(2, '0');
    final m = (duration.inMinutes % 60).toString().padLeft(2, '0');
    final s = (duration.inSeconds % 60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  Future<void> _pickAndConnect(BuildContext context, WidgetRef ref) async {
    final protocol = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Protokol Seç'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, 'ssh'),
            child: const Text('SSH'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, 'vmess'),
            child: const Text('VMess'),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, 'vless'),
            child: const Text('VLESS'),
          ),
        ],
      ),
    );
    if (protocol == null) return;
    final config = VpnConfig(
      id: 'dummy-$protocol',
      name: '${protocol.toUpperCase()} Demo',
      host: 'demo.nikoray.local',
      port: protocol == 'ssh' ? 22 : 443,
      protocol: protocol,
      settings: const {},
      createdAt: DateTime.now(),
    );
    await ref.read(connectionProvider.notifier).connect(config);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(connectionProvider);
    final connected = state.status == ConnectionStatus.connected;
    final connecting = state.status == ConnectionStatus.connecting;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text(
          'NIKORAY',
          style: TextStyle(color: AppColors.primary, fontWeight: FontWeight.w900),
        ),
        actions: [
          IconButton(
            onPressed: () {},
            icon: const Icon(Icons.notifications_rounded),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              state.activeConfig?.name ?? 'Config Seçilmedi',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.textSecondary, fontSize: 14),
            ),
            const SizedBox(height: 28),
            Center(
              child: GestureDetector(
                onTap: connecting
                    ? null
                    : () {
                        if (connected) {
                          ref.read(connectionProvider.notifier).disconnect();
                        } else {
                          _pickAndConnect(context, ref);
                        }
                      },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 450),
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: connecting
                        ? AppColors.primary.withAlpha(35)
                        : connected
                            ? AppColors.connected.withAlpha(18)
                            : Colors.transparent,
                    border: Border.all(
                      color: connecting
                          ? AppColors.primary
                          : connected
                              ? AppColors.connected
                              : AppColors.border,
                      width: 3,
                    ),
                    boxShadow: connected
                        ? [
                            BoxShadow(
                              color: AppColors.connected.withAlpha(90),
                              blurRadius: 26,
                              spreadRadius: 5,
                            ),
                          ]
                        : connecting
                            ? [
                                BoxShadow(
                                  color: AppColors.primary.withAlpha(70),
                                  blurRadius: 18,
                                  spreadRadius: 3,
                                ),
                              ]
                            : [],
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.power_settings_new,
                        color: connected
                            ? AppColors.connected
                            : connecting
                                ? AppColors.primary
                                : AppColors.textSecondary,
                        size: 40,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        connecting
                            ? 'BAĞLANIYOR...'
                            : connected
                                ? 'KES'
                                : 'BAĞLAN',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: connected
                              ? AppColors.connected
                              : connecting
                                  ? AppColors.primary
                                  : AppColors.textSecondary,
                          fontSize: connecting ? 11 : 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (connected) ...[
              const SizedBox(height: 16),
              Text(
                _formatDuration(state.uptime),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColors.primary,
                  fontFamily: 'monospace',
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
            const SizedBox(height: 28),
            Row(
              children: [
                Expanded(
                  child: StatCard(
                    label: 'Upload',
                    value: state.uploadSpeed.toStringAsFixed(0),
                    unit: 'KB/s',
                    icon: Icons.upload_rounded,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: StatCard(
                    label: 'Download',
                    value: state.downloadSpeed.toStringAsFixed(0),
                    unit: 'KB/s',
                    icon: Icons.download_rounded,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: StatCard(
                    label: 'Ping',
                    value: state.ping.toString(),
                    unit: 'ms',
                    icon: Icons.speed_rounded,
                    color: AppColors.connected,
                  ),
                ),
              ],
            ),
            if (connected && (state.uploadHistory.isNotEmpty || state.downloadHistory.isNotEmpty)) ...[
              const SizedBox(height: 20),
              Container(
                height: 120,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.black,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                child: LineChart(
                  LineChartData(
                    minY: 0,
                    maxX: 19,
                    gridData: const FlGridData(show: false),
                    titlesData: const FlTitlesData(show: false),
                    borderData: FlBorderData(show: false),
                    lineTouchData: const LineTouchData(enabled: false),
                    lineBarsData: [
                      LineChartBarData(
                        spots: [
                          for (var i = 0; i < state.uploadHistory.length; i++)
                            FlSpot(i.toDouble(), state.uploadHistory[i]),
                        ],
                        isCurved: true,
                        color: AppColors.primary,
                        dotData: const FlDotData(show: false),
                        barWidth: 3,
                      ),
                      LineChartBarData(
                        spots: [
                          for (var i = 0; i < state.downloadHistory.length; i++)
                            FlSpot(i.toDouble(), state.downloadHistory[i]),
                        ],
                        isCurved: true,
                        color: AppColors.textPrimary,
                        dotData: const FlDotData(show: false),
                        barWidth: 3,
                      ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 24),
            const SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _QuickAction(label: 'Protokol', icon: Icons.wifi_tethering_rounded, path: '/protocols'),
                  _QuickAction(label: 'Payload', icon: Icons.code_rounded, path: '/payload'),
                  _QuickAction(label: 'DNS', icon: Icons.dns_rounded, path: '/dns'),
                  _QuickAction(label: 'Config', icon: Icons.folder_rounded, path: '/config'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  final String label;
  final IconData icon;
  final String path;

  const _QuickAction({required this.label, required this.icon, required this.path});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: OutlinedButton.icon(
        onPressed: () => context.go(path),
        icon: Icon(icon, size: 18),
        label: Text(label),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.primary,
          side: const BorderSide(color: AppColors.border),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }
}
