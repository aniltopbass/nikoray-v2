import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../core/theme/app_theme.dart';
import '../../shared/ui/components.dart';

/// Camera / gallery QR scanner. Pops with the decoded text.
class QrScanScreen extends StatefulWidget {
  const QrScanScreen({super.key});
  @override
  State<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends State<QrScanScreen> {
  final _controller = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  bool _done = false;

  void _finish(String? value) {
    if (_done || value == null || value.trim().isEmpty) return;
    _done = true;
    HapticFeedback.mediumImpact();
    Navigator.of(context).pop(value.trim());
  }

  Future<void> _fromGallery() async {
    final res = await FilePicker.platform.pickFiles(type: FileType.image);
    final path = res?.files.single.path;
    if (path == null) return;
    final capture = await _controller.analyzeImage(path);
    final value = capture?.barcodes.firstOrNull?.rawValue;
    if (!mounted) return;
    if (value == null) {
      nkToast(context, 'Görselde QR kod bulunamadı', error: true);
    } else {
      _finish(value);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return NkScaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: const Text('QR kod tara'),
        actions: [
          IconButton(
            tooltip: 'Fener',
            icon: const Icon(Icons.flashlight_on_outlined),
            onPressed: () => _controller.toggleTorch(),
          ),
          IconButton(
            tooltip: 'Galeriden seç',
            icon: const Icon(Icons.photo_library_outlined),
            onPressed: _fromGallery,
          ),
        ],
      ),
      body: Stack(
        children: [
          MobileScanner(
            controller: _controller,
            onDetect: (capture) => _finish(capture.barcodes.firstOrNull?.rawValue),
            errorBuilder: (context, error) => NkEmptyState(
              icon: Icons.no_photography_outlined,
              title: 'Kamera açılamadı',
              message: 'Kamera iznini verin veya galeriden bir QR görseli seçin.',
              action: SizedBox(
                width: 220,
                child: NkPillButton(
                  label: 'GALERİDEN SEÇ',
                  icon: Icons.photo_library_outlined,
                  height: 48,
                  onPressed: _fromGallery,
                ),
              ),
            ),
          ),
          IgnorePointer(
            child: Center(
              child: Container(
                width: 250,
                height: 250,
                decoration: BoxDecoration(
                  border: Border.all(color: NkColors.accent, width: 3),
                  borderRadius: BorderRadius.circular(NkRadius.lg + 8),
                ),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 48,
            child: Text(
              'Profil veya abonelik QR kodunu çerçeveye hizalayın',
              textAlign: TextAlign.center,
              style: NkText.label.copyWith(color: Colors.white70),
            ),
          ),
        ],
      ),
    );
  }
}
