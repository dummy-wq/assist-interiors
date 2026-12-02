import 'dart:async';
import 'dart:convert';

import 'package:assist_interiors_dashboard/core/constants/app_constants.dart';
import 'package:assist_interiors_dashboard/core/services/pdf_service.dart';
import 'package:assist_interiors_dashboard/core/services/photo_archive_service.dart';
import 'package:assist_interiors_dashboard/core/services/storage_service.dart';
import 'package:assist_interiors_dashboard/core/utils/app_notification.dart';
import 'package:assist_interiors_dashboard/features/auth/state/auth_provider.dart';
import 'package:assist_interiors_dashboard/features/dashboard/views/main_dashboard_screen.dart';
import 'package:assist_interiors_dashboard/features/dashboard/views/studio_settings_archive_screen.dart';
import 'package:assist_interiors_dashboard/features/dashboard/widgets/mobile_action_sheets.dart';
import 'package:assist_interiors_dashboard/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'Full real-world project lifecycle across all 10 modules with zero mobile overflows',
    (tester) async {
      final overflowErrors = <String>[];
      final origOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        final msg = details.exceptionAsString();
        if (msg.contains('overflowed') || msg.contains('RenderFlex')) {
          overflowErrors.add(msg.split('\n').first);
        } else {
          origOnError?.call(details);
        }
      };
      addTearDown(() => FlutterError.onError = origOnError);

      SharedPreferences.setMockInitialValues({});
      await StorageService.init();
      await StorageService.clearAll();
      await StorageService.clearUsers();
      AppConstants.preExistingProjects.clear();
      MobileActionSheets.projectFilterNotifier.value = 'All';
      MainDashboardScreen.activeTabNotifier.value = 0;
      AppNotification.resetCooldown();

      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final auth = AuthProvider();
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: auth,
          child: const AssistInteriorsApp(),
        ),
      );
      await tester.pumpAndSettle();

      Future<void> verifyCompactSnackBarsAndClear() async {
        for (final sb in find.byType(SnackBar).evaluate()) {
          final rect = tester.getRect(find.byWidget(sb.widget));
          expect(
            rect.height,
            lessThanOrEqualTo(115.0),
            reason: 'SnackBar ballooned to ${rect.height}px tall!',
          );
        }
        final scaffoldEl = find.byType(Scaffold).evaluate().firstOrNull;
        if (scaffoldEl != null) {
          ScaffoldMessenger.maybeOf(scaffoldEl)?.clearSnackBars();
        }
        AppNotification.resetCooldown();
        await tester.pumpAndSettle();
      }

      Future<void> openMoreModule(String keyName) async {
        await verifyCompactSnackBarsAndClear();
        final navItems = find.descendant(
          of: find.byType(BottomNavigationBar),
          matching: find.byType(InkResponse),
        );
        await tester.tap(navItems.last);
        await tester.pumpAndSettle();
        final target = find.byKey(Key(keyName));
        expect(target, findsOneWidget, reason: 'Missing $keyName in More');
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      // 1. Auth & Team Bootstrap
      await tester.enterText(
        find.byKey(const Key('signup_name_field')),
        'Rajiv Mehta',
      );
      await tester.enterText(
        find.byKey(const Key('signup_email_field')),
        'rajiv@assistinteriors.in',
      );
      await tester.enterText(
        find.byKey(const Key('signup_phone_field')),
        '9810011223',
      );
      await tester.enterText(
        find.byKey(const Key('login_password_field')),
        'Proprietor#2026',
      );
      await tester.enterText(
        find.byKey(const Key('signup_confirm_password_field')),
        'Proprietor#2026',
      );
      await tester.ensureVisible(find.byKey(const Key('auth_submit_btn')));
      await tester.tap(find.byKey(const Key('auth_submit_btn')));
      await tester.pumpAndSettle();
      if (find.text('Skip').evaluate().isNotEmpty) {
        await tester.tap(find.text('Skip'));
        await tester.pumpAndSettle();
      }

      // Staff self-registration + approval
      await tester.tap(find.byKey(const Key('left_side_pane_btn')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('side_pane_sign_out_btn')),
      );
      await tester.tap(find.byKey(const Key('side_pane_sign_out_btn')));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Request Access'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('signup_name_field')),
        'Neha Kapoor',
      );
      await tester.enterText(
        find.byKey(const Key('signup_email_field')),
        'neha@assistinteriors.in',
      );
      await tester.enterText(
        find.byKey(const Key('signup_phone_field')),
        '9820044556',
      );
      await tester.enterText(
        find.byKey(const Key('login_password_field')),
        'NehaPass#2026',
      );
      await tester.enterText(
        find.byKey(const Key('signup_confirm_password_field')),
        'NehaPass#2026',
      );
      await tester.ensureVisible(find.byKey(const Key('auth_submit_btn')));
      await tester.tap(find.byKey(const Key('auth_submit_btn')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Back to Sign In'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const Key('login_identifier_field')),
        '9810011223',
      );
      await tester.enterText(
        find.byKey(const Key('login_password_field')),
        'Proprietor#2026',
      );
      await tester.tap(find.byKey(const Key('auth_submit_btn')));
      await tester.pumpAndSettle();
      if (find.text('Skip').evaluate().isNotEmpty) {
        await tester.tap(find.text('Skip'));
        await tester.pumpAndSettle();
      }

      await openMoreModule('more_sheet_module_team');
      await tester.tap(find.text('Neha Kapoor').first);
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(ElevatedButton, 'Approve Access').first,
      );
      await tester.pumpAndSettle();
      Navigator.of(
        tester.element(find.text('Executive Staff Access & Governance')),
      ).pop();
      await tester.pumpAndSettle();

      // 2. Sales Pipeline with custom budget & NO premature conversion
      await tester.tap(find.text('Sales').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('action_bar_add_lead')));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Client / Company Name'),
        'Meera & Vikram Singhania',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Phone Number'),
        '+91 98111 55443',
      );
      await tester.enterText(
        find.widgetWithText(
          TextField,
          'Project Scope (e.g. 4BHK Villa / 5000 sq ft)',
        ),
        'Oberoi Sky Gardens 24B - 4800 sq ft Turnkey',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Site Location / City'),
        'DLF Phase 5, Gurugram',
      );
      await tester.ensureVisible(find.text('Save Lead to Pipeline'));
      await tester.tap(find.text('Save Lead to Pipeline'));
      await tester.pumpAndSettle();

      // Stage-1 Lead must NOT prematurely create a project or invoice!
      expect(StorageService.getProjects(), isEmpty);
      expect(StorageService.getInvoices(), isEmpty);
      expect(StorageService.getLeads().first['isConverted'], isFalse);
      await verifyCompactSnackBarsAndClear();

      // Step through Lead -> Followup -> Site Visit -> BOQ -> Approve BOQ
      await tester.tap(find.textContaining('Next:').first);
      await tester.pumpAndSettle();
      await verifyCompactSnackBarsAndClear();
      await tester.tap(find.textContaining('Next:').first);
      await tester.pumpAndSettle();
      await verifyCompactSnackBarsAndClear();
      await tester.tap(find.textContaining('Next:').first);
      await tester.pumpAndSettle();
      await verifyCompactSnackBarsAndClear();
      expect(StorageService.getLeads().first['stage'], 'BOQ');

      await tester.tap(find.text('Approve BOQ'));
      await tester.pumpAndSettle();
      await verifyCompactSnackBarsAndClear();

      expect(StorageService.getProjects().length, 1);
      // 10% of default ₹ 25L (25,00,000) == ₹ 2,50,000!
      expect(StorageService.getInvoices().first['amount'], '₹ 2,50,000');
      // Auto-seeded core procurement must enter Pending Approval, NOT bypass it!
      expect(
        StorageService.getMaterialRequests().first['status'],
        'Pending Approval',
      );

      // 3. Projects: Rename cascade, visible sub-tabs on 412px, + Add Snag on mobile
      await tester.tap(find.text('Projects').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Project Options').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit Project Details'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Project Name'),
        'Oberoi Sky Gardens 24B',
      );
      final saveProjBtn = find.text('Save Changes');
      if (saveProjBtn.evaluate().isNotEmpty) {
        await tester.ensureVisible(saveProjBtn);
        await tester.tap(saveProjBtn);
      } else {
        await tester.ensureVisible(find.byType(ElevatedButton).last);
        await tester.tap(find.byType(ElevatedButton).last);
      }
      await tester.pumpAndSettle();
      await verifyCompactSnackBarsAndClear();

      // Verify full cross-module rename cascade!
      expect(
        StorageService.getDesignItems().first['project'],
        'Oberoi Sky Gardens 24B',
      );
      expect(
        StorageService.getMaterialRequests().first['project'],
        'Oberoi Sky Gardens 24B',
      );
      expect(
        StorageService.getInvoices().first['project'],
        'Oberoi Sky Gardens 24B',
      );
      expect(
        StorageService.getLeads().first['convertedToProject'],
        'Oberoi Sky Gardens 24B',
      );

      // Expand project & verify Files (1) and Billing fit directly on 412px screen
      await tester.tap(find.byKey(const ValueKey('expand_arrow_0')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Files (1)'), findsOneWidget);
      final billingCenter = tester.getCenter(find.text('Billing').first);
      expect(billingCenter.dx, lessThan(412.0));
      await tester.tap(find.text('Billing').first);
      await tester.pumpAndSettle();
      expect(find.textContaining('Mobilization Advance'), findsOneWidget);

      // Mark Delayed -> ReviewSnagsSheet -> + Add Snag works on 412px mobile!
      final optsBtn = find.byTooltip('Project Options').first;
      await tester.ensureVisible(optsBtn);
      await tester.tap(optsBtn);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mark Delayed').last);
      await tester.pumpAndSettle();
      await verifyCompactSnackBarsAndClear();

      unawaited(
        ReviewSnagsSheet.show(tester.element(find.byType(Scaffold).first)),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getCenter(find.text('+ Add Snag').first).dx,
        lessThan(412.0),
      );
      await tester.tap(find.text('+ Add Snag').first);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField).last,
        'Fix foyer marble leveling',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      await verifyCompactSnackBarsAndClear();
      expect(find.text('Fix foyer marble leveling'), findsOneWidget);
      Navigator.of(tester.element(find.text('Site Snags & Delay Bottlenecks')))
          .pop();
      await tester.pumpAndSettle();

      // Add real base64 site photo & verify Labour Roll
      final rawPngBytes = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
      );
      final curProjs = StorageService.getProjects();
      curProjs.first['photos'] = [
        {
          'id': 'ph_1',
          'title': 'Living Ceiling',
          'tag': 'Ceiling',
          'timestamp': '01 Dec 2026',
          'capturedBy': 'Rajiv Mehta',
          'base64Data': base64Encode(rawPngBytes),
          'uploadedAt': DateTime.now().toIso8601String(),
        },
      ];
      await StorageService.saveProjects(curProjs);

      LabourAttendanceSheet.show(tester.element(find.byType(Scaffold).first));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byWidgetPredicate(
          (w) =>
              w is TextField &&
              (w.decoration?.hintText ?? '').contains('Ramesh Kumar'),
        ),
        'Ramesh Mistri',
      );
      await tester.ensureVisible(
        find.text('Verify & Submit Daily Muster Roll'),
      );
      await tester.tap(find.text('Verify & Submit Daily Muster Roll'));
      await tester.pumpAndSettle();
      await verifyCompactSnackBarsAndClear();

      LabourRollViewerSheet.show(tester.element(find.byType(Scaffold).first));
      await tester.pumpAndSettle();
      expect(find.text('Ramesh Mistri'), findsOneWidget);
      Navigator.of(tester.element(find.text('Ramesh Mistri'))).pop();
      await tester.pumpAndSettle();

      // 4. Drawings: Filter Drawings opens real filter sheet!
      await openMoreModule('more_sheet_module_design');
      await tester.tap(find.byKey(const Key('action_bar_filter_designs')));
      await tester.pumpAndSettle();
      expect(find.text('All Categories'), findsOneWidget);
      Navigator.of(tester.element(find.text('All Categories'))).pop();
      await tester.pumpAndSettle();

      // 5. Materials: Approve seeded core procurement
      await openMoreModule('more_sheet_module_materials');
      final matId = StorageService.getMaterialRequests().first['id'].toString();
      await tester.ensureVisible(find.byKey(Key('material_approve_$matId')));
      await tester.tap(find.byKey(Key('material_approve_$matId')));
      await tester.pumpAndSettle();
      await verifyCompactSnackBarsAndClear();

      // 6. Change Requests: Pending Sign-Off toggles real filter!
      await openMoreModule('more_sheet_module_amendments');
      await tester.tap(find.byKey(const Key('action_bar_urgent_only')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Filter: Under Review'), findsOneWidget);
      await verifyCompactSnackBarsAndClear();

      // 7. Vendors & Tasks: Reachable via More & functional!
      await openMoreModule('more_sheet_module_vendors');
      expect(find.byKey(const Key('action_bar_add_vendor')), findsOneWidget);
      await tester.tap(find.byKey(const Key('action_bar_add_vendor')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Vendor Name'),
        'Carrara Stone Studio',
      );
      await tester.enterText(
        find.widgetWithText(
          TextField,
          'Trade Category (e.g. Italian Marble, Hardware, Glass)',
        ),
        'Italian Marble',
      );
      await tester.ensureVisible(
        find.widgetWithText(ElevatedButton, 'Save Vendor Profile'),
      );
      await tester.tap(
        find.widgetWithText(ElevatedButton, 'Save Vendor Profile'),
      );
      await tester.pumpAndSettle();
      await verifyCompactSnackBarsAndClear();
      expect(find.text('Carrara Stone Studio'), findsOneWidget);

      await openMoreModule('more_sheet_module_tasks');
      expect(find.byKey(const Key('action_bar_add_task')), findsOneWidget);
      await tester.tap(find.byKey(const Key('action_bar_add_task')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Task Title'),
        'Verify Bookmatched Slab Layout',
      );
      await tester.ensureVisible(
        find.widgetWithText(ElevatedButton, 'Add Task').last,
      );
      await tester.tap(find.widgetWithText(ElevatedButton, 'Add Task').last);
      await tester.pumpAndSettle();
      await verifyCompactSnackBarsAndClear();
      expect(find.text('Verify Bookmatched Slab Layout'), findsOneWidget);

      // 8. Accounts: Receipt, Outgoing (no "null • null"), Combined Print picker, PDFs
      await tester.tap(find.text('Accounts').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('action_bar_add_incoming')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Receipt Title / Description *'),
        'Design Retainer',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Amount (₹) *'),
        '500000',
      );
      await tester.ensureVisible(find.text('Save Incoming'));
      await tester.tap(find.text('Save Incoming'));
      await tester.pumpAndSettle();
      await verifyCompactSnackBarsAndClear();

      await tester.tap(find.byKey(const Key('action_bar_add_outgoing')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(
          TextField,
          'Expense Description (e.g. Hardware fittings, Petty cash)',
        ),
        'Site Scaffolding',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Amount (₹)'),
        '45000',
      );
      await tester.ensureVisible(find.text('Save Outgoing'));
      await tester.tap(find.text('Save Outgoing'));
      await tester.pumpAndSettle();
      await verifyCompactSnackBarsAndClear();
      // Verify bifurcated Outgoing tab is active and Incoming pane is hidden
      expect(find.byKey(const Key('accounts_outgoing_pane')), findsOneWidget);
      expect(find.byKey(const Key('accounts_incoming_pane')), findsNothing);
      expect(find.textContaining('null • null'), findsNothing);
      expect(
        find.textContaining('Oberoi Sky Gardens 24B • Site Execution'),
        findsOneWidget,
      );

      // Switch back to Incoming tab and verify Outgoing pane is hidden
      await tester.tap(find.byKey(const Key('accounts_incoming_tab')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('accounts_incoming_pane')), findsOneWidget);
      expect(find.byKey(const Key('accounts_outgoing_pane')), findsNothing);

      // Combined Print picker lists BOTH Tax Invoice and Receipt!
      await tester.tap(find.byKey(const Key('action_bar_print_receipt')));
      await tester.pumpAndSettle();
      expect(find.text('Select Invoice or Receipt to Print'), findsOneWidget);
      Navigator.of(
        tester.element(find.text('Select Invoice or Receipt to Print')),
      ).pop();
      await tester.pumpAndSettle();

      final invPdf = await PdfService.generateInvoicePdf(
        StorageService.getInvoices().first,
      );
      final recPdf = await PdfService.generateReceiptPdf(
        StorageService.getReceipts().first,
      );
      final plPdf = await PdfService.generateProfitLossPdf(
        projects: StorageService.getProjects(),
        invoices: StorageService.getInvoices(),
        expenses: StorageService.getExpenses(),
      );
      expect(invPdf.length, greaterThan(500));
      expect(recPdf.length, greaterThan(500));
      expect(plPdf.length, greaterThan(500));

      // 9. Settings & Archive: No 585px overflow & real base64 bytes archived!
      await tester.tap(find.text('Hub').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('left_side_pane_btn')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('side_pane_open_settings_btn')),
      );
      await tester.tap(find.byKey(const Key('side_pane_open_settings_btn')));
      await tester.pumpAndSettle();
      expect(find.byType(StudioSettingsArchiveScreen), findsOneWidget);

      final manifest = PhotoArchiveService.buildSegmentedProjectHierarchy();
      expect(manifest.projectFolders.first.photos.first.bytes, rawPngBytes);
      Navigator.of(tester.element(find.byType(StudioSettingsArchiveScreen)))
          .pop();
      await tester.pumpAndSettle();

      // 10. Non-Proprietor Role-Aware More Sheet (Supervisor Neha)
      auth.logout();
      await tester.pumpAndSettle();
      final ok = auth.login('neha@assistinteriors.in', 'NehaPass#2026');
      expect(ok, isTrue);
      await tester.pumpAndSettle();
      if (find.text('Skip').evaluate().isNotEmpty) {
        await tester.tap(find.text('Skip'));
        await tester.pumpAndSettle();
      }
      final staffNav = find.descendant(
        of: find.byType(BottomNavigationBar),
        matching: find.byType(InkResponse),
      );
      await tester.tap(staffNav.last);
      await tester.pumpAndSettle();
      // Supervisor primary bar has [Home, Sites, Materials, Issues], so More shows Sales, Drawings, Accounts, Team, Vendors, Tasks (no duplicate Materials!)
      expect(find.byKey(const Key('more_sheet_module_sales')), findsOneWidget);
      expect(
        find.byKey(const Key('more_sheet_module_accounts')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('more_sheet_module_vendors')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('more_sheet_module_tasks')), findsOneWidget);
      expect(
        find.byKey(const Key('more_sheet_module_materials')),
        findsNothing,
      );
      Navigator.of(
        tester.element(find.byKey(const Key('more_sheet_module_tasks'))),
      ).pop();
      await tester.pumpAndSettle();

      // Zero RenderFlex overflows across the entire mobile lifecycle!
      expect(overflowErrors, isEmpty, reason: 'Overflows: $overflowErrors');
    },
  );
}
