import 'dart:typed_data';

import 'pdf_platform_model.dart';

Future<PdfSaveOutcome> platformSavePdfToDownloads({
  required Uint8List bytes,
  required String fileName,
}) async {
  return const PdfSaveOutcome(
    saved: false,
    errorMessage: 'PDF downloads are not supported on this platform.',
  );
}

Future<bool> platformOpenPdfInViewer({
  required Uint8List bytes,
  required String fileName,
  String? existingFilePath,
}) async {
  return false;
}
