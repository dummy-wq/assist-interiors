import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:printing/printing.dart';

import 'pdf_platform_model.dart';

String _createPdfBlobUrl(Uint8List bytes) {
  final parts = <JSAny>[bytes.toJS].toJS;
  final options = JSObject()..setProperty('type'.toJS, 'application/pdf'.toJS);
  final blobCtor = globalContext.getProperty<JSFunction>('Blob'.toJS);
  final blob = blobCtor.callAsConstructor<JSObject>(parts, options);
  final urlObj = globalContext.getProperty<JSObject>('URL'.toJS);
  return urlObj.callMethod<JSString>('createObjectURL'.toJS, blob).toDart;
}

void _revokeBlobUrlLater(String blobUrl, Duration delay) {
  Timer(delay, () {
    try {
      final urlObj = globalContext.getProperty<JSObject>('URL'.toJS);
      urlObj.callMethod<JSAny?>('revokeObjectURL'.toJS, blobUrl.toJS);
    } catch (_) {}
  });
}

void _clickHiddenAnchor({
  required String href,
  String? downloadName,
  String? target,
}) {
  final doc = globalContext.getProperty<JSObject>('document'.toJS);
  final anchor = doc.callMethod<JSObject>('createElement'.toJS, 'a'.toJS);
  anchor.setProperty('href'.toJS, href.toJS);
  anchor.setProperty('style'.toJS, 'display: none'.toJS);
  if (downloadName != null) {
    anchor.setProperty('download'.toJS, downloadName.toJS);
  }
  if (target != null) {
    anchor.setProperty('target'.toJS, target.toJS);
  }
  final body = doc.getProperty<JSObject?>('body'.toJS);
  body?.callMethod<JSAny?>('appendChild'.toJS, anchor);
  anchor.callMethod<JSAny?>('click'.toJS);
  anchor.callMethod<JSAny?>('remove'.toJS);
}

Future<PdfSaveOutcome> platformSavePdfToDownloads({
  required Uint8List bytes,
  required String fileName,
}) async {
  try {
    final blobUrl = _createPdfBlobUrl(bytes);
    _clickHiddenAnchor(href: blobUrl, downloadName: fileName);
    _revokeBlobUrlLater(blobUrl, const Duration(minutes: 2));
    return PdfSaveOutcome(saved: true, displayLocation: 'Downloads/$fileName');
  } catch (_) {
    try {
      final shared = await Printing.sharePdf(bytes: bytes, filename: fileName);
      if (shared) {
        return PdfSaveOutcome(
          saved: true,
          displayLocation: 'Downloads/$fileName',
        );
      }
    } catch (_) {}
    return const PdfSaveOutcome(
      saved: false,
      errorMessage: 'Browser blocked automatic PDF download.',
    );
  }
}

Future<bool> platformOpenPdfInViewer({
  required Uint8List bytes,
  required String fileName,
  String? existingFilePath,
}) async {
  try {
    final blobUrl = _createPdfBlobUrl(bytes);
    _clickHiddenAnchor(href: blobUrl, target: '_blank');
    _revokeBlobUrlLater(blobUrl, const Duration(minutes: 5));
    return true;
  } catch (_) {
    try {
      return await Printing.layoutPdf(
        name: fileName,
        onLayout: (_) async => bytes,
      );
    } catch (_) {
      return false;
    }
  }
}
