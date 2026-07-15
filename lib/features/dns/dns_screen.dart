import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';

class DnsScreen extends StatefulWidget {
  const DnsScreen({super.key});

  @override
  State<DnsScreen> createState() => _DnsScreenState();
}

class _DnsScreenState extends State<DnsScreen> {
  final Map<String, List<String>> _presets = const {
    'Google': ['8.8.8.8', '8.8.4.4'],
    'Cloudflare': ['1.1.1.1', '1.0.0.1'],
    'AdGuard': ['94.140.14.14', '94.140.15.15'],
    'Shecan': ['185.51.200.2', '178.22.122.100'],
    'Özel': ['', ''],
  };

  final TextEditingController _primaryController = TextEditingController();
  final TextEditingController _secondaryController = TextEditingController();
  final TextEditingController _dohController = TextEditingController(text: 'https://cloudflare-dns.com/dns-query');
  String _selected = 'Google';
  bool _enabled = false;
  bool _doh = false;
  bool _dot = false;
  bool _antiDpi = false;
  bool _fakeDns = false;
  bool _adBlock = false;
  bool _gaming = false;

  @override
  void dispose() {
    _primaryController.dispose();
    _secondaryController.dispose();
    _dohController.dispose();
    super.dispose();
  }

  List<String> get _activeIps {
    if (_selected == 'Özel') {
      return [_primaryController.text, _secondaryController.text];
    }
    return _presets[_selected]!;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('DNS Değiştirici')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SwitchListTile(
              title: const Text('DNS Changer'),
              value: _enabled,
              onChanged: (value) => setState(() => _enabled = value),
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _presets.entries.map((entry) {
                  final selected = _selected == entry.key;
                  return GestureDetector(
                    onTap: () => setState(() => _selected = entry.key),
                    child: Container(
                      width: 150,
                      margin: const EdgeInsets.only(right: 10),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: selected ? AppColors.primary.withAlpha(24) : AppColors.card,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: selected ? AppColors.primary : AppColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(entry.key, style: const TextStyle(fontWeight: FontWeight.w800)),
                          const SizedBox(height: 8),
                          Text(entry.value[0].isEmpty ? 'Custom' : entry.value[0], style: const TextStyle(color: AppColors.textSecondary)),
                          Text(entry.value[1].isEmpty ? 'Manual' : entry.value[1], style: const TextStyle(color: AppColors.textSecondary)),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            if (_selected == 'Özel') ...[
              const SizedBox(height: 16),
              TextField(controller: _primaryController, decoration: const InputDecoration(labelText: 'Primary DNS')),
              const SizedBox(height: 12),
              TextField(controller: _secondaryController, decoration: const InputDecoration(labelText: 'Secondary DNS')),
            ],
            const SizedBox(height: 24),
            const _SectionTitle('Gelişmiş Protokol'),
            SwitchListTile(
              title: const Text('DNS over HTTPS'),
              value: _doh,
              onChanged: (value) => setState(() => _doh = value),
            ),
            SwitchListTile(
              title: const Text('DNS over TLS'),
              value: _dot,
              onChanged: (value) => setState(() => _dot = value),
            ),
            if (_doh) ...[
              const SizedBox(height: 8),
              TextField(controller: _dohController, decoration: const InputDecoration(labelText: 'DoH URL')),
            ],
            const SizedBox(height: 24),
            const _SectionTitle('Özellikler'),
            SwitchListTile(title: const Text('Anti-DPI DNS'), value: _antiDpi, onChanged: (v) => setState(() => _antiDpi = v)),
            SwitchListTile(title: const Text('Fake DNS'), value: _fakeDns, onChanged: (v) => setState(() => _fakeDns = v)),
            SwitchListTile(title: const Text('AdBlock DNS'), value: _adBlock, onChanged: (v) => setState(() => _adBlock = v)),
            SwitchListTile(title: const Text('Gaming DNS'), value: _gaming, onChanged: (v) => setState(() => _gaming = v)),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('DNS ayarları uygulandı')),
              ),
              child: const Text('DNS Ayarlarını Uygula'),
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Aktif DNS: $_selected', style: const TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    Text('${_activeIps[0]} / ${_activeIps[1]}', style: const TextStyle(color: AppColors.textSecondary)),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;

  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w900, letterSpacing: 0),
      ),
    );
  }
}
