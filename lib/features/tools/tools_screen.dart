import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';

class ToolsScreen extends StatelessWidget {
  const ToolsScreen({super.key});

  static const _tools = [
    _Tool('DNS Değiştirici', Icons.dns_rounded, '/dns',
        'DoH / DoT / Şifreli DNS'),
    _Tool('Payload Düzenleyici', Icons.code_rounded, '/payload',
        'HTTP başlık şablonları'),
    _Tool('Protokol Ayarları', Icons.wifi_tethering_rounded, '/protocols',
        'VMess / VLESS / WG / SSH'),
    _Tool('Bağlantı Logları', Icons.terminal_rounded, '/logs',
        'Gerçek zamanlı log akışı'),
    _Tool('Anti-DPI', Icons.security_rounded, '/settings',
        'TLS gizleme & paket manipülasyonu'),
    _Tool('Config Market', Icons.folder_rounded, '/config',
        'Config içe aktar / dışa aktar'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Text(
          'ARAÇLAR',
          style: TextStyle(
            color: AppColors.primary,
            fontWeight: FontWeight.w900,
            fontSize: 18,
            letterSpacing: 2,
          ),
        ),
        centerTitle: true,
      ),
      body: GridView.builder(
        padding: const EdgeInsets.all(14),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          childAspectRatio: 1.1,
        ),
        itemCount: _tools.length,
        itemBuilder: (_, i) => _ToolCard(tool: _tools[i]),
      ),
    );
  }
}

class _Tool {
  final String name;
  final IconData icon;
  final String route;
  final String subtitle;
  const _Tool(this.name, this.icon, this.route, this.subtitle);
}

class _ToolCard extends StatelessWidget {
  final _Tool tool;
  const _ToolCard({required this.tool});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: () => context.go(tool.route),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border.withAlpha(60)),
          ),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.primary.withAlpha(22),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(tool.icon, color: AppColors.primary, size: 24),
              ),
              const Spacer(),
              Text(tool.name,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  )),
              const SizedBox(height: 3),
              Text(tool.subtitle,
                  style: const TextStyle(
                    color: AppColors.textHint,
                    fontSize: 10,
                  ),
                  overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
      ),
    );
  }
}
