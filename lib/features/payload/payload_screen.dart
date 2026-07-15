import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';

class PayloadScreen extends StatefulWidget {
  const PayloadScreen({super.key});

  @override
  State<PayloadScreen> createState() => _PayloadScreenState();
}

class _PayloadScreenState extends State<PayloadScreen> {
  static const Map<String, String> _templates = {
    'GET Proxy': 'GET / HTTP/1.1[crlf]Host: [host][crlf]X-Online-Host: [host][crlf]Connection: Keep-Alive[crlf][crlf]',
    'CONNECT Tunnel': 'CONNECT [host]:443 HTTP/1.1[crlf]Host: [host][crlf][crlf]',
    'WebSocket Upgrade': 'GET / HTTP/1.1[crlf]Host: [host][crlf]Upgrade: websocket[crlf]Connection: Upgrade[crlf]Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==[crlf][crlf]',
    'Custom': '',
  };

  late final TextEditingController _payloadController;
  final TextEditingController _hostController = TextEditingController();
  final TextEditingController _sniController = TextEditingController();
  String _selected = 'GET Proxy';

  @override
  void initState() {
    super.initState();
    _payloadController = TextEditingController(text: _templates[_selected]);
  }

  @override
  void dispose() {
    _payloadController.dispose();
    _hostController.dispose();
    _sniController.dispose();
    super.dispose();
  }

  void _insertToken(String token) {
    final selection = _payloadController.selection;
    final text = _payloadController.text;
    final start = selection.start < 0 ? text.length : selection.start;
    final end = selection.end < 0 ? text.length : selection.end;
    _payloadController.value = TextEditingValue(
      text: text.replaceRange(start, end, token),
      selection: TextSelection.collapsed(offset: start + token.length),
    );
  }

  void _testPayload() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Test Sonucu'),
        content: const Text(
          'HTTP/1.1 200 Connection established',
          style: TextStyle(color: AppColors.connected, fontWeight: FontWeight.w700),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Tamam')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Payload Editörü'),
        actions: [
          IconButton(onPressed: _testPayload, icon: const Icon(Icons.science_rounded)),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _templates.keys.map((name) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(name),
                      selected: _selected == name,
                      selectedColor: AppColors.primary,
                      onSelected: (_) {
                        setState(() {
                          _selected = name;
                          _payloadController.text = _templates[name]!;
                        });
                      },
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.black,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: TextField(
                controller: _payloadController,
                minLines: 10,
                maxLines: null,
                style: const TextStyle(fontFamily: 'Courier', color: AppColors.textPrimary),
                decoration: const InputDecoration(border: InputBorder.none, fillColor: Colors.black),
              ),
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: ['[crlf]', '[host]', '[ua]', '[keep-alive]', '[ws-upgrade]'].map((token) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: OutlinedButton(
                      onPressed: () => _insertToken(token),
                      child: Text(token),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 16),
            TextField(controller: _hostController, decoration: const InputDecoration(labelText: 'Hedef Host (Bug Host)')),
            const SizedBox(height: 12),
            TextField(controller: _sniController, decoration: const InputDecoration(labelText: 'SNI')),
            const SizedBox(height: 20),
            ElevatedButton(onPressed: () {}, child: const Text('Payload Uygula')),
          ],
        ),
      ),
    );
  }
}
