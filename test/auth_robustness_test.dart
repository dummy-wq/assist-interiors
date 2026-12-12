import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:assist_interiors_dashboard/core/constants/app_constants.dart';
import 'package:assist_interiors_dashboard/core/permissions/app_permissions.dart';
import 'package:assist_interiors_dashboard/core/services/storage_service.dart';
import 'package:assist_interiors_dashboard/features/auth/dialogs/change_own_password_dialog.dart';
import 'package:assist_interiors_dashboard/features/auth/models/user_model.dart';
import 'package:assist_interiors_dashboard/features/auth/state/auth_provider.dart';
import 'package:assist_interiors_dashboard/features/dashboard/views/studio_settings_archive_screen.dart';
import 'package:assist_interiors_dashboard/features/dashboard/widgets/studio_side_pane_drawer.dart';
import 'package:assist_interiors_dashboard/main.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await StorageService.init();
    await StorageService.clearAll();
    await StorageService.clearUsers();
  });

  group('Production Authentication & Session Hardening', () {
    test('fresh AuthProvider starts unauthenticated with zero demo accounts or privileges', () {
      final auth = AuthProvider();

      expect(auth.isAuthenticated, isFalse);
      expect(auth.currentUser, isNull);
      expect(auth.currentRole, UserRole.supervisor);
      expect(auth.canManageTeam, isFalse);
      expect(auth.can(AppPermissionKey.createProject), isFalse);
      expect(auth.can(AppPermissionKey.manageAccounts), isFalse);
      expect(auth.approvedUsers, isEmpty);
      expect(auth.pendingUsers, isEmpty);
      expect(auth.needsProprietorSetup, isTrue);
    });

    test('registerProprietor bootstraps single Proprietor, hashes password, and blocks second Proprietor', () async {
      final auth = AuthProvider();
      expect(auth.needsProprietorSetup, isTrue);

      final created = await auth.registerProprietor(
        fullName: 'Arjun Kapoor',
        email: 'arjun@assistinteriors.in',
        phone: '+91 98101 22334',
        password: 'OwnerPassword#2026',
      );
      expect(created, isTrue);
      expect(auth.isAuthenticated, isTrue);
      expect(auth.needsProprietorSetup, isFalse);
      expect(auth.currentRole, UserRole.proprietor);
      expect(auth.canManageTeam, isTrue);
      expect(auth.currentUser?.passwordHash, isNotNull);
      expect(auth.currentUser?.passwordSalt, isNotNull);

      // Second Proprietor registration is strictly rejected
      final duplicate = await auth.registerProprietor(
        fullName: 'Intruder',
        email: 'intruder@studio.in',
        phone: '+91 99999 88888',
        password: 'Password#123',
      );
      expect(duplicate, isFalse);
      expect(auth.lastAuthError, contains('already configured'));

      // Logout and verify sign-in works with both email and 10-digit phone
      auth.logout();
      expect(auth.isAuthenticated, isFalse);

      expect(
        auth.login('ARJUN@assistinteriors.in', 'OwnerPassword#2026'),
        isTrue,
      );
      auth.logout();
      expect(auth.login('9810122334', 'OwnerPassword#2026'), isTrue);
      expect(auth.currentUser?.fullName, 'Arjun Kapoor');
    });

    test('mandatory password verification rejects unhashed accounts, wrong passwords, and triggers brute-force lockout', () async {
      final auth = AuthProvider();
      await auth.registerProprietor(
        fullName: 'Arjun Kapoor',
        email: 'arjun@assistinteriors.in',
        phone: '+91 98101 22334',
        password: 'OwnerPassword#2026',
      );
      auth.logout();

      // Short password rejected immediately
      expect(auth.login('arjun@assistinteriors.in', '123'), isFalse);

      // 5 consecutive wrong password attempts trigger lockout
      for (int i = 0; i < 5; i++) {
        expect(auth.login('arjun@assistinteriors.in', 'WrongPass#$i'), isFalse);
      }

      expect(auth.isLockedOut, isTrue);
      expect(auth.lockoutRemainingSeconds, greaterThan(0));

      // Even the correct password is blocked while locked out
      expect(
        auth.login('arjun@assistinteriors.in', 'OwnerPassword#2026'),
        isFalse,
      );
      expect(auth.lastAuthError, contains('Too many failed sign-in attempts'));

      // Unhashed legacy/tampered user record cannot bypass password check
      await StorageService.clearUsers();
      await StorageService.saveApprovedUsers([
        AppUser(
          id: 'USR-UNHASHED',
          fullName: 'Tampered User',
          email: 'tampered@studio.in',
          phone: '+91 98765 00009',
          role: UserRole.designer,
          status: UserAccountStatus.approved,
          createdAt: DateTime(2026, 1, 1),
        ).toMap(),
      ]);
      final reloaded = AuthProvider();
      expect(reloaded.login('tampered@studio.in', 'AnyPassword#123'), isFalse);
      expect(reloaded.lastAuthError, contains('Password not configured'));
    });

    test('invited staff login and self-service changeOwnPassword enforce current password and rotate credentials', () async {
      final auth = AuthProvider();
      await auth.registerProprietor(
        fullName: 'Arjun Kapoor',
        email: 'arjun@assistinteriors.in',
        phone: '+91 98101 22334',
        password: 'OwnerPassword#2026',
      );

      final invited = auth.inviteStaffMember(
        fullName: 'Neha Kulkarni',
        email: 'neha@assistinteriors.in',
        phone: '+91 98204 55667',
        initialPassword: 'InitialPass#1',
        role: UserRole.accounts,
      );
      expect(invited, isNotNull);
      expect(invited!.passwordHash, isNotNull);

      auth.logout();

      // Invited staff logs in with phone + initial password
      expect(auth.login('+91 98204 55667', 'InitialPass#1'), isTrue);
      expect(auth.currentRole, UserRole.accounts);

      // Wrong current password rejected during changeOwnPassword
      final badChange = await auth.changeOwnPassword(
        currentPassword: 'WrongCurrentPassword',
        newPassword: 'UpdatedPass#2027',
      );
      expect(badChange, isFalse);
      expect(auth.lastAuthError, contains('Current password is incorrect'));

      // Valid self-service password change succeeds
      final changed = await auth.changeOwnPassword(
        currentPassword: 'InitialPass#1',
        newPassword: 'UpdatedPass#2027',
      );
      expect(changed, isTrue);

      auth.logout();
      expect(auth.login('neha@assistinteriors.in', 'InitialPass#1'), isFalse);
      expect(auth.login('neha@assistinteriors.in', 'UpdatedPass#2027'), isTrue);
    });
  });

  group('LoginScreen UI & Zero Demo Controls Verification', () {
    testWidgets(
      'fresh app renders Sign In / Request Access (no Initial Proprietor Setup), logs in as built-in Proprietor into Hub, and supports staff Request Access after sign-out',
      (tester) async {
        tester.view.physicalSize = const Size(1024, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final auth = AuthProvider();
        await auth.registerProprietor(
          fullName: 'Proprietor',
          email: 'proprietor@assistinteriors.local',
          phone: '9900002257',
          password: 'RealNewPassword#99',
        );
        auth.logout();
        await tester.pumpWidget(
          ChangeNotifierProvider<AuthProvider>.value(
            value: auth,
            child: const AssistInteriorsApp(),
          ),
        );
        await tester.pumpAndSettle();

        // Fresh launch opens standard Staff Sign In / Request Access screen (production ready)
        expect(find.text('Create Proprietor Account'), findsNothing);
        expect(find.text('Set Up Initial Proprietor Account'), findsNothing);
        expect(find.text('Forgot Password?'), findsNothing);
        expect(find.text('Staff Sign In'), findsOneWidget);
        expect(find.text('Request Access'), findsOneWidget);

        // Old hardcoded fallback password must be rejected
        await tester.enterText(
          find.byKey(const Key('login_identifier_field')),
          '9900002257',
        );
        await tester.enterText(
          find.byKey(const Key('login_password_field')),
          'password 123',
        );
        await tester.tap(find.byKey(const Key('auth_submit_btn')));
        await tester.pumpAndSettle();
        expect(auth.isAuthenticated, isFalse);

        // New real password succeeds
        await tester.enterText(
          find.byKey(const Key('login_password_field')),
          'RealNewPassword#99',
        );
        await tester.tap(find.byKey(const Key('auth_submit_btn')));
        await tester.pumpAndSettle();

        // Lands directly in authenticated Hub (dismiss first-visit onboarding guide if shown)
        expect(auth.isAuthenticated, isTrue);
        if (find.text('Skip').evaluate().isNotEmpty) {
          await tester.tap(find.text('Skip'));
          await tester.pumpAndSettle();
        }
        expect(find.text('Hub'), findsWidgets);

        // Open Left Side Pane: verify ZERO demo controls and presence of Change Password
        await tester.tap(find.byKey(const Key('left_side_pane_btn')));
        await tester.pumpAndSettle();
        expect(find.text('DEMO ROLE SWAP'), findsNothing);
        expect(find.byTooltip('Switch Demo Role'), findsNothing);
        expect(
          find.byKey(const Key('side_pane_change_password_btn')),
          findsOneWidget,
        );

        // Open Change Password dialog and close it
        final changePwdBtn = find.byKey(
          const Key('side_pane_change_password_btn'),
        );
        await tester.ensureVisible(changePwdBtn);
        await tester.tap(changePwdBtn);
        await tester.pumpAndSettle();
        expect(find.byType(ChangeOwnPasswordDialog), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();

        // Open Studio Settings screen: verify ZERO demo role controls
        await tester.tap(find.byKey(const Key('left_side_pane_btn')));
        await tester.pumpAndSettle();
        final openSettingsBtn = find.byKey(
          const Key('side_pane_open_settings_btn'),
        );
        await tester.ensureVisible(openSettingsBtn);
        await tester.tap(openSettingsBtn);
        await tester.pumpAndSettle();

        expect(find.byType(StudioSettingsArchiveScreen), findsOneWidget);
        expect(find.text('ACTIVE DEMO ROLE'), findsNothing);
        expect(find.text('Change Account Password'), findsOneWidget);

        Navigator.of(tester.element(find.byType(StudioSettingsArchiveScreen)))
            .pop();
        await tester.pumpAndSettle();

        // Sign out -> now shows Staff Sign In / Request Access tabs (Proprietor already exists)
        auth.logout();
        await tester.pumpAndSettle();

        expect(find.text('Staff Sign In'), findsOneWidget);
        expect(find.text('Request Access'), findsOneWidget);

        // Switch to Request Access and register a staff member
        await tester.tap(find.text('Request Access'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('signup_name_field')),
          'Priya Menon',
        );
        await tester.enterText(
          find.byKey(const Key('signup_phone_field')),
          '9833445566',
        );
        await tester.enterText(
          find.byKey(const Key('login_password_field')),
          'PriyaPass#99',
        );
        await tester.enterText(
          find.byKey(const Key('signup_confirm_password_field')),
          'PriyaPass#99',
        );
        await tester.ensureVisible(find.byKey(const Key('auth_submit_btn')));
        await tester.tap(find.byKey(const Key('auth_submit_btn')));
        await tester.pumpAndSettle();

        expect(find.text('Request Submitted'), findsOneWidget);
        expect(auth.pendingUsers.length, 1);

        // Return to Sign In and log in as Proprietor via phone
        await tester.tap(find.text('Back to Sign In'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const Key('login_identifier_field')),
          '9900002257',
        );
        await tester.enterText(
          find.byKey(const Key('login_password_field')),
          'RealNewPassword#99',
        );
        await tester.tap(find.byKey(const Key('auth_submit_btn')));
        await tester.pumpAndSettle();

        expect(auth.isAuthenticated, isTrue);
        expect(auth.currentRole, UserRole.proprietor);
        expect(find.byType(StudioSidePaneDrawer), findsNothing);
      },
    );
  });
}
