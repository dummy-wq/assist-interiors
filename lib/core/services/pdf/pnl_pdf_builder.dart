import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'pdf_file_utils.dart';
import 'pdf_widgets.dart';

class _ProjectPnlBucket {
  final String key;
  final String name;
  final String client;
  final String budgetLabel;
  final String completionLabel;
  final bool isOverhead;

  double invoiced = 0.0;
  double settled = 0.0;
  double outstanding = 0.0;
  int invoiceCount = 0;
  double totalExpenses = 0.0;
  final Map<String, ({String vendor, String category, double amount})>
  expenseBreakdown = {};

  _ProjectPnlBucket({
    required this.key,
    required this.name,
    required this.client,
    required this.budgetLabel,
    required this.completionLabel,
    this.isOverhead = false,
  });

  double get netProfit => invoiced - totalExpenses;
  double get marginPct => invoiced > 0 ? (netProfit / invoiced) * 100 : 0.0;
}

/// Generates an executive Profit & Loss statement PDF segmented by project.
class PnlPdfBuilder {
  PnlPdfBuilder._();

  static const String _unassignedKey = '__studio_overhead__';

  static String _resolveCompletion(Map<String, dynamic> p) {
    final stages = p['stages'];
    if (stages is List && stages.isNotEmpty) {
      final done = stages.where((s) => s is Map && s['isDone'] == true).length;
      return '${((done / stages.length) * 100).round()}%';
    }
    if (p['progress'] is num) {
      final num raw = p['progress'] as num;
      final pct = raw > 1.0 ? raw.round() : (raw * 100).round();
      return '$pct%';
    }
    final str = p['progress']?.toString().trim() ?? '';
    return str.isNotEmpty ? str : '0%';
  }

  static String _matchProjectKey(
    Map<String, dynamic> record,
    Map<String, String> byId,
    Map<String, String> byNameLower,
  ) {
    final rawId = (record['projectId'] ?? '').toString().trim();
    if (rawId.isNotEmpty && byId.containsKey(rawId)) {
      return byId[rawId]!;
    }
    final rawName = (record['project'] ?? record['projectName'] ?? '')
        .toString()
        .trim()
        .toLowerCase();
    if (rawName.isNotEmpty && byNameLower.containsKey(rawName)) {
      return byNameLower[rawName]!;
    }
    return _unassignedKey;
  }

  static Future<Uint8List> build({
    required List<Map<String, dynamic>> projects,
    required List<Map<String, dynamic>> invoices,
    required List<Map<String, dynamic>> expenses,
  }) async {
    final pdf = pw.Document();

    // 1. Initialize one bucket per project
    final buckets = <String, _ProjectPnlBucket>{};
    final byId = <String, String>{};
    final byNameLower = <String, String>{};

    for (int i = 0; i < projects.length; i++) {
      final p = projects[i];
      final rawId = (p['id'] ?? '').toString().trim();
      final name = (p['name'] ?? 'Turnkey Site').toString().trim();
      final key = rawId.isNotEmpty ? 'id:$rawId' : 'idx:$i';
      final client = (p['client'] ?? 'Client').toString().trim();
      final budgetLabel =
          (p['budget']?.toString().trim().isNotEmpty == true)
              ? p['budget'].toString().replaceAll('₹', 'INR')
              : 'INR 0';

      buckets[key] = _ProjectPnlBucket(
        key: key,
        name: name.isNotEmpty ? name : 'Turnkey Site',
        client: client.isNotEmpty ? client : 'Client',
        budgetLabel: budgetLabel,
        completionLabel: _resolveCompletion(p),
      );
      if (rawId.isNotEmpty) byId[rawId] = key;
      if (name.isNotEmpty) byNameLower[name.toLowerCase()] = key;
    }

    final overheadBucket = _ProjectPnlBucket(
      key: _unassignedKey,
      name: 'Unassigned / Studio Overhead',
      client: 'General Studio',
      budgetLabel: '-',
      completionLabel: '-',
      isOverhead: true,
    );

    _ProjectPnlBucket bucketFor(Map<String, dynamic> record) {
      final k = _matchProjectKey(record, byId, byNameLower);
      return k == _unassignedKey ? overheadBucket : buckets[k]!;
    }

    // 2. Bucket invoices and compute totals
    double totalInvoiced = 0.0;
    double totalOverdue = 0.0;

    for (final inv in invoices) {
      final amt = PdfFileUtils.parseAmount(inv['amount']?.toString());
      final st = inv['status']?.toString().toLowerCase() ?? '';
      final isSettled = st.contains('settled') || st.contains('paid');
      final b = bucketFor(inv);

      b.invoiced += amt;
      b.invoiceCount++;
      if (isSettled) {
        b.settled += amt;
      } else {
        b.outstanding += amt;
        totalOverdue += amt;
      }
      totalInvoiced += amt;
    }

    // 3. Bucket expenses by project -> (vendor, category)
    double totalDirectExpenses = 0.0;

    for (final exp in expenses) {
      final amt = PdfFileUtils.parseAmount(exp['amount']?.toString());
      final b = bucketFor(exp);
      b.totalExpenses += amt;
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
      final expKey = '$vendor||$cat';
      final existing = b.expenseBreakdown[expKey];
      b.expenseBreakdown[expKey] = (
        vendor: vendor,
        category: cat,
        amount: (existing?.amount ?? 0.0) + amt,
      );
    }

    final orderedBuckets = <_ProjectPnlBucket>[
      ...buckets.values,
      if (overheadBucket.invoiced > 0 || overheadBucket.totalExpenses > 0)
        overheadBucket,
    ];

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
                'Assist Interiors PMS | Financial Statement',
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
                    'Executive Financial Statement & Project-Wise Profit & Loss',
                    style: const pw.TextStyle(
                      fontSize: 9,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.grey700,
                    ),
                  ),
                ],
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
                'Projects Covered: ${projects.length}',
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

          // Studio-wide KPI Summary Cards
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
                  grossProfit >= 0 ? PdfColors.green900 : PdfColors.red900,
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

          // Section 1: Project-Wise Profit & Loss Summary
          pw.Text(
            '1. PROJECT-WISE PROFIT & LOSS SUMMARY',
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
              1: const pw.FlexColumnWidth(1.4),
              2: const pw.FlexColumnWidth(1.5),
              3: const pw.FlexColumnWidth(1.5),
              4: const pw.FlexColumnWidth(1.5),
              5: const pw.FlexColumnWidth(1.0),
            },
            children: [
              pw.TableRow(
                decoration: const pw.BoxDecoration(
                  color: PdfColors.blueGrey800,
                ),
                children: [
                  PdfWidgets.tableHeaderCell('Project / Client'),
                  PdfWidgets.tableHeaderCell(
                    'Budget',
                    align: pw.TextAlign.right,
                  ),
                  PdfWidgets.tableHeaderCell(
                    'Billed (Rev.)',
                    align: pw.TextAlign.right,
                  ),
                  PdfWidgets.tableHeaderCell(
                    'Expenses',
                    align: pw.TextAlign.right,
                  ),
                  PdfWidgets.tableHeaderCell(
                    'Net Profit',
                    align: pw.TextAlign.right,
                  ),
                  PdfWidgets.tableHeaderCell(
                    'Margin',
                    align: pw.TextAlign.center,
                  ),
                ],
              ),
              ...orderedBuckets.map((b) {
                return pw.TableRow(
                  children: [
                    PdfWidgets.tableCell('${b.name}\n(${b.client})'),
                    PdfWidgets.tableCell(
                      b.budgetLabel,
                      align: pw.TextAlign.right,
                    ),
                    PdfWidgets.tableCell(
                      PdfFileUtils.formatInr(b.invoiced),
                      align: pw.TextAlign.right,
                    ),
                    PdfWidgets.tableCell(
                      PdfFileUtils.formatInr(b.totalExpenses),
                      align: pw.TextAlign.right,
                    ),
                    PdfWidgets.tableCell(
                      PdfFileUtils.formatInr(b.netProfit),
                      align: pw.TextAlign.right,
                    ),
                    PdfWidgets.tableCell(
                      b.invoiced > 0
                          ? '${b.marginPct.toStringAsFixed(1)}%'
                          : '-',
                      align: pw.TextAlign.center,
                    ),
                  ],
                );
              }),
              // Reconciled Studio Totals row
              pw.TableRow(
                decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                children: [
                  PdfWidgets.tableCell('TOTAL (ALL PROJECTS)'),
                  PdfWidgets.tableCell('-', align: pw.TextAlign.right),
                  PdfWidgets.tableCell(
                    PdfFileUtils.formatInr(totalInvoiced),
                    align: pw.TextAlign.right,
                  ),
                  PdfWidgets.tableCell(
                    PdfFileUtils.formatInr(totalDirectExpenses),
                    align: pw.TextAlign.right,
                  ),
                  PdfWidgets.tableCell(
                    PdfFileUtils.formatInr(grossProfit),
                    align: pw.TextAlign.right,
                  ),
                  PdfWidgets.tableCell(
                    '${profitMargin.toStringAsFixed(1)}%',
                    align: pw.TextAlign.center,
                  ),
                ],
              ),
            ],
          ),

          pw.SizedBox(height: 16),

          // Section 2: Segmented Expenses & Revenue Breakdown Per Project
          pw.Text(
            '2. EXPENSES & REVENUE BREAKDOWN PER PROJECT',
            style: const pw.TextStyle(
              fontSize: 10,
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.blueGrey800,
            ),
          ),
          pw.SizedBox(height: 8),

          if (orderedBuckets.isEmpty)
            pw.Text(
              'No project financial records available.',
              style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
            ),

          ...orderedBuckets.map((b) {
            return pw.Container(
              margin: const pw.EdgeInsets.only(bottom: 12),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                children: [
                  // Project header banner
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: const pw.BoxDecoration(
                      color: PdfColors.blueGrey900,
                      borderRadius: pw.BorderRadius.only(
                        topLeft: pw.Radius.circular(3),
                        topRight: pw.Radius.circular(3),
                      ),
                    ),
                    child: pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Expanded(
                          child: pw.Text(
                            b.isOverhead
                                ? b.name
                                : '${b.name}  |  ${b.client}  |  ${b.completionLabel} Done',
                            style: const pw.TextStyle(
                              fontSize: 8.5,
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColors.white,
                            ),
                          ),
                        ),
                        pw.Text(
                          'Rev: ${PdfFileUtils.formatInr(b.invoiced)}   Exp: ${PdfFileUtils.formatInr(b.totalExpenses)}   Net: ${PdfFileUtils.formatInr(b.netProfit)}',
                          style: const pw.TextStyle(
                            fontSize: 7.5,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.white,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Per-project direct expenses table
                  pw.Table(
                    border: pw.TableBorder.all(
                      color: PdfColors.grey300,
                      width: 0.5,
                    ),
                    columnWidths: {
                      0: const pw.FlexColumnWidth(2.6),
                      1: const pw.FlexColumnWidth(2.4),
                      2: const pw.FlexColumnWidth(1.8),
                      3: const pw.FlexColumnWidth(1.4),
                    },
                    children: [
                      pw.TableRow(
                        decoration: const pw.BoxDecoration(
                          color: PdfColors.grey100,
                        ),
                        children: [
                          PdfWidgets.tableCell('Vendor'),
                          PdfWidgets.tableCell('Disbursement Category'),
                          PdfWidgets.tableCell(
                            'Disbursed Amount',
                            align: pw.TextAlign.right,
                          ),
                          PdfWidgets.tableCell(
                            'Share of Project',
                            align: pw.TextAlign.center,
                          ),
                        ],
                      ),
                      if (b.expenseBreakdown.isEmpty)
                        pw.TableRow(
                          children: [
                            PdfWidgets.tableCell('No expenses recorded'),
                            PdfWidgets.tableCell('-'),
                            PdfWidgets.tableCell(
                              'INR 0',
                              align: pw.TextAlign.right,
                            ),
                            PdfWidgets.tableCell(
                              '-',
                              align: pw.TextAlign.center,
                            ),
                          ],
                        )
                      else
                        ...b.expenseBreakdown.values.map((entry) {
                          final share = b.totalExpenses > 0
                              ? (entry.amount / b.totalExpenses * 100)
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

                  // Per-project billing/receivables strip
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: const pw.BoxDecoration(
                      color: PdfColors.grey50,
                      border: pw.Border(
                        left: pw.BorderSide(
                          color: PdfColors.grey300,
                          width: 0.5,
                        ),
                        right: pw.BorderSide(
                          color: PdfColors.grey300,
                          width: 0.5,
                        ),
                        bottom: pw.BorderSide(
                          color: PdfColors.grey300,
                          width: 0.5,
                        ),
                      ),
                    ),
                    child: pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Text(
                          'Invoices: ${b.invoiceCount}  |  Settled: ${PdfFileUtils.formatInr(b.settled)}  |  Outstanding: ${PdfFileUtils.formatInr(b.outstanding)}',
                          style: const pw.TextStyle(
                            fontSize: 7,
                            color: PdfColors.grey800,
                          ),
                        ),
                        pw.Text(
                          b.invoiced > 0
                              ? 'Project Margin: ${b.marginPct.toStringAsFixed(1)}%'
                              : 'Project Margin: -',
                          style: const pw.TextStyle(
                            fontSize: 7,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.blueGrey900,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }),

          pw.SizedBox(height: 12),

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
