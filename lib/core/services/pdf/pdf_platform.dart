import 'package:flutter/foundation.dart';

import 'pdf_platform_model.dart';
import 'pdf_platform_stub.dart'
    if (dart.library.js_interop) 'pdf_platform_web.dart'
    if (dart.library.io) 'pdf_platform_io.dart';

export 'pdf_platform_model.dart';

typedef PdfSaveHandler = Future<PdfSaveOutcome> Function({
  required Uint8List bytes,
  required String fileName,
});

typedef PdfOpenHandler = Future<bool> Function({
  required Uint8List bytes,
  required String fileName,
  String? existingFilePath,
});

/// Cross-platform bridge for saving PDFs to Downloads and opening them in a system/browser viewer.
class PdfPlatform {
  PdfPlatform._();

  @visibleForTesting
  static PdfSaveHandler? debugSaveOverride;

  @visibleForTesting
  static PdfOpenHandler? debugOpenOverride;

  static Future<PdfSaveOutcome> saveToDownloads({
    required Uint8List bytes,
    required String fileName,
  }) {
    final override = debugSaveOverride;
    if (override != null) {
      return override(bytes: bytes, fileName: fileName);
    }
    return platformSavePdfToDownloads(bytes: bytes, fileName: fileName);
  }

  static Future<bool> openInViewer({
    required Uint8List bytes,
    required String fileName,
    String? existingFilePath,
  }) {
    final override = debugOpenOverride;
    if (override != null) {
      return override(
        bytes: bytes,
        fileName: fileName,
        existingFilePath: existingFilePath,
      );
    }
    return platformOpenPdfInViewer(
      bytes: bytes,
      fileName: fileName,
      existingFilePath: existingFilePath,
    );
  }
}
