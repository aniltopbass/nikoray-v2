import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';

class ResponseCheckerScreen extends StatefulWidget {
  const ResponseCheckerScreen({super.key});
  @override
  State<ResponseCheckerScreen> createState() =>
      _ResponseCheckerScreenState();
}

class _ResponseCheckerScreenState extends State<ResponseCheckerScreen> {
  final _hostCtrl = TextEditingController(text: 'www.google.com');
  bool _proxyCheck = true;
  bool _ipInfo     = false;
  bool _cdnFinder  = false;
  bool _running    = false;
  final List<String> _results = [];

  Future<void> _start() async {
    setState(() {
      _running = true;
      _results.clear();
    });
    // Simulate response
    await Future.delayed(const Duration(milliseconds: 400));
    setState(() {
      _results.add('[INFO] Host: ${_hostCtrl.text}');
      if (_proxyCheck) {
        _results.add('[PROXY] HTTP 200 OK — 43ms');
        _results.add('[PROXY] Header: X-Real-IP: 185.220.101.10');
      }
      if (_ipInfo) {
        _results.add('[IP] 142.250.184.100 — Google LLC — US');
      }
      if (_cdnFinder) {
        _results.add('[CDN] Provider: Fastly');
        _results.add('[CDN] Edge: cache-ist21345-IST');
      }
      _running = false;
    });
  }

  @override
  void dispose() {
    _hostCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: BackButton(color: AppColors.textSecondary),
        title: const Text('Bağlantı Testi',
            style: TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 16)),
        centerTitle: true,
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Host input ───────────────────────────────────────────────
            TextField(
              controller: _hostCtrl,
              style: const TextStyle(
                  color: AppColors.textPrimary, fontSize: 14),
              decoration: const InputDecoration(
                labelText: 'Host',
                labelStyle: TextStyle(
                    color: AppColors.textHint, fontSize: 13),
                enabledBorder: UnderlineInputBorder(
                    borderSide:
                        BorderSide(color: Color(0xFF303030))),
                focusedBorder: UnderlineInputBorder(
                    borderSide: BorderSide(
                        color: AppColors.primary, width: 1.5)),
              ),
            ),

            const SizedBox(height: 20),

            // ── Options ──────────────────────────────────────────────────
            const Text('KONTROLLER',
                style: TextStyle(
                    color: AppColors.textHint,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.5)),
            const SizedBox(height: 8),
            _CheckTile('Proxy / HTTP kontrol', _proxyCheck,
                (v) => setState(() => _proxyCheck = v)),
            _CheckTile('IP Bilgisi', _ipInfo,
                (v) => setState(() => _ipInfo = v)),
            _CheckTile('CDN Bulucu', _cdnFinder,
                (v) => setState(() => _cdnFinder = v)),

            const SizedBox(height: 20),

            // ── START button ─────────────────────────────────────────────
            SizedBox(
              width: double.infinity,
              height: 48,
              child: OutlinedButton(
                onPressed: _running ? null : _start,
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(
                      color: AppColors.primary, width: 1.5),
                  backgroundColor: Colors.transparent,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(2)),
                ),
                child: _running
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.primary))
                    : const Text('BAŞLAT',
                        style: TextStyle(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 2)),
              ),
            ),

            const SizedBox(height: 16),

            // ── Results ──────────────────────────────────────────────────
            if (_results.isNotEmpty) ...[
              const Divider(color: Color(0xFF222222)),
              const SizedBox(height: 8),
              const Text('SONUÇLAR',
                  style: TextStyle(
                      color: AppColors.textHint,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.5)),
              const SizedBox(height: 8),
              Expanded(
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: const Color(0xFF2A2A2A)),
                  ),
                  child: ListView(
                    children: _results
                        .map((l) => Text(l,
                            style: const TextStyle(
                                color: AppColors.textSecondary,
                                fontSize: 12,
                                fontFamily: 'monospace',
                                height: 1.7)))
                        .toList(),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CheckTile extends StatelessWidget {
  final String label;
  final bool value;
  final ValueChanged<bool> onChange;
  const _CheckTile(this.label, this.value, this.onChange);

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => onChange(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            SizedBox(
              width: 22,
              height: 22,
              child: Checkbox(
                value: value,
                onChanged: (v) => onChange(v ?? false),
                activeColor: AppColors.primary,
                checkColor: Colors.black,
                side: const BorderSide(
                    color: Color(0xFF444444), width: 1.5),
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
              ),
            ),
            const SizedBox(width: 10),
            Text(label,
                style: const TextStyle(
                    color: AppColors.textPrimary, fontSize: 13)),
          ],
        ),
      ),
    );
  }
}
