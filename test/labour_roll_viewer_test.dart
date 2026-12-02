import 'package:assist_interiors_dashboard/core/services/storage_service.dart';
import 'package:assist_interiors_dashboard/features/auth/state/auth_provider.dart';
import 'package:assist_interiors_dashboard/features/projects/sheets/labour_roll_viewer_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('LabourRollCalendarHelper', () {
    test(
      'segments years and months strictly starting from December 1, 2026',
      () {
        final segments = LabourRollCalendarHelper.buildYearSegments(
          referenceDate: DateTime(2026, 11, 26),
        );

        expect(segments.length, greaterThanOrEqualTo(2));
        expect(segments.first.year, 2026);
        expect(segments.first.months.length, 1);
        expect(segments.first.months.first.month, 12);
        expect(segments.first.months.first.firstDay, DateTime(2026, 12, 1));
        expect(segments.first.months.first.days.first, DateTime(2026, 12, 1));
        expect(segments.first.months.first.days.last, DateTime(2026, 12, 31));

        expect(segments[1].year, 2027);
        expect(segments[1].months.length, 12);
        expect(segments[1].months.first.month, 1);
        expect(segments[1].months.last.month, 12);
      },
    );

    test('parses dateIso, legacy day format, and createdAt fallback', () {
      final isoEntry = {'dateIso': '2026-12-01', 'personName': 'A'};
      final legacyEntry = {'day': 'Tue, 15 Dec 2026', 'personName': 'B'};
      final createdEntry = {
        'createdAt': '2027-01-03T09:15:00.000',
        'personName': 'C',
      };

      expect(
        LabourRollCalendarHelper.parseEntryDate(isoEntry),
        DateTime(2026, 12, 1),
      );
      expect(
        LabourRollCalendarHelper.parseEntryDate(legacyEntry),
        DateTime(2026, 12, 15),
      );
      expect(
        LabourRollCalendarHelper.parseEntryDate(createdEntry),
        DateTime(2027, 1, 3),
      );

      final grouped = LabourRollCalendarHelper.groupEntriesByDay([
        isoEntry,
        legacyEntry,
        createdEntry,
      ]);
      expect(grouped['2026-12-01']?.length, 1);
      expect(grouped['2026-12-15']?.length, 1);
      expect(grouped['2027-01-03']?.length, 1);
    });

    test(
      'sorts entries and day groups by date (newest first and oldest first)',
      () {
        final entries = [
          {'id': '1', 'dateIso': '2026-12-15', 'personName': 'Middle'},
          {'id': '2', 'dateIso': '2027-01-03', 'personName': 'Latest'},
          {'id': '3', 'dateIso': '2026-12-01', 'personName': 'Earliest'},
        ];

        final newest = LabourRollCalendarHelper.sortedDayGroups(
          entries,
          order: LabourRollSortOrder.newestFirst,
        );
        expect(newest.map((g) => g.dayKey).toList(), [
          '2027-01-03',
          '2026-12-15',
          '2026-12-01',
        ]);

        final oldest = LabourRollCalendarHelper.sortedDayGroups(
          entries,
          order: LabourRollSortOrder.oldestFirst,
        );
        expect(oldest.map((g) => g.dayKey).toList(), [
          '2026-12-01',
          '2026-12-15',
          '2027-01-03',
        ]);
      },
    );

    test('persists labour_roll across remote cloud sync hydration', () async {
      SharedPreferences.setMockInitialValues({});
      await StorageService.init();

      await StorageService.applyRemoteCollection('labour_roll', [
        {
          'id': 'remote_1',
          'personName': 'Anil Painter',
          'timeIn': '8:30 AM',
          'timeOut': '6:00 PM',
          'day': 'Tue, 01 Dec 2026',
          'dateIso': '2026-12-01',
          'takenBy': 'Vikram',
          'createdAt': '2026-12-01T08:30:00.000',
        },
        {
          'id': 'remote_2',
          'personName': 'Manoj Mason',
          'timeIn': '9:00 AM',
          'timeOut': '5:30 PM',
          'day': 'Wed, 02 Dec 2026',
          'dateIso': '2026-12-02',
          'takenBy': 'Vikram',
          'createdAt': '2026-12-02T09:00:00.000',
        },
      ]);

      final persisted = StorageService.getLabourRoll();
      expect(persisted.length, 2);
      expect(persisted.map((e) => e['dateIso']).toSet(), {
        '2026-12-01',
        '2026-12-02',
      });
    });
  });

  group('LabourRollViewerSheet widget', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await StorageService.init();
      await StorageService.saveLabourRoll([
        {
          'id': 'lab_1',
          'personName': 'Ramesh Kumar',
          'timeIn': '8:30 AM',
          'timeOut': '6:00 PM',
          'day': 'Tue, 15 Dec 2026',
          'dateIso': '2026-12-15',
          'takenBy': 'Vikram',
          'createdAt': '2026-12-15T08:30:00.000',
        },
        {
          'id': 'lab_2',
          'personName': 'Suresh Yadav',
          'timeIn': '9:00 AM',
          'timeOut': '5:30 PM',
          'day': 'Sun, 03 Jan 2027',
          'dateIso': '2027-01-03',
          'takenBy': 'Vikram',
          'createdAt': '2027-01-03T09:00:00.000',
        },
      ]);
    });

    testWidgets(
      'shows current day by default, sorts All By Date newest/oldest, and browses Year -> Month -> Day from Dec 1, 2026',
      (tester) async {
        tester.view.physicalSize = const Size(1200, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() => tester.view.resetPhysicalSize());

        final auth = AuthProvider()..establishTestSession();
        await tester.pumpWidget(
          ChangeNotifierProvider<AuthProvider>.value(
            value: auth,
            child: MaterialApp(
              home: Scaffold(
                body: LabourRollViewerSheet(
                  nowOverride: DateTime(2026, 12, 15),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Default view shows current day (15 Dec 2026) and its worker only
        expect(find.text('TODAY'), findsOneWidget);
        expect(find.text('Tue, 15 Dec 2026'), findsOneWidget);
        expect(find.text('Ramesh Kumar'), findsOneWidget);
        expect(find.text('Suresh Yadav'), findsNothing);

        // Switch to All By Date view -> defaults to Newest First (2027-01-03 above 2026-12-15)
        await tester.tap(find.byKey(const Key('labour_roll_all_dates_btn')));
        await tester.pumpAndSettle();

        final janGroupTopBefore = tester
            .getTopLeft(
              find.byKey(const Key('labour_roll_date_group_2027-01-03')),
            )
            .dy;
        final decGroupTopBefore = tester
            .getTopLeft(
              find.byKey(const Key('labour_roll_date_group_2026-12-15')),
            )
            .dy;
        expect(janGroupTopBefore, lessThan(decGroupTopBefore));

        // Toggle sort order to Oldest First -> 2026-12-15 now appears above 2027-01-03
        await tester.tap(find.byKey(const Key('labour_roll_sort_toggle_btn')));
        await tester.pumpAndSettle();
        expect(find.text('Date: Oldest First'), findsOneWidget);

        final janGroupTopAfter = tester
            .getTopLeft(
              find.byKey(const Key('labour_roll_date_group_2027-01-03')),
            )
            .dy;
        final decGroupTopAfter = tester
            .getTopLeft(
              find.byKey(const Key('labour_roll_date_group_2026-12-15')),
            )
            .dy;
        expect(decGroupTopAfter, lessThan(janGroupTopAfter));

        // Trigger the Year -> Month -> Day segmented list (Oldest First -> starts at 2026 Dec 1)
        await tester.tap(
          find.byKey(const Key('labour_roll_browse_timeline_btn')),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('labour_roll_year_2026')), findsOneWidget);
        expect(
          find.byKey(const Key('labour_roll_month_2026-12')),
          findsOneWidget,
        );

        // Expand Dec 2026 to verify Dec 1, 2026 row, then collapse it
        await tester.tap(
          find.byKey(const Key('labour_roll_month_toggle_2026-12')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('labour_roll_day_2026-12-01')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const Key('labour_roll_month_toggle_2026-12')),
        );
        await tester.pumpAndSettle();

        final janToggle = find.byKey(
          const Key('labour_roll_month_toggle_2027-01'),
        );
        await tester.ensureVisible(janToggle);
        await tester.tap(janToggle);
        await tester.pumpAndSettle();

        final jan3Row = find.byKey(const Key('labour_roll_day_2027-01-03'));
        await tester.ensureVisible(jan3Row);
        await tester.tap(jan3Row);
        await tester.pumpAndSettle();

        // Now viewing Jan 3, 2027
        expect(find.text('Sun, 03 Jan 2027'), findsOneWidget);
        expect(find.text('Suresh Yadav'), findsOneWidget);
        expect(find.text('Ramesh Kumar'), findsNothing);

        // Jump back to Today
        await tester.tap(find.byKey(const Key('labour_roll_jump_today_btn')));
        await tester.pumpAndSettle();

        expect(find.text('TODAY'), findsOneWidget);
        expect(find.text('Ramesh Kumar'), findsOneWidget);
      },
    );
  });
}
