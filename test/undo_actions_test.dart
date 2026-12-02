import 'package:assist_interiors_dashboard/core/constants/app_constants.dart';
import 'package:assist_interiors_dashboard/core/permissions/app_permissions.dart';
import 'package:assist_interiors_dashboard/core/services/storage_service.dart';
import 'package:assist_interiors_dashboard/core/utils/app_notification.dart';
import 'package:assist_interiors_dashboard/core/widgets/custom_entry_dropdown.dart';
import 'package:assist_interiors_dashboard/features/auth/models/user_model.dart';
import 'package:assist_interiors_dashboard/features/auth/state/auth_provider.dart';
import 'package:assist_interiors_dashboard/features/dashboard/views/accounts_dashboard.dart';
import 'package:assist_interiors_dashboard/features/projects/sheets/labour_roll_viewer_sheet.dart';
import 'package:assist_interiors_dashboard/features/projects/views/projects_view.dart';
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
    AppNotification.resetCooldown();
  });

  tearDown(AppNotification.resetCooldown);

  testWidgets(
    'AppNotification.showUndo invokes onUndo and skips onCommit when tapped',
    (tester) async {
      bool undone = false;
      bool committed = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () {
                  AppNotification.showUndo(
                    ctx,
                    message: 'Item removed',
                    onUndo: () => undone = true,
                    onCommit: () => committed = true,
                  );
                },
                child: const Text('Remove'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Remove'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Item removed'), findsOneWidget);
      expect(find.text('Undo'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();

      expect(undone, isTrue);
      expect(committed, isFalse);
    },
  );

  testWidgets(
    'AppNotification.showUndo renders above modal bottom sheet and supports Undo',
    (tester) async {
      bool undone = false;
      bool committed = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () {
                  showModalBottomSheet<void>(
                    context: ctx,
                    builder: (sheetCtx) => SizedBox(
                      height: 200,
                      child: Center(
                        child: ElevatedButton(
                          onPressed: () {
                            AppNotification.showUndo(
                              sheetCtx,
                              message: 'Removed inside sheet',
                              onUndo: () => undone = true,
                              onCommit: () => committed = true,
                            );
                          },
                          child: const Text('Delete In Sheet'),
                        ),
                      ),
                    ),
                  );
                },
                child: const Text('Open Sheet'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Sheet'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Delete In Sheet'));
      await tester.pump();

      expect(find.text('Removed inside sheet'), findsOneWidget);
      expect(
        find.byKey(const Key('app_notification_undo_btn')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('app_notification_undo_btn')));
      await tester.pumpAndSettle();

      expect(undone, isTrue);
      expect(committed, isFalse);
    },
  );


  testWidgets(
    'AccountsDashboard receipt deletion is undoable and restores receipt',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      await StorageService.saveReceipts([
        {
          'id': 'RCP-UNDO-1',
          'title': 'Booking Advance Payment',
          'party': 'Aarav Shah',
          'project': 'Villa Horizon',
          'amount': '₹ 2,00,000',
          'paymentMode': 'NEFT',
          'date': '30 Nov 2026',
          'status': 'Received',
        },
      ]);

      final auth = AuthProvider()
        ..establishTestSession(role: UserRole.accounts);

      await tester.pumpWidget(_wrapApp(const AccountsDashboard(), auth: auth));
      await tester.pumpAndSettle();

      expect(find.text('Booking Advance Payment'), findsOneWidget);

      await tester.tap(find.text('Booking Advance Payment'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Delete'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(StorageService.getReceipts(), isEmpty);
      expect(find.text('Undo'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();

      expect(find.text('Booking Advance Payment'), findsOneWidget);
      expect(StorageService.getReceipts().length, 1);
      expect(StorageService.getReceipts().first['id'], 'RCP-UNDO-1');
    },
  );

  testWidgets(
    'LabourRollViewerSheet removing an entry inside modal sheet is undoable',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final today = DateTime.now();
      final todayIso =
          '${today.year.toString().padLeft(4, '0')}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';

      await StorageService.saveLabourRoll([
        {
          'id': 'LR-UNDO-1',
          'personName': 'Ramesh Mistri',
          'project': 'Villa Horizon',
          'role': 'Carpenter',
          'dateIso': todayIso,
          'time': '09:00 AM',
        },
      ]);

      await tester.pumpWidget(
        _wrapApp(
          Builder(
            builder: (ctx) => ElevatedButton(
              onPressed: () => LabourRollViewerSheet.show(ctx),
              child: const Text('Open Labour Roll'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open Labour Roll'));
      await tester.pumpAndSettle();

      expect(find.text('Ramesh Mistri'), findsOneWidget);

      await tester.tap(find.byTooltip('Remove'));
      await tester.pump();

      expect(StorageService.getLabourRoll(), isEmpty);
      expect(find.text('Ramesh Mistri'), findsNothing);
      expect(
        find.byKey(const Key('app_notification_undo_btn')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('app_notification_undo_btn')));
      await tester.pumpAndSettle();

      expect(find.text('Ramesh Mistri'), findsOneWidget);
      expect(StorageService.getLabourRoll().length, 1);
      expect(StorageService.getLabourRoll().first['id'], 'LR-UNDO-1');
    },
  );

  testWidgets('ProjectsView stage removal is undoable and restores stage', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() => tester.view.resetPhysicalSize());

    await StorageService.saveProjects([
      {
        'id': 'PRJ-UNDO-1',
        'name': 'Undo Stage Residence',
        'client': 'Meera Nair',
        'location': 'Bandra',
        'type': 'Turnkey Interior',
        'status': 'On Track',
        'budget': '₹ 40L',
        'spent': '₹ 10L',
        'handover': '30 Dec 2026',
        'isChecklistOpen': true,
        'stages': [
          {'title': 'Civil Works', 'isDone': true},
          {'title': 'False Ceiling', 'isDone': false},
        ],
        'photos': <Map<String, dynamic>>[],
        'designAssets': <Map<String, dynamic>>[],
      },
    ]);

    final auth = AuthProvider()
      ..establishTestSession(role: UserRole.proprietor);

    await tester.pumpWidget(_wrapApp(const ProjectsView(), auth: auth));
    await tester.pumpAndSettle();

    // Expand project card
    await tester.tap(find.byKey(const ValueKey('expand_arrow_0')));
    await tester.pumpAndSettle();

    expect(find.text('False Ceiling'), findsOneWidget);

    // Tap remove stage icon on second stage
    final removeIcons = find.descendant(
      of: find.byType(ProjectsView),
      matching: find.byIcon(Icons.close_rounded),
    );
    expect(removeIcons, findsWidgets);
    await tester.tap(removeIcons.last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect((StorageService.getProjects().first['stages'] as List).length, 1);
    expect(find.text('Undo'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();

    final restoredStages = StorageService.getProjects().first['stages'] as List;
    expect(restoredStages.length, 2);
    expect((restoredStages[1] as Map)['title'], 'False Ceiling');
  });

  testWidgets('Team PendingApprovalActionRow Dismiss Request is undoable', (
    tester,
  ) async {
    final auth = AuthProvider()
      ..establishTestSession(role: UserRole.proprietor);

    final pendingUser = AppUser(
      id: 'pending-undo-1',
      fullName: 'Karan Mehta',
      email: 'karan@assist.studio',
      phone: '+91 9820011223',
      role: UserRole.designer,
      status: UserAccountStatus.pendingApproval,
      createdAt: DateTime(2026, 11, 30),
    );
    auth.restorePendingUser(pendingUser);
    expect(auth.pendingUsers.any((u) => u.id == 'pending-undo-1'), isTrue);

    await tester.pumpWidget(
      _wrapApp(
        PendingApprovalActionRow(user: pendingUser, auth: auth),
        auth: auth,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Dismiss Request'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(auth.pendingUsers.any((u) => u.id == 'pending-undo-1'), isFalse);
    expect(find.text('Undo'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();

    expect(auth.pendingUsers.any((u) => u.id == 'pending-undo-1'), isTrue);
  });

  testWidgets(
    'AuthProvider deleteCustomRole & dismissStaff restore helpers work cleanly',
    (tester) async {
      final auth = AuthProvider()
        ..establishTestSession(role: UserRole.proprietor);

      final role = auth.createCustomRole(
        name: 'Lighting Specialist',
        permissions: {AppPermissionKey.editProjectDetails},
      );
      expect(role, isNotNull);
      expect(auth.customRoles.any((r) => r.id == role!.id), isTrue);

      expect(auth.deleteCustomRole(role!.id), isTrue);
      expect(auth.customRoles.any((r) => r.id == role.id), isFalse);

      expect(auth.restoreCustomRole(role, index: 0), isTrue);
      expect(auth.customRoles.any((r) => r.id == role.id), isTrue);
    },
  );

  testWidgets('CustomEntryDropdown remove custom option is undoable', (
    tester,
  ) async {
    await StorageService.addCustomDropdownOption(
      'test_undo_dropdown',
      'Custom Marble',
    );
    String currentVal = 'Custom Marble';

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (ctx, setState) => CustomEntryDropdown(
              persistenceKey: 'test_undo_dropdown',
              value: currentVal,
              options: const ['Teak', 'Oak'],
              onChanged: (val) => setState(() => currentVal = val),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Open dropdown
    await tester.tap(find.byType(CustomEntryDropdown));
    await tester.pumpAndSettle();

    // Remove custom entry via its remove tooltip button
    await tester.tap(find.byTooltip('Remove custom entry').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(
      StorageService.getCustomDropdownOptions('test_undo_dropdown'),
      isNot(contains('Custom Marble')),
    );
    expect(find.text('Undo'), findsOneWidget);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();

    expect(
      StorageService.getCustomDropdownOptions('test_undo_dropdown'),
      contains('Custom Marble'),
    );
    expect(currentVal, 'Custom Marble');
  });
}
