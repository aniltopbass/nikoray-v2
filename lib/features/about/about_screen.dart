import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/theme/app_theme.dart';

class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  static const _version = '1.0.0';
  static const _build   = '1';
  static const _author  = 'NikoRay Team';
  static const _hwid    = '83588442607f117ae0e5e2ca71f9204c';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: BackButton(color: AppColors.textSecondary),
        title: const Text('Hakkında',
            style: TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 16)),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Column(
          children: [
            // ── Logo ──────────────────────────────────────────────────────
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: AppColors.primary,
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Center(
                child: Text('N',
                    style: TextStyle(
                        color: Colors.black,
                        fontSize: 52,
                        fontWeight: FontWeight.w900,
                        height: 1)),
              ),
            ),
            const SizedBox(height: 16),
            const Text('NikoRay',
                style: TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 22,
                    fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text('v$_version (build $_build)',
                style: const TextStyle(
                    color: AppColors.textHint, fontSize: 13)),
            const SizedBox(height: 4),
            Text('© 2025 $_author',
                style: const TextStyle(
                    color: AppColors.textHint, fontSize: 12)),

            const SizedBox(height: 32),
            const Divider(color: Color(0xFF222222)),
            const SizedBox(height: 16),

            // ── Info rows ─────────────────────────────────────────────────
            _InfoRow('Platform', 'Android / iOS'),
            _InfoRow('Çekirdek', 'V2Ray-Lite (gomobile) + hev-socks5-tunnel'),
            _InfoRow('Protokoller',
                'VMess · VLESS · Shadowsocks · Trojan · WireGuard · SSH · Hysteria2'),

            const SizedBox(height: 24),
            const Divider(color: Color(0xFF222222)),
            const SizedBox(height: 16),

            // ── HWID ──────────────────────────────────────────────────────
            const Align(
              alignment: Alignment.centerLeft,
              child: Text('HWID',
                  style: TextStyle(
                      color: AppColors.textHint,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1)),
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.card,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: const Color(0xFF2A2A2A)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: SelectableText(_hwid,
                        style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 12,
                            fontFamily: 'monospace',
                            letterSpacing: 0.5)),
                  ),
                  IconButton(
                    icon: const Icon(Icons.copy_rounded,
                        size: 16, color: AppColors.textHint),
                    onPressed: () {
                      Clipboard.setData(const ClipboardData(text: _hwid));
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text('HWID kopyalandı'),
                        backgroundColor: AppColors.card,
                        duration: Duration(seconds: 2),
                      ));
                    },
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 32),

            // ── Close button ──────────────────────────────────────────────
            SizedBox(
              width: double.infinity,
              height: 48,
              child: OutlinedButton(
                onPressed: () => Navigator.pop(context),
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(
                      color: AppColors.primary, width: 1.5),
                  backgroundColor: Colors.transparent,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(2)),
                ),
                child: const Text('KAPAT',
                    style: TextStyle(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 2)),
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  const _InfoRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(label,
                style: const TextStyle(
                    color: AppColors.textHint, fontSize: 12)),
          ),
          Expanded(
            child: Text(value,
                style: const TextStyle(
                    color: AppColors.textSecondary, fontSize: 12)),
          ),
        ],
      ),
    );
  }
}
