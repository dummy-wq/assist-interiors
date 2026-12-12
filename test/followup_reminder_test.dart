import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:assist_interiors_dashboard/core/constants/app_constants.dart';
import 'package:assist_interiors_dashboard/core/services/storage_service.dart';
import 'package:assist_interiors_dashboard/features/auth/state/auth_provider.dart';
import 'package:assist_interiors_dashboard/features/dashboard/views/main_dashboard_screen.dart';
import 'package:assist_interiors_dashboard/features/dashboard/widgets/studio_side_pane_drawer.dart';
import 'package:assist_interiors_dashboard/features/sales/sheets/schedule_call_sheet.dart';
import 'package:assist_interiors_dashboard/features/sales/views/sales_view.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'assist_clean_delivery_wiped_v3': true,
    });
    await StorageService.init(await SharedPreferences.getInstance());
    await StorageService.clearAll();
  });

  testWidgets(
    'Sales lead shows Follow-Up Call box under dropdown; scheduled date appears in left pane and puts ! badge on 3-line menu button',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final auth = AuthProvider()
        ..establishTestSession(
          role: UserRole.proprietor,
          seedTeamDirectory: false,
        );
      expect(auth.currentRole, UserRole.proprietor);

      // 1. Add a Lead in the initial 'Lead' stage with no follow-up scheduled yet.
      await StorageService.saveLeads([
        {
          'id': 'LD-TEST-1',
          'client': 'Aarav Sharma',
          'name': 'Aarav Sharma',
          'phone': '9876543210',
          'scope': '3BHK Turnkey',
          'location': 'Indiranagar',
          'stage': 'Lead',
          'status': 'Lead',
          'referralSource': 'Client Referral',
        },
      ]);

      // Verify SalesView renders the "Add Follow-Up Call" box under the stage dropdown
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: auth,
          child: const MaterialApp(home: Scaffold(body: SalesView())),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('lead_followup_box_LD-TEST-1')), findsOneWidget);
      expect(find.text('Add Follow-Up Call'), findsOneWidget);

      // Verify MainDashboardScreen has NO exclamation badge before a date is scheduled
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: auth,
          child: const MaterialApp(home: MainDashboardScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('left_side_pane_btn')), findsOneWidget);
      expect(
        find.byKey(const Key('drawer_followup_exclamation_badge')),
        findsNothing,
      );

      // 2. Schedule a follow-up call for today on the lead
      final todayFormatted = DateFormat('dd MMM yyyy').format(DateTime.now());
      await StorageService.updateLead('LD-TEST-1', {
        'nextCallDate': todayFormatted,
        'nextCallTime': '04:00 PM',
        'reminderNote': 'Confirm kitchen finishes',
        'hasReminder': true,
        'isReminderDismissed': false,
      });

      expect(ScheduleCallSheet.getActiveFollowUpReminders().length, 1);

      // Trigger reactive update via StorageService.cloudSyncNotifier
      StorageService.cloudSyncNotifier.value++;
      await tester.pumpAndSettle();

      // Verify the 3-line menu button now shows the '!' exclamation badge
      expect(
        find.byKey(const Key('drawer_followup_exclamation_badge')),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('drawer_followup_exclamation_badge')),
          matching: find.text('!'),
        ),
        findsOneWidget,
      );

      // 3. Open the left side pane drawer and verify the reminder is listed
      await tester.tap(find.byKey(const Key('left_side_pane_btn')));
      await tester.pumpAndSettle();

      expect(find.byType(StudioSidePaneDrawer), findsOneWidget);
      expect(
        find.byKey(const Key('drawer_followup_reminders_section')),
        findsOneWidget,
      );
      expect(find.text('FOLLOW-UP REMINDERS'), findsOneWidget);
      expect(find.text('Aarav Sharma'), findsWidgets);
      expect(find.text('$todayFormatted · 04:00 PM'), findsOneWidget);
      expect(find.text('TODAY'), findsOneWidget);

      // 4. Mark call as made -> reminder clears and '!' badge disappears
      final lead = StorageService.getLeads().firstWhere(
        (l) => l['id'] == 'LD-TEST-1',
      );
      await ScheduleCallSheet.markCallAsMade(lead);
      await tester.pumpAndSettle();

      expect(ScheduleCallSheet.getActiveFollowUpReminders(), isEmpty);
      expect(
        find.byKey(const Key('drawer_followup_reminders_section')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('drawer_followup_exclamation_badge')),
        findsNothing,
      );
    },
  );
}
