import 'package:flutter/material.dart';
import '../../core/models/vpn_config.dart';
import '../../core/theme/app_theme.dart';

class ConfigScreen extends StatefulWidget {
  const ConfigScreen({super.key});

  @override
  State<ConfigScreen> createState() => _ConfigScreenState();
}

class _ConfigScreenState extends State<ConfigScreen> {
  late final List<VpnConfig> _configs;
  final Set<String> _selected = {};
  final TextEditingController _uriController = TextEditingController();
  final TextEditingController _base64Controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    _configs = [
      VpnConfig(
        id: '1',
        name: 'SSH Türkiye',
        host: 'tr1.nikoray.local',
        port: 22,
        protocol: 'ssh',
        settings: const {},
        isFavorite: true,
        createdAt: DateTime.now(),
      ),
      VpnConfig(
        id: '2',
        name: 'VLESS Global',
        host: 'global.nikoray.local',
        port: 443,
        protocol: 'vless',
        settings: const {},
        createdAt: DateTime.now(),
      ),
    ];
  }

  @override
  void dispose() {
    _uriController.dispose();
    _base64Controller.dispose();
    super.dispose();
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Config Yöneticisi'),
          bottom: const TabBar(
            isScrollable: true,
            tabs: [
              Tab(text: 'Kayıtlı'),
              Tab(text: 'İçe Aktar'),
              Tab(text: 'Dışa Aktar'),
              Tab(text: 'Market'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _savedTab(),
            _importTab(),
            _exportTab(),
            _marketTab(),
          ],
        ),
      ),
    );
  }

  Widget _savedTab() {
    if (_configs.isEmpty) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.folder_off_outlined, size: 54, color: AppColors.textHint),
            SizedBox(height: 12),
            Text('Henüz config yok', style: TextStyle(color: AppColors.textSecondary)),
          ],
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: _configs.length,
      itemBuilder: (context, index) => _configCard(_configs[index]),
    );
  }

  Widget _configCard(VpnConfig config) {
    return Card(
      child: ListTile(
        title: Text(config.name, style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text('${config.host}:${config.port}', style: const TextStyle(color: AppColors.textSecondary)),
        leading: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: AppColors.primary.withAlpha(26),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(config.protocol.toUpperCase(), style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w800)),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(config.isFavorite ? Icons.star_rounded : Icons.star_border_rounded, color: AppColors.primary),
            IconButton(onPressed: () => _snack('Silindi'), icon: const Icon(Icons.delete_rounded)),
          ],
        ),
      ),
    );
  }

  Widget _importTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OutlinedButton.icon(
            onPressed: () => _snack('Dosyadan içe aktarma başlatıldı'),
            icon: const Icon(Icons.file_open_rounded),
            label: const Text('Dosyadan İçe Aktar'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => _snack('QR okuyucu açılıyor'),
            icon: const Icon(Icons.qr_code_scanner_rounded),
            label: const Text('QR Koddan Oku'),
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _uriController,
            decoration: const InputDecoration(labelText: 'URI / URL gir (vmess://, vless://, ss://, wg://)'),
          ),
          const SizedBox(height: 10),
          ElevatedButton(onPressed: () => _snack('İçe aktarıldı'), child: const Text('İçe Aktar')),
          const SizedBox(height: 18),
          TextField(
            controller: _base64Controller,
            minLines: 6,
            maxLines: null,
            decoration: const InputDecoration(labelText: 'Base64 Config Yapıştır'),
          ),
          const SizedBox(height: 10),
          ElevatedButton(onPressed: () => _snack('Çözüldü ve içe aktarıldı'), child: const Text('Çöz ve İçe Aktar')),
        ],
      ),
    );
  }

  Widget _exportTab() {
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: _configs.map((config) {
              return CheckboxListTile(
                value: _selected.contains(config.id),
                onChanged: (checked) {
                  setState(() {
                    if (checked ?? false) {
                      _selected.add(config.id);
                    } else {
                      _selected.remove(config.id);
                    }
                  });
                },
                title: Text(config.name),
                subtitle: Text('${config.protocol.toUpperCase()} • ${config.host}:${config.port}'),
              );
            }).toList(),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(child: OutlinedButton(onPressed: () => _snack('QR gösteriliyor'), child: const Text('QR Göster'))),
              const SizedBox(width: 12),
              Expanded(child: ElevatedButton(onPressed: () => _snack('Dosyaya kaydedildi'), child: const Text('Dosyaya Kaydet'))),
            ],
          ),
        ),
      ],
    );
  }

  Widget _marketTab() {
    final items = {
      'SSH Türkiye': '12 sunucu',
      'V2Ray Global': '48 sunucu',
      'WireGuard Hızlı': '18 sunucu',
      'SSH Oyun': '8 sunucu',
    };
    return ListView(
      padding: const EdgeInsets.all(12),
      children: items.entries.map((entry) {
        return Card(
          child: ListTile(
            leading: const Icon(Icons.cloud_download_rounded, color: AppColors.primary),
            title: Text(entry.key),
            subtitle: Text(entry.value),
            trailing: TextButton(
              onPressed: () => _snack('İndiriliyor...'),
              child: const Text('İndir'),
            ),
          ),
        );
      }).toList(),
    );
  }
}
