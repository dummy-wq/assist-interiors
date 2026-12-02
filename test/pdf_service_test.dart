import 'dart:typed_data';

import 'package:assist_interiors_dashboard/core/services/pdf_service.dart';
import 'package:assist_interiors_dashboard/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    PdfPlatform.debugSaveOverride = null;
    PdfPlatform.debugOpenOverride = null;
  });

  group('PdfService Tests', () {
    test('generateInvoicePdf produces non-empty valid PDF byte data', () async {
      final sampleInvoice = {
        'id': 'INV-2024-884',
        'client': 'Prestige Golfshire Villa 14',
        'date': '12 Oct 2026',
        'amount': '₹ 4,75,000',
        'status': 'Payment Pending',
      };

      final bytes = await PdfService.generateInvoicePdf(sampleInvoice);

      expect(bytes, isNotNull);
      expect(bytes.length, greaterThan(500));
      final header = String.fromCharCodes(bytes.take(5));
      expect(header, equals('%PDF-'));
    });

    test(
      'generateProfitLossPdf produces non-empty valid PDF document',
      () async {
        final projects = [
          {
            'id': 'PRJ-1',
            'name': 'Sobha City Penthouse',
            'client': 'Siddharth V.',
            'budget': '₹ 75,00,000',
            'progress': 0.65,
          },
        ];

        final invoices = [
          {
            'id': 'INV-101',
            'client': 'Siddharth V.',
            'date': '01 Oct 2026',
            'amount': '₹ 25,00,000',
            'status': 'Settled',
          },
          {
            'id': 'INV-102',
            'client': 'Siddharth V.',
            'date': '10 Oct 2026',
            'amount': '₹ 15,00,000',
            'status': 'Payment Pending',
          },
        ];

        final expenses = [
          {
            'id': 'EXP-1',
            'title': 'Teak Veneer Sheets Batch #4',
            'project': 'Sobha City Penthouse',
            'category': 'Modular Woodwork & Veneers',
            'amount': '₹ 4,80,000',
            'date': '05 Oct 2026',
          },
        ];

        final bytes = await PdfService.generateProfitLossPdf(
          projects: projects,
          invoices: invoices,
          expenses: expenses,
        );

        expect(bytes, isNotNull);
        expect(bytes.length, greaterThan(500));
        final header = String.fromCharCodes(bytes.take(5));
        expect(header, equals('%PDF-'));
      },
    );

    test('parseAmount parses both formatted and raw values cleanly', () {
      expect(PdfService.parseAmount('₹ 3,50,000'), equals(350000.0));
      expect(PdfService.parseAmount('45000'), equals(45000.0));
      expect(PdfService.parseAmount('₹ 1,25,00,000'), equals(12500000.0));
      expect(PdfService.parseAmount(null), equals(0.0));
    });

    test('formatInr produces formatted INR strings safely', () {
      final str = PdfService.formatInr(350000);
      expect(str, contains('3,50,000'));
      expect(str, contains('INR'));
    });

    test('sanitizeFileName normalizes P&L and special characters cleanly', () {
      expect(
        PdfFileUtils.sanitizeFileName('Executive Financial & P&L Statement'),
        equals('Executive_Financial_and_PnL_Statement.pdf'),
      );
    });
  });

  group('PdfPreviewDialog Alignment & Actions Tests', () {
    final samplePdfBytes = Uint8List.fromList(
      '%PDF-1.4 sample test data'.codeUnits,
    );

    testWidgets(
      'Desktop P&L dialog aligns Save, Open in Viewer, and Close buttons identically and executes both actions',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 860);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        String? savedFileName;
        Uint8List? savedBytes;
        String? openedFileName;
        Uint8List? openedBytes;

        PdfPlatform.debugSaveOverride =
            ({required Uint8List bytes, required String fileName}) async {
              savedFileName = fileName;
              savedBytes = bytes;
              return PdfSaveOutcome(
                saved: true,
                displayLocation: 'Downloads/$fileName',
                filePath: '/tmp/$fileName',
              );
            };

        PdfPlatform.debugOpenOverride =
            ({
              required Uint8List bytes,
              required String fileName,
              String? existingFilePath,
            }) async {
              openedFileName = fileName;
              openedBytes = bytes;
              return true;
            };

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () => PdfService.showPdfViewer(
                    context,
                    title: 'Executive Financial & P&L Statement',
                    documentBuilder: () async => samplePdfBytes,
                  ),
                  child: const Text('Open P&L'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open P&L'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        final saveFinder = find
            .byKey(const Key('pdf_save_downloads_btn'))
            .first;
        final openFinder = find.byKey(const Key('pdf_open_viewer_btn')).first;
        final closeFinder = find.byKey(const Key('pdf_close_btn'));

        final saveRect = tester.getRect(saveFinder);
        final openRect = tester.getRect(openFinder);
        final closeRect = tester.getRect(closeFinder);

        expect(saveRect.height, equals(AppSizes.topActionButtonSize));
        expect(openRect.height, equals(AppSizes.topActionButtonSize));
        expect(closeRect.height, equals(AppSizes.topActionButtonSize));
        expect(closeRect.width, equals(AppSizes.topActionButtonSize));
        expect(saveRect.top, closeTo(openRect.top, 0.01));
        expect(saveRect.bottom, closeTo(openRect.bottom, 0.01));
        expect(saveRect.top, closeTo(closeRect.top, 0.01));
        expect(saveRect.bottom, closeTo(closeRect.bottom, 0.01));

        // Tap Save to Downloads
        await tester.tap(saveFinder);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(
          savedFileName,
          equals('Executive_Financial_and_PnL_Statement.pdf'),
        );
        expect(savedBytes, equals(samplePdfBytes));
        expect(find.text('Saved to Downloads'), findsWidgets);

        // Post-save button retains exact same vertical alignment
        final postSaveRect = tester.getRect(saveFinder);
        expect(postSaveRect.top, closeTo(openRect.top, 0.01));
        expect(postSaveRect.bottom, closeTo(openRect.bottom, 0.01));

        // Tap Open in Viewer
        await tester.tap(openFinder);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));

        expect(
          openedFileName,
          equals('Executive_Financial_and_PnL_Statement.pdf'),
        );
        expect(openedBytes, equals(samplePdfBytes));
      },
    );

    testWidgets(
      'Mobile P&L dialog aligns compact action row without overflow and falls back to full-screen viewer when external viewer is unavailable',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        PdfPlatform.debugOpenOverride =
            ({
              required Uint8List bytes,
              required String fileName,
              String? existingFilePath,
            }) async {
              return false;
            };

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () => PdfService.showPdfViewer(
                    context,
                    title: 'Executive Financial & P&L Statement',
                    documentBuilder: () async => samplePdfBytes,
                  ),
                  child: const Text('Open Mobile P&L'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open Mobile P&L'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        expect(tester.takeException(), isNull);

        final saveFinder = find
            .byKey(const Key('pdf_save_downloads_btn'))
            .first;
        final openFinder = find.byKey(const Key('pdf_open_viewer_btn')).first;

        final saveRect = tester.getRect(saveFinder);
        final openRect = tester.getRect(openFinder);

        expect(saveRect.top, closeTo(openRect.top, 0.01));
        expect(saveRect.bottom, closeTo(openRect.bottom, 0.01));
        expect(saveRect.width, closeTo(openRect.width, 0.5));

        await tester.tap(openFinder);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));

        expect(
          find.byKey(const Key('pdf_fullscreen_viewer_dialog')),
          findsOneWidget,
        );
      },
    );
  });
}
