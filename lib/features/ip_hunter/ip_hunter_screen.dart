import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';

class IpHunterScreen extends StatefulWidget {
  const IpHunterScreen({super.key});
  @override
  State<IpHunterScreen> createState() => _IpHunterScreenState();
}

class _IpHunterScreenState extends State<IpHunterScreen> {
  final _prefixCtrl = TextEditingController(text: '10.1;10.10.;10.100;');
  bool _searching = false;
  final List<_IpResult> _results = [];

  Future<void> _search() async {
    setState(() {
      _searching = true;
      _results.clear();
    });
    // Simulate scan
    await Future.delayed(const Duration(seconds: 1));
    setState(() {
      _results.addAll([
        _IpResult('10.1.0.1',   45,  true),
        _IpResult('10.1.0.2',   120, false),
        _IpResult('10.10.0.1',  33,  true),
        _IpResult('10.10.0.100',78,  true),
        _IpResult('10.100.1.1', 250, false),
      ]);
      _searching = false;
    });
  }

  @override
  void dispose() {
    _prefixCtrl.dispose();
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
        title: const Text('Mobil IP',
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
            TextField(
              controller: _prefixCtrl,
              style: const TextStyle(
                  color: AppColors.textPrimary, fontSize: 14),
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'IP Ön Eki',
                hintText: '10.1;10.10.;10.100;',
                labelStyle:
                    TextStyle(color: AppColors.textHint, fontSize: 13),
                hintStyle:
                    TextStyle(color: AppColors.textHint, fontSize: 12),
                enabledBorder: UnderlineInputBorder(
                    borderSide:
                        BorderSide(color: Color(0xFF303030))),
                focusedBorder: UnderlineInputBorder(
                    borderSide: BorderSide(
                        color: AppColors.primary, width: 1.5)),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Taranacak IP öneklerini noktalı virgül ile ayırın.',
              style: TextStyle(color: AppColors.textHint, fontSize: 11),
            ),
            const SizedBox(height: 20),

            SizedBox(
              width: double.infinity,
              height: 48,
              child: OutlinedButton(
                onPressed: _searching ? null : _search,
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(
                      color: AppColors.primary, width: 1.5),
                  backgroundColor: Colors.transparent,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(2)),
                ),
                child: _searching
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.primary))
                    : const Text('ARA',
                        style: TextStyle(
                            color: AppColors.primary,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 2)),
              ),
            ),

            if (_results.isNotEmpty) ...[
              const SizedBox(height: 20),
              const Divider(color: Color(0xFF222222)),
              const SizedBox(height: 8),
              Row(
                children: [
                  Text(
                    '${_results.length} sonuç',
                    style: const TextStyle(
                        color: AppColors.textHint,
                        fontSize: 10,
                        letterSpacing: 1,
                        fontWeight: FontWeight.w600),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(
                child: ListView.separated(
                  itemCount: _results.length,
                  separatorBuilder: (_, __) =>
                      const Divider(height: 1, color: Color(0xFF1E1E1E)),
                  itemBuilder: (_, i) {
                    final r = _results[i];
                    return ListTile(
                      dense: true,
                      contentPadding:
                          const EdgeInsets.symmetric(horizontal: 0),
                      leading: Icon(
                        r.active
                            ? Icons.circle
                            : Icons.circle_outlined,
                        size: 10,
                        color: r.active
                            ? AppColors.connected
                            : AppColors.textHint,
                      ),
                      title: Text(r.ip,
                          style: const TextStyle(
                              color: AppColors.textPrimary,
                              fontSize: 14,
                              fontFamily: 'monospace')),
                      trailing: Text('${r.ping}ms',
                          style: TextStyle(
                              color: r.ping < 100
                                  ? AppColors.connected
                                  : AppColors.textHint,
                              fontSize: 12)),
                    );
                  },
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _IpResult {
  final String ip;
  final int ping;
  final bool active;
  _IpResult(this.ip, this.ping, this.active);
}
