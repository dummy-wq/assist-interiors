import 'package:assist_interiors_dashboard/core/constants/app_constants.dart';
import 'package:assist_interiors_dashboard/core/services/storage_service.dart';
import 'package:assist_interiors_dashboard/core/utils/app_notification.dart';
import 'package:assist_interiors_dashboard/features/auth/models/user_model.dart';
import 'package:assist_interiors_dashboard/features/auth/state/auth_provider.dart';
import 'package:assist_interiors_dashboard/features/design/views/design_view.dart';
import 'package:assist_interiors_dashboard/features/material_requests/views/material_requests_view.dart';
import 'package:assist_interiors_dashboard/features/projects/sheets/review_snags_sheet.dart';
import 'package:assist_interiors_dashboard/features/sales/views/sales_view.dart';
import 'package:assist_interiors_dashboard/features/team/widgets/staff_management_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _wrapApp(Widget child, {AuthProvider? auth}) {
  final provider = auth ?? (AuthProvider()..establishTestSession());
  return ChangeNotifierProvider<AuthProvider>.value(
    value: provider,
    child: MaterialApp(home: Scaffold(body: child)),
  );
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await StorageService.init();
    await StorageService.clearAll();
    await StorageService.clearUsers();
    AppNotification.resetCooldown();
  });

  tearDown(AppNotification.resetCooldown);

  testWidgets(
    'MaterialRequestsView: Approved and Paid requests can step back to Pending Approval (Approve/Reject) and clean up Accounts',
    (tester) async {
      tester.view.physicalSize = const Size(900, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await StorageService.saveMaterialRequests([
        {
          'id': 'mr_rev_1',
          'project': 'Skyline Duplex',
          'assignedSupplier': 'Apex Plywoods',
          'estimatedCost': '₹ 45,000',
          'itemName': '30x Marine Plywood 18mm',
          'approvalStatus': 'pending',
          'status': 'Pending Approval',
          'isPaid': false,
        },
      ]);

      await tester.pumpWidget(_wrapApp(const MaterialRequestsView()));
      await tester.pumpAndSettle();

      // Initially Pending Approval with Approve & Reject buttons
      expect(find.text('PENDING APPROVAL'), findsOneWidget);
      expect(
        find.byKey(const Key('material_approve_mr_rev_1')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('material_reject_mr_rev_1')), findsOneWidget);

      // Tap Approve -> transitions to Payment Pending with Step Back + Mark as Paid
      await tester.tap(find.byKey(const Key('material_approve_mr_rev_1')));
      await tester.pumpAndSettle();
      expect(find.text('PAYMENT PENDING'), findsOneWidget);
      expect(
        find.byKey(const Key('material_step_back_mr_rev_1')),
        findsOneWidget,
      );

      // Step Back -> returns directly to Pending Approval with Approve & Reject restored!
      AppNotification.resetCooldown();
      await tester.tap(find.byKey(const Key('material_step_back_mr_rev_1')));
      await tester.pumpAndSettle();
      expect(find.text('PENDING APPROVAL'), findsOneWidget);
      expect(
        find.byKey(const Key('material_approve_mr_rev_1')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('material_reject_mr_rev_1')), findsOneWidget);

      // Approve again -> Mark as Paid -> verify synced to Accounts
      AppNotification.resetCooldown();
      await tester.tap(find.byKey(const Key('material_approve_mr_rev_1')));
      await tester.pumpAndSettle();
      AppNotification.resetCooldown();
      await tester.tap(find.text('Mark as Paid (Send to Accounts)'));
      await tester.pumpAndSettle();
      expect(find.text('PAID'), findsOneWidget);
      expect(StorageService.getExpenses().length, 1);

      // Step Back from Paid -> returns to Pending Approval AND removes linked Accounts expense
      AppNotification.resetCooldown();
      await tester.tap(
        find.byKey(const Key('material_back_to_pending_mr_rev_1')),
      );
      await tester.pumpAndSettle();
      expect(find.text('PENDING APPROVAL'), findsOneWidget);
      expect(
        find.byKey(const Key('material_approve_mr_rev_1')),
        findsOneWidget,
      );
      expect(find.byKey(const Key('material_reject_mr_rev_1')), findsOneWidget);
      expect(StorageService.getExpenses(), isEmpty);
    },
  );

  testWidgets(
    'SalesView: Approve BOQ is undoable and rolls back auto-created project, and Approved/Lost leads can be reverted inline',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await StorageService.saveLeads([
        {
          'id': 'lead_rev_1',
          'name': 'Rohan Kapoor',
          'client': 'Rohan Kapoor',
          'phone': '+91 98111 22334',
          'scope': '4BHK Turnkey',
          'location': 'Gurugram',
          'estValue': '₹ 60,00,000',
          'referralSource': 'Direct',
          'stage': 'BOQ',
          'status': 'BOQ',
        },
        {
          'id': 'lead_rev_2',
          'name': 'Lost Client',
          'client': 'Lost Client',
          'phone': '+91 98222 33445',
          'scope': 'Office Fitout',
          'location': 'Delhi',
          'estValue': '₹ 30,00,000',
          'referralSource': 'Referral',
          'stage': 'Lost / Dropped',
          'status': 'Lost / Dropped',
        },
      ]);

      await tester.pumpWidget(_wrapApp(const SalesView()));
      await tester.pumpAndSettle();

      // 1. Tap Approve BOQ -> converts lead & creates project, then Undo rolls it all back
      await tester.tap(find.text('Approve BOQ'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Approved & Converted'), findsOneWidget);
      expect(StorageService.getProjects().length, 1);
      expect(find.text('Undo'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();

      expect(find.text('Approve BOQ'), findsOneWidget);
      expect(StorageService.getProjects(), isEmpty);
      expect(StorageService.getLeads().first['stage'], 'BOQ');

      // 2. Approve again and use inline Revert button beside 'Approved & Converted'
      AppNotification.resetCooldown();
      await tester.tap(find.text('Approve BOQ'));
      await tester.pumpAndSettle();
      expect(find.text('Approved & Converted'), findsOneWidget);

      AppNotification.resetCooldown();
      await tester.tap(
        find.byKey(const Key('sales_revert_approval_lead_rev_1')),
      );
      await tester.pumpAndSettle();

      expect(find.text('Approve BOQ'), findsOneWidget);
      expect(StorageService.getLeads().first['isConverted'], isFalse);

      // 3. Lost / Dropped lead has inline Restore button
      AppNotification.resetCooldown();
      final restoreFinder = find.byKey(
        const Key('sales_restore_lead_lead_rev_2'),
      );
      await tester.ensureVisible(restoreFinder);
      await tester.tap(restoreFinder);
      await tester.pumpAndSettle();

      final restoredLead = StorageService.getLeads().firstWhere(
        (l) => l['id'] == 'lead_rev_2',
      );
      expect(restoredLead['stage'], 'Lead');
    },
  );


  testWidgets(
    'DesignView: Drawing status change from 3-dot menu can be undone',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await StorageService.saveDesignItems([
        {
          'id': 'DSG-REV-1',
          'title': 'Master Bedroom Wardrobe Elevation',
          'project': 'Villa Horizon',
          'type': 'CAD Plan',
          'format': '.PDF',
          'version': 'v1.0',
          'fileSize': '4.1 MB',
          'designer': 'Priya',
          'status': 'Under Client Review',
        },
      ]);

      await tester.pumpWidget(_wrapApp(const DesignView()));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Drawing Options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mark Approved'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(StorageService.getDesignItems().first['status'], 'Approved');
      expect(find.text('Undo'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();

      expect(
        StorageService.getDesignItems().first['status'],
        'Under Client Review',
      );
    },
  );

  testWidgets(
    'ReviewSnagsSheet: Clear Delay Flag can be undone cleanly via overlay Undo',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await StorageService.saveProjects([
        {
          'id': 'PRJ-SNAG-REV',
          'name': 'Solstice Terrace Duplex',
          'client': 'Devika',
          'status': 'Delayed',
          'isDelayed': true,
          'stages': [
            {'title': 'Acoustic Glazing', 'isDone': false},
          ],
        },
      ]);

      await tester.pumpWidget(_wrapApp(const ReviewSnagsSheet()));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Clear Delay Flag'));
      await tester.pump();

      expect(StorageService.getProjects().first['isDelayed'], isFalse);
      expect(
        find.byKey(const Key('app_notification_undo_btn')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('app_notification_undo_btn')));
      await tester.pumpAndSettle();

      expect(StorageService.getProjects().first['isDelayed'], isTrue);
      expect(StorageService.getProjects().first['status'], 'Delayed');
    },
  );

  testWidgets(
    'Team PendingApprovalActionRow: Approve Access can be undone back to Pending Requests',
    (tester) async {
      final auth = AuthProvider()
        ..establishTestSession(role: UserRole.proprietor);
      final applicant = AppUser(
        id: 'PEND-REV-1',
        fullName: 'Ananya Verma',
        email: 'ananya@assist.studio',
        phone: '+91 98200 11999',
        role: UserRole.designer,
        status: UserAccountStatus.pendingApproval,
        createdAt: DateTime(2026, 12, 1),
      );
      auth.restorePendingUser(applicant);

      await tester.pumpWidget(
        _wrapApp(
          PendingApprovalActionRow(user: applicant, auth: auth),
          auth: auth,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Approve Access'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(auth.approvedUsers.any((u) => u.id == 'PEND-REV-1'), isTrue);
      expect(auth.pendingUsers.any((u) => u.id == 'PEND-REV-1'), isFalse);
      expect(find.text('Undo'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();

      expect(auth.approvedUsers.any((u) => u.id == 'PEND-REV-1'), isFalse);
      expect(auth.pendingUsers.any((u) => u.id == 'PEND-REV-1'), isTrue);
    },
  );
}
