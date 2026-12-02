import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';
import 'package:url_launcher/url_launcher.dart';

import 'pdf_platform_model.dart';

const MethodChannel _androidPdfChannel = MethodChannel(
  'assist_interiors/pdf_actions',
);

Directory _resolveDesktopDownloadsDirectory() {
  final xdgDownloads = Platform.environment['XDG_DOWNLOAD_DIR'];
  if (xdgDownloads != null && xdgDownloads.trim().isNotEmpty) {
    final dir = Directory(xdgDownloads.trim());
    if (dir.existsSync()) return dir;
  }

  final home =
      Platform.environment['HOME'] ?? Platform.environment['USERPROFILE'];
  if (home != null && home.trim().isNotEmpty) {
    final downloads = Directory(
      '${home.trim()}${Platform.pathSeparator}Downloads',
    );
    if (downloads.existsSync()) return downloads;

    final documents = Directory(
      '${home.trim()}${Platform.pathSeparator}Documents',
    );
    if (documents.existsSync()) return documents;
  }

  return Directory.systemTemp;
}

Future<String?> _writeTempPdfCopy(Uint8List bytes, String fileName) async {
  try {
    final dir = Directory(
      '${Directory.systemTemp.path}${Platform.pathSeparator}assist_interiors_pdfs',
    );
    if (!dir.existsSync()) {
      await dir.create(recursive: true);
    }
    final file = File('${dir.path}${Platform.pathSeparator}$fileName');
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  } catch (e) {
    debugPrint('Temp PDF write notice: $e');
    return null;
  }
}

Future<PdfSaveOutcome> platformSavePdfToDownloads({
  required Uint8List bytes,
  required String fileName,
}) async {
  if (Platform.isAndroid) {
    final tempPath = await _writeTempPdfCopy(bytes, fileName);
    try {
      final res = await _androidPdfChannel.invokeMapMethod<String, dynamic>(
        'saveToDownloads',
        {'fileName': fileName, 'bytes': bytes},
      );
      if (res != null) {
        final displayPath =
            (res['displayPath'] ?? res['path'] ?? 'Downloads/$fileName')
                .toString();
        final diskPath = res['path']?.toString() ?? tempPath;
        return PdfSaveOutcome(
          saved: true,
          displayLocation: displayPath,
          filePath: diskPath,
        );
      }
    } catch (e) {
      debugPrint('Android MediaStore Downloads fallback notice: $e');
    }

    try {
      final pickedUri = await FilePicker.saveFile(
        dialogTitle: 'Save PDF to Downloads',
        fileName: fileName,
        bytes: bytes,
        mimeType: 'application/pdf',
      );
      if (pickedUri == null) {
        return const PdfSaveOutcome(saved: false, canceled: true);
      }
      return PdfSaveOutcome(
        saved: true,
        displayLocation: 'Downloads/$fileName',
        filePath: tempPath,
      );
    } catch (e) {
      if (tempPath != null) {
        return PdfSaveOutcome(
          saved: true,
          displayLocation: tempPath,
          filePath: tempPath,
        );
      }
      return PdfSaveOutcome(saved: false, errorMessage: '$e');
    }
  }

  if (Platform.isIOS) {
    final tempPath = await _writeTempPdfCopy(bytes, fileName);
    try {
      final pickedUri = await FilePicker.saveFile(
        dialogTitle: 'Save PDF',
        fileName: fileName,
        bytes: bytes,
        mimeType: 'application/pdf',
      );
      if (pickedUri == null) {
        return const PdfSaveOutcome(saved: false, canceled: true);
      }
      return PdfSaveOutcome(
        saved: true,
        displayLocation: fileName,
        filePath: tempPath,
      );
    } catch (e) {
      try {
        final shared = await Printing.sharePdf(
          bytes: bytes,
          filename: fileName,
        );
        if (shared) {
          return PdfSaveOutcome(
            saved: true,
            displayLocation: fileName,
            filePath: tempPath,
          );
        }
      } catch (_) {}
      return PdfSaveOutcome(saved: false, errorMessage: '$e');
    }
  }

  // Desktop (Linux, macOS, Windows)
  try {
    final targetDir = _resolveDesktopDownloadsDirectory();
    final file = File('${targetDir.path}${Platform.pathSeparator}$fileName');
    await file.writeAsBytes(bytes, flush: true);
    return PdfSaveOutcome(
      saved: true,
      displayLocation: file.path,
      filePath: file.path,
    );
  } catch (e) {
    debugPrint('Direct desktop Downloads write fallback notice: $e');
    try {
      final pickedUri = await FilePicker.saveFile(
        dialogTitle: 'Save PDF to Downloads',
        fileName: fileName,
        bytes: bytes,
        mimeType: 'application/pdf',
      );
      if (pickedUri == null) {
        return const PdfSaveOutcome(saved: false, canceled: true);
      }
      final resolvedPath = pickedUri.scheme == 'file'
          ? pickedUri.toFilePath()
          : pickedUri.toString();
      return PdfSaveOutcome(
        saved: true,
        displayLocation: resolvedPath,
        filePath: pickedUri.scheme == 'file' ? resolvedPath : null,
      );
    } catch (pickerErr) {
      return PdfSaveOutcome(saved: false, errorMessage: '$pickerErr');
    }
  }
}

Future<bool> platformOpenPdfInViewer({
  required Uint8List bytes,
  required String fileName,
  String? existingFilePath,
}) async {
  if (Platform.isAndroid) {
    try {
      final opened = await _androidPdfChannel.invokeMethod<bool>(
        'openPdfViewer',
        {'fileName': fileName, 'bytes': bytes},
      );
      if (opened == true) return true;
    } catch (e) {
      debugPrint('Android PDF viewer intent fallback notice: $e');
    }
    try {
      return await Printing.layoutPdf(
        name: fileName,
        onLayout: (_) async => bytes,
      );
    } catch (_) {
      return false;
    }
  }

  if (Platform.isIOS) {
    try {
      return await Printing.layoutPdf(
        name: fileName,
        onLayout: (_) async => bytes,
      );
    } catch (_) {
      return false;
    }
  }

  String? targetPath = existingFilePath;
  if (targetPath == null ||
      targetPath.isEmpty ||
      !File(targetPath).existsSync()) {
    targetPath = await _writeTempPdfCopy(bytes, fileName);
  }
  if (targetPath == null) return false;

  try {
    if (Platform.isLinux) {
      await Process.start('xdg-open', [
        targetPath,
      ], mode: ProcessStartMode.detached);
      return true;
    }
    if (Platform.isMacOS) {
      await Process.start('open', [
        targetPath,
      ], mode: ProcessStartMode.detached);
      return true;
    }
    if (Platform.isWindows) {
      await Process.start('cmd', [
        '/c',
        'start',
        '',
        targetPath,
      ], mode: ProcessStartMode.detached);
      return true;
    }
  } catch (e) {
    debugPrint('Desktop process launch fallback notice: $e');
  }

  try {
    final uri = Uri.file(targetPath);
    if (await canLaunchUrl(uri)) {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  } catch (e) {
    debugPrint('url_launcher file fallback notice: $e');
  }
  return false;
}
