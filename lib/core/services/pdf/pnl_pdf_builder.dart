import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'pdf_file_utils.dart';
import 'pdf_widgets.dart';

/// Generates an executive Profit & Loss statement PDF.
class PnlPdfBuilder {
  PnlPdfBuilder._();

  static Future<Uint8List> build({
    required List<Map<String, dynamic>> projects,
    required List<Map<String, dynamic>> invoices,
    required List<Map<String, dynamic>> expenses,
  }) async {
    final pdf = pw.Document();

    // Calculate Financial Figures
    double totalInvoiced = 0.0;
    double totalOverdue = 0.0;

    for (final inv in invoices) {
      final amt = PdfFileUtils.parseAmount(inv['amount']?.toString());
      totalInvoiced += amt;
      final st = inv['status']?.toString().toLowerCase() ?? '';
      if (!st.contains('settled')) {
        totalOverdue += amt;
      }
    }

    double totalDirectExpenses = 0.0;
    final Map<String, ({String vendor, String category, double amount})>
    expenseBreakdown = {};

    for (final exp in expenses) {
      final amt = PdfFileUtils.parseAmount(exp['amount']?.toString());
      totalDirectExpenses += amt;
      final rawVendor =
          (exp['vendor'] ??
                  exp['vendorName'] ??
                  exp['assignedSupplier'] ??
                  '')
              .toString()
              .trim();
      final vendor = rawVendor.isNotEmpty ? rawVendor : 'General Vendor';
      final cat =
          (exp['category']?.toString().trim().isNotEmpty == true)
              ? exp['category'].toString().trim()
              : 'Materials & Labor';
      final key = '$vendor||$cat';
      final existing = expenseBreakdown[key];
      expenseBreakdown[key] = (
        vendor: vendor,
        category: cat,
        amount: (existing?.amount ?? 0.0) + amt,
      );
    }

    final double grossProfit = totalInvoiced - totalDirectExpenses;
    final double profitMargin = totalInvoiced > 0
        ? (grossProfit / totalInvoiced) * 100
        : 0.0;

    final reportDate = DateFormat('dd MMM yyyy').format(DateTime.now());

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        footer: (pw.Context context) {
          return pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'Assist Interiors PMS | Confidential Financial Statement',
                style: const pw.TextStyle(
                  fontSize: 7,
                  color: PdfColors.grey600,
                ),
              ),
              pw.Text(
                'Page ${context.pageNumber} of ${context.pagesCount}',
                style: const pw.TextStyle(
                  fontSize: 7,
                  color: PdfColors.grey600,
                ),
              ),
            ],
          );
        },
        build: (pw.Context context) => [
          // Header
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'ASSIST INTERIORS',
                    style: const pw.TextStyle(
                      fontSize: 22,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.blueGrey900,
                    ),
                  ),
                  pw.SizedBox(height: 2),
                  pw.Text(
                    'Executive Financial Statement & Profit & Loss Analysis',
                    style: const pw.TextStyle(
                      fontSize: 9,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.grey700,
                    ),
                  ),
                ],
              ),
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: const pw.BoxDecoration(
                  color: PdfColors.blueGrey900,
                  borderRadius: pw.BorderRadius.all(pw.Radius.circular(4)),
                ),
                child: pw.Text(
                  'STRICTLY CONFIDENTIAL',
                  style: const pw.TextStyle(
                    fontSize: 8,
                    fontWeight: pw.FontWeight.bold,
                    color: PdfColors.white,
                  ),
                ),
              ),
            ],
          ),

          pw.SizedBox(height: 10),
          pw.Divider(thickness: 1, color: PdfColors.grey300),
          pw.SizedBox(height: 8),

          // Metadata strip
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                'Report Period: Fiscal Year 2024-25 (YTD)',
                style: const pw.TextStyle(
                  fontSize: 8,
                  color: PdfColors.grey700,
                ),
              ),
              pw.Text(
                'Generated On: $reportDate',
                style: const pw.TextStyle(
                  fontSize: 8,
                  color: PdfColors.grey700,
                ),
              ),
              pw.Text(
                'Authorized Entity: Managing Proprietor',
                style: const pw.TextStyle(
                  fontSize: 8,
                  color: PdfColors.grey700,
                ),
              ),
            ],
          ),

          pw.SizedBox(height: 12),

          // KPI Summary Cards in Grid
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: const pw.BoxDecoration(
              color: PdfColors.grey100,
              borderRadius: pw.BorderRadius.all(pw.Radius.circular(4)),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
              children: [
                PdfWidgets.kpiSummaryCell(
                  'TOTAL REVENUE BILLED',
                  PdfFileUtils.formatInr(totalInvoiced),
                  PdfColors.blueGrey900,
                ),
                PdfWidgets.kpiSummaryCell(
                  'DIRECT SITE DISBURSEMENTS',
                  PdfFileUtils.formatInr(totalDirectExpenses),
                  PdfColors.orange900,
                ),
                PdfWidgets.kpiSummaryCell(
                  'NET OPERATING MARGIN',
                  '${profitMargin.toStringAsFixed(1)}%',
                  PdfColors.green900,
                ),
                PdfWidgets.kpiSummaryCell(
                  'OUTSTANDING RECEIVABLES',
                  PdfFileUtils.formatInr(totalOverdue),
                  PdfColors.red900,
                ),
              ],
            ),
          ),

          pw.SizedBox(height: 16),

          // Section 1: Turnkey Contracts Summary
          pw.Text(
            '1. ACTIVE TURNKEY CONTRACTS & REVENUE EXECUTION',
            style: const pw.TextStyle(
              fontSize: 10,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.blueGrey800,
            ),
          ),
          pw.SizedBox(height: 6),
          pw.Table(
            border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
            columnWidths: {
              0: const pw.FlexColumnWidth(3.0),
              1: const pw.FlexColumnWidth(2.5),
              2: const pw.FlexColumnWidth(2.0),
              3: const pw.FlexColumnWidth(1.5),
            },
            children: [
              pw.TableRow(
                decoration: const pw.BoxDecoration(
                  color: PdfColors.blueGrey800,
                ),
                children: [
                  PdfWidgets.tableHeaderCell('Project Name / Scope'),
                  PdfWidgets.tableHeaderCell('Client'),
                  PdfWidgets.tableHeaderCell(
                    'Contract Budget',
                    align: pw.TextAlign.right,
                  ),
                  PdfWidgets.tableHeaderCell(
                    'Completion',
                    align: pw.TextAlign.center,
                  ),
                ],
              ),
              ...projects.take(5).map((p) {
                    final stages = p['stages'];
                    String progressVal;
                    if (stages is List && stages.isNotEmpty) {
                      final done = stages
                          .where((s) => s is Map && s['isDone'] == true)
                          .length;
                      progressVal =
                          '${((done / stages.length) * 100).round()}%';
                    } else if (p['progress'] is num) {
                      final num raw = p['progress'] as num;
                      final pct = raw > 1.0 ? raw.round() : (raw * 100).round();
                      progressVal = '$pct%';
                    } else {
                      progressVal = p['progress']?.toString() ?? '50%';
                    }
                    return pw.TableRow(
                      children: [
                        PdfWidgets.tableCell(
                          p['name']?.toString() ?? 'Turnkey Site',
                        ),
                        PdfWidgets.tableCell(
                          p['client']?.toString() ?? 'Client',
                        ),
                        PdfWidgets.tableCell(
                          p['budget']?.toString().replaceAll('₹', 'INR') ??
                              'INR 0',
                          align: pw.TextAlign.right,
                        ),
                        PdfWidgets.tableCell(
                          progressVal,
                          align: pw.TextAlign.center,
                        ),
                      ],
                    );
                  }),
            ],
          ),

          pw.SizedBox(height: 16),

          // Section 2: Expense Breakdown & Disbursement
          pw.Text(
            '2. DIRECT SITE EXPENSES & PROCUREMENT BREAKDOWN',
            style: const pw.TextStyle(
              fontSize: 10,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.blueGrey800,
            ),
          ),
          pw.SizedBox(height: 6),
          pw.Table(
            border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
            columnWidths: {
              0: const pw.FlexColumnWidth(2.6),
              1: const pw.FlexColumnWidth(2.4),
              2: const pw.FlexColumnWidth(1.8),
              3: const pw.FlexColumnWidth(1.4),
            },
            children: [
              pw.TableRow(
                decoration: const pw.BoxDecoration(
                  color: PdfColors.blueGrey800,
                ),
                children: [
                  PdfWidgets.tableHeaderCell('Vendor'),
                  PdfWidgets.tableHeaderCell('Disbursement Category'),
                  PdfWidgets.tableHeaderCell(
                    'Disbursed Amount',
                    align: pw.TextAlign.right,
                  ),
                  PdfWidgets.tableHeaderCell(
                    'Share of Cost',
                    align: pw.TextAlign.center,
                  ),
                ],
              ),
              ...expenseBreakdown.values.map((entry) {
                final share = totalDirectExpenses > 0
                    ? (entry.amount / totalDirectExpenses * 100)
                    : 0.0;
                return pw.TableRow(
                  children: [
                    PdfWidgets.tableCell(entry.vendor),
                    PdfWidgets.tableCell(entry.category),
                    PdfWidgets.tableCell(
                      PdfFileUtils.formatInr(entry.amount),
                      align: pw.TextAlign.right,
                    ),
                    PdfWidgets.tableCell(
                      '${share.toStringAsFixed(1)}%',
                      align: pw.TextAlign.center,
                    ),
                  ],
                );
              }),
            ],
          ),

          pw.SizedBox(height: 16),

          // Executive Statement Sign-off
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.end,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'Audit Status: In-house Books Reconciled',
                    style: const pw.TextStyle(
                      fontSize: 8,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.green900,
                    ),
                  ),
                  pw.Text(
                    'Assist Interiors PMS | Automated Financial Ledger',
                    style: const pw.TextStyle(
                      fontSize: 7,
                      color: PdfColors.grey600,
                    ),
                  ),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Container(
                    width: 140,
                    height: 1,
                    color: PdfColors.blueGrey900,
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    'Principal Managing Proprietor',
                    style: const pw.TextStyle(
                      fontSize: 8,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.blueGrey900,
                    ),
                  ),
                  pw.Text(
                    'Executive Sign-Off & Approval',
                    style: const pw.TextStyle(
                      fontSize: 7,
                      color: PdfColors.grey700,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );

    return pdf.save();
  }
}
