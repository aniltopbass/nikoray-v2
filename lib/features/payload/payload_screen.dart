import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/providers/sni_provider.dart';
import '../../core/theme/app_theme.dart';

// Payload settings are stored in-memory and applied to active connection's SNI
final payloadTextProvider = StateProvider<String>((ref) => '');
final payloadHostProvider = StateProvider<String>((ref) => '');

class PayloadScreen extends ConsumerStatefulWidget {
  const PayloadScreen({super.key});
  @override
  ConsumerState<PayloadScreen> createState() => _PayloadScreenState();
}

class _PayloadScreenState extends ConsumerState<PayloadScreen> {
  static const Map<String, String> _templates = {
    'GET Proxy':
        'GET / HTTP/1.1[crlf]Host: [host][crlf]X-Online-Host: [host][crlf]Connection: Keep-Alive[crlf][crlf]',
    'CONNECT Tunnel':
        'CONNECT [host]:443 HTTP/1.1[crlf]Host: [host][crlf][crlf]',
    'WebSocket Upgrade':
        'GET / HTTP/1.1[crlf]Host: [host][crlf]Upgrade: websocket[crlf]Connection: Upgrade[crlf]Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==[crlf][crlf]',
    'Custom': '',
  };

  late final TextEditingController _payloadCtrl;
  final TextEditingController _hostCtrl = TextEditingController();
  final TextEditingController _sniCtrl  = TextEditingController();
  String _selected = 'GET Proxy';

  @override
  void initState() {
    super.initState();
    _payloadCtrl = TextEditingController(text: _templates[_selected]);
    // Pre-fill from saved state
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _hostCtrl.text = ref.read(payloadHostProvider);
      _sniCtrl.text  = ref.read(sniOverrideProvider);
    });
  }

  @override
  void dispose() {
    _payloadCtrl.dispose();
    _hostCtrl.dispose();
    _sniCtrl.dispose();
    super.dispose();
  }

  void _insertToken(String token) {
    final sel   = _payloadCtrl.selection;
    final text  = _payloadCtrl.text;
    final start = sel.start < 0 ? text.length : sel.start;
    final end   = sel.end   < 0 ? text.length : sel.end;
    _payloadCtrl.value = TextEditingValue(
      text: text.replaceRange(start, end, token),
      selection: TextSelection.collapsed(offset: start + token.length),
    );
  }

  void _apply() {
    final host    = _hostCtrl.text.trim();
    final sni     = _sniCtrl.text.trim();
    final payload = _payloadCtrl.text.trim();

    if (host.isEmpty && sni.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Host veya SNI giriniz'),
        backgroundColor: AppColors.card,
      ));
      return;
    }

    // Save to providers
    ref.read(payloadHostProvider.notifier).state = host;
    ref.read(payloadTextProvider.notifier).state = payload;
    if (sni.isNotEmpty) {
      ref.read(sniOverrideProvider.notifier).state = sni;
    }

    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(
        'Payload kaydedildi${sni.isNotEmpty ? ' — SNI: $sni' : ''}',
      ),
      backgroundColor: AppColors.card,
      duration: const Duration(seconds: 2),
    ));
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
        title: const Text('Payload Editörü',
            style: TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 16)),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Template chips
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _templates.keys.map((name) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(name,
                          style: TextStyle(
                              color: _selected == name
                                  ? Colors.black
                                  : AppColors.textPrimary,
                              fontSize: 12)),
                      selected: _selected == name,
                      selectedColor: AppColors.primary,
                      backgroundColor: AppColors.card,
                      onSelected: (_) => setState(() {
                        _selected = name;
                        if (_templates[name]!.isNotEmpty) {
                          _payloadCtrl.text = _templates[name]!;
                        }
                      }),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 14),

            // Payload editor
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFF0D0D0D),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: const Color(0xFF2A2A2A)),
              ),
              child: TextField(
                controller: _payloadCtrl,
                minLines: 8,
                maxLines: null,
                style: const TextStyle(
                    fontFamily: 'monospace',
                    color: AppColors.textPrimary,
                    fontSize: 12,
                    height: 1.6),
                decoration: const InputDecoration(
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.all(12),
                ),
              ),
            ),
            const SizedBox(height: 10),

            // Token buttons
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: ['[crlf]', '[host]', '[ua]', '[keep-alive]',
                    '[ws-upgrade]'].map((token) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: OutlinedButton(
                      onPressed: () => _insertToken(token),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Color(0xFF333333)),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text(token,
                          style: const TextStyle(
                              color: AppColors.textSecondary,
                              fontSize: 11,
                              fontFamily: 'monospace')),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 18),

            // Host input
            TextField(
              controller: _hostCtrl,
              style: const TextStyle(
                  color: AppColors.textPrimary, fontSize: 14),
              decoration: const InputDecoration(
                labelText: 'Bug Host',
                labelStyle: TextStyle(
                    color: AppColors.textHint, fontSize: 13),
                hintText: 'örn. zero.tournamatch.com',
                hintStyle: TextStyle(
                    color: AppColors.textHint, fontSize: 12),
                enabledBorder: UnderlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFF303030))),
                focusedBorder: UnderlineInputBorder(
                    borderSide: BorderSide(
                        color: AppColors.primary, width: 1.5)),
              ),
            ),
            const SizedBox(height: 12),

            // SNI input
            TextField(
              controller: _sniCtrl,
              style: const TextStyle(
                  color: AppColors.textPrimary, fontSize: 14),
              decoration: const InputDecoration(
                labelText: 'SNI Override',
                labelStyle: TextStyle(
                    color: AppColors.textHint, fontSize: 13),
                hintText: 'örn. ios.chat.openai.com',
                hintStyle: TextStyle(
                    color: AppColors.textHint, fontSize: 12),
                enabledBorder: UnderlineInputBorder(
                    borderSide: BorderSide(color: Color(0xFF303030))),
                focusedBorder: UnderlineInputBorder(
                    borderSide: BorderSide(
                        color: AppColors.primary, width: 1.5)),
              ),
            ),
            const SizedBox(height: 24),

            // Apply button
            SizedBox(
              height: 48,
              child: OutlinedButton(
                onPressed: _apply,
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(
                      color: AppColors.primary, width: 1.5),
                  backgroundColor: AppColors.primary,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(2)),
                ),
                child: const Text('PAYLOAD UYGULA',
                    style: TextStyle(
                        color: Colors.black,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.5)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
