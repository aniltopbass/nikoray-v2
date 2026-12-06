import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';

// App split tunneling screen — shows installed apps with on/off toggles

class ProxifiedScreen extends StatefulWidget {
  const ProxifiedScreen({super.key});
  @override
  State<ProxifiedScreen> createState() => _ProxifiedScreenState();
}

class _ProxifiedScreenState extends State<ProxifiedScreen> {
  bool _inverted = false;
  final Map<String, bool> _selected = {
    'Chrome':        true,
    'YouTube':       false,
    'Instagram':     true,
    'Twitter / X':   true,
    'Telegram':      false,
    'WhatsApp':      false,
    'Gmail':         true,
    'Spotify':       false,
    'Netflix':       true,
    'Discord':       false,
    'TikTok':        true,
    'Safari':        false,
  };

  @override
  Widget build(BuildContext context) {
    final apps = _selected.entries.toList();
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: BackButton(color: AppColors.textSecondary),
        title: const Text('Uygulama Seçimi',
            style: TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 16)),
        centerTitle: true,
        actions: [
          TextButton(
            onPressed: () {
              setState(() {
                for (final key in _selected.keys) {
                  _selected[key] = true;
                }
              });
            },
            child: const Text('Tümü',
                style: TextStyle(
                    color: AppColors.primary, fontSize: 13)),
          ),
        ],
      ),
      body: Column(
        children: [
          // ── Inverted / normal toggle ─────────────────────────────────────
          Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: const Color(0xFF2A2A2A)),
            ),
            child: SwitchListTile(
              dense: true,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 0),
              title: const Text('Seçilmeyenleri Yönlendir',
                  style: TextStyle(
                      color: AppColors.textPrimary, fontSize: 13)),
              subtitle: const Text(
                  'Seçilen uygulamalar doğrudan bağlanır, diğerleri VPN üzerinden',
                  style: TextStyle(
                      color: AppColors.textHint, fontSize: 11)),
              value: _inverted,
              onChanged: (v) => setState(() => _inverted = v),
              activeThumbColor: AppColors.primary,
              inactiveThumbColor: AppColors.textHint,
            ),
          ),

          // ── App list ─────────────────────────────────────────────────────
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.only(top: 4, bottom: 24),
              itemCount: apps.length,
              separatorBuilder: (_, __) =>
                  const Divider(height: 1, color: Color(0xFF1E1E1E),
                      indent: 16),
              itemBuilder: (_, i) {
                final name = apps[i].key;
                final on   = apps[i].value;
                return CheckboxListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 16),
                  dense: true,
                  title: Text(name,
                      style: const TextStyle(
                          color: AppColors.textPrimary, fontSize: 14)),
                  secondary: CircleAvatar(
                    radius: 18,
                    backgroundColor: AppColors.card,
                    child: Text(name[0],
                        style: const TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 14,
                            fontWeight: FontWeight.w700)),
                  ),
                  value: on,
                  onChanged: (v) =>
                      setState(() => _selected[name] = v ?? false),
                  activeColor: AppColors.primary,
                  checkColor: Colors.black,
                  side: const BorderSide(
                      color: Color(0xFF444444), width: 1.5),
                  controlAffinity: ListTileControlAffinity.trailing,
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.pop(context),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.black,
        label: const Text('KAYDET',
            style: TextStyle(fontWeight: FontWeight.w700, letterSpacing: 1)),
        icon: const Icon(Icons.save_rounded),
      ),
    );
  }
}
