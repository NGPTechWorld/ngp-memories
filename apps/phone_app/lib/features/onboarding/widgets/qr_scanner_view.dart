import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '/core/themes/memories_tokens.dart';
import '/core/utils/string_manager.dart';
import '/features/widgets/notice_banner.dart';
import '/features/widgets/status_chip.dart';

/// Camera preview that reports QR codes. `mobile_scanner` asks for the camera permission.
class QrScannerView extends StatefulWidget {
  const QrScannerView({super.key, required this.onCode});

  final ValueChanged<String?> onCode;

  @override
  State<QrScannerView> createState() => _QrScannerViewState();
}

class _QrScannerViewState extends State<QrScannerView> {
  final MobileScannerController _scanner = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );

  @override
  void dispose() {
    _scanner.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MobileScanner(
      controller: _scanner,
      onDetect: (capture) {
        for (final barcode in capture.barcodes) {
          if (barcode.rawValue != null) {
            widget.onCode(barcode.rawValue);
            return;
          }
        }
      },
      errorBuilder: (context, error) => Padding(
        padding: EdgeInsetsDirectional.all(context.tokens.contentGap),
        child: Center(
          child: NoticeBanner(
            text: StringManager.cameraDenied.tr,
            tone: CardTone.failed,
          ),
        ),
      ),
    );
  }
}
