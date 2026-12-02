import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../../utils/app_notification.dart';
import '../../utils/currency_utils.dart';
import 'pdf_platform.dart';

export 'pdf_platform.dart' show PdfPlatform, PdfSaveOutcome;

/// Utilities for currency formatting, amount parsing, and cross-platform PDF file operations.
class PdfFileUtils {
  PdfFileUtils._();

  /// Sanitizes arbitrary text so standard Type1 PDF fonts (Helvetica / Courier)
  /// never encounter unsupported Unicode glyphs (such as ₹, •, narrow no-break spaces).
  static String sanitizeText(dynamic raw) {
    if (raw == null) return '';
    final replaced = raw
        .toString()
        .replaceAll('₹', 'INR ')
        .replaceAll('\u202F', ' ')
        .replaceAll('\u00A0', ' ')
        .replaceAll('•', '|')
        .replaceAll('—', '-')
        .replaceAll('–', '-')
        .replaceAll('✓', '[OK]')
        .replaceAll(RegExp(r' {2,}'), ' ');
    final sb = StringBuffer();
    for (final codeUnit in replaced.codeUnits) {
      if (codeUnit == 10 ||
          codeUnit == 13 ||
          codeUnit == 9 ||
          (codeUnit >= 32 && codeUnit <= 126)) {
        sb.writeCharCode(codeUnit);
      }
    }
    return sb.toString();
  }

  /// Converts a human-readable document title (such as "Executive Financial & P&L Statement")
  /// into a clean cross-platform `.pdf` filename.
  static String sanitizeFileName(String rawTitle) {
    final normalized = rawTitle
        .trim()
        .replaceAll(RegExp(r'P\s*&\s*L', caseSensitive: false), 'PnL')
        .replaceAll('&', 'and')
        .replaceAll(RegExp(r'[^\w\.-]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final base = normalized.isEmpty ? 'Studio_Document' : normalized;
    return base.toLowerCase().endsWith('.pdf') ? base : '$base.pdf';
  }

  /// Formats currency safely for standard PDF Helvetica font (avoiding unicode symbol crashes).
  static String formatInr(num amount) =>
      sanitizeText(CurrencyUtils.formatInr(amount, symbol: 'INR '));

  /// Parses raw strings like "₹ 3,50,000" or "450000" into a safe double.
  static double parseAmount(String? raw) => CurrencyUtils.parseDouble(raw);

  /// Saves generated PDF [bytes] to the user's Downloads location across Web, Android, iOS, and Desktop.
  static Future<PdfSaveOutcome> savePdfToDownloads({
    required Uint8List bytes,
    required String fileName,
  }) {
    final cleanName = sanitizeFileName(fileName);
    return PdfPlatform.saveToDownloads(bytes: bytes, fileName: cleanName);
  }

  /// Opens generated PDF [bytes] in the browser's PDF tab (Web), native PDF reader (Android/iOS),
  /// or default desktop PDF viewer (Linux/macOS/Windows).
  static Future<bool> openPdfInViewer({
    required Uint8List bytes,
    required String fileName,
    String? existingFilePath,
  }) {
    final cleanName = sanitizeFileName(fileName);
    return PdfPlatform.openInViewer(
      bytes: bytes,
      fileName: cleanName,
      existingFilePath: existingFilePath,
    );
  }

  /// Displays a floating notification indicating the PDF was saved to Downloads,
  /// equipped with an OPEN action button.
  static void showExportSuccessSnackBar(
    BuildContext context, {
    required String displayLocation,
    required Uint8List bytes,
    required String fileName,
    String? filePath,
  }) {
    AppNotification.show(
      context,
      message: 'Saved to $displayLocation',
      backgroundColor: AppColors.success,
      showCloseIcon: true,
      closeIconColor: Colors.white,
      content: Row(
        children: [
          const Icon(
            Icons.check_circle_outline_rounded,
            color: Colors.white,
            size: 18,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Saved to $displayLocation',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
      action: SnackBarAction(
        textColor: Colors.white,
        label: 'OPEN',
        onPressed: () {
          unawaited(
            openPdfInViewer(
              bytes: bytes,
              fileName: fileName,
              existingFilePath: filePath,
            ),
          );
        },
      ),
    );
  }
}
