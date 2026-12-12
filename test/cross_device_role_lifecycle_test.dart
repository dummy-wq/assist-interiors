import 'package:assist_interiors_dashboard/core/constants/app_constants.dart';
import 'package:assist_interiors_dashboard/core/permissions/app_permissions.dart';
import 'package:assist_interiors_dashboard/core/services/storage_service.dart';
import 'package:assist_interiors_dashboard/features/auth/models/user_model.dart';
import 'package:assist_interiors_dashboard/features/auth/state/auth_provider.dart';
import 'package:assist_interiors_dashboard/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Simulates a live Firestore `/users` + `/custom_roles` backend with exact
/// `SetOptions(merge: true)` semantics between two separate devices:
/// - Device A: Master Proprietor (`9900002257`)
/// - Device B: Staff / Applicant device
class SimulatedCloudBus {
  final Map<String, Map<String, dynamic>> usersCollection = {};
  final Map<String, Map<String, dynamic>> customRolesCollection = {};

  /// Mirrors Firestore `.set(payload, SetOptions(merge: true))`: keys present
  /// in [payload] (including `null` values) overwrite existing keys, while
  /// omitted keys stay untouched!
  void upsertUserMerge(String docId, Map<String, dynamic> payload) {
    final existing = Map<String, dynamic>.from(usersCollection[docId] ?? {});
    for (final entry in payload.entries) {
      existing[entry.key] = entry.value;
    }
    usersCollection[docId] = existing;
  }

  /// Pushes all active + pending users & custom roles from [source] into the
  /// simulated Firestore (matching `_saveUsersToStorage` + `_propagateUserToCloud`),
  /// including tombstones when a user was dismissed/rejected.
  void pushFromDevice(
    AuthProvider source, {
    List<AppUser> extraPropagated = const [],
  }) {
    for (final u in source.approvedUsers) {
      upsertUserMerge(u.id, u.toMap());
    }
    for (final u in source.pendingUsers) {
      upsertUserMerge(u.id, u.toMap());
    }
    for (final u in extraPropagated) {
      upsertUserMerge(u.id, u.toMap());
    }
    customRolesCollection.clear();
    for (final r in source.customRoles) {
      customRolesCollection[r.id] = r.toMap();
    }
  }

  /// Delivers live Firestore `/users` and `/custom_roles` snapshots to [target].
  void broadcastToDevice(AuthProvider target) {
    if (customRolesCollection.isNotEmpty) {
      target.applyRemoteCustomRoles(customRolesCollection.values.toList());
    }
    if (usersCollection.isNotEmpty) {
      target.applyRemoteUsers(usersCollection.values.toList());
    }
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'assist_clean_delivery_wiped_v3': true,
    });
    final prefs = await SharedPreferences.getInstance();
    await StorageService.init(prefs);
  });

  test(
    'Full two-device lifecycle across EVERY built-in role, custom role, '
    'custom->preset switch (merge-null regression), edit custom role, '
    'revert-to-pending, suspend/reactivate, and permanent removal',
    () async {
      final cloud = SimulatedCloudBus();

      // 1. Device A: Proprietor registers & logs in with a real password
      final proprietorDevice = AuthProvider();
      await proprietorDevice.registerProprietor(
        fullName: 'Proprietor',
        email: 'proprietor@assistinteriors.local',
        phone: '9900002257',
        password: 'RealNewPassword#99',
      );
      proprietorDevice.logout();
      final propLoggedIn = await proprietorDevice.loginAsync(
        '9900002257',
        'RealNewPassword#99',
      );
      expect(propLoggedIn, isTrue);
      expect(proprietorDevice.currentRole, UserRole.proprietor);
      expect(proprietorDevice.canViewFinancials, isTrue);
      cloud.pushFromDevice(proprietorDevice);

      // All non-proprietor built-in roles to exercise end-to-end
      final rolesToTest = <UserRole>[
        UserRole.sales,
        UserRole.projectManager,
        UserRole.designer,
        UserRole.accounts,
        UserRole.supervisor,
        UserRole.siteEngineer,
      ];

      for (int i = 0; i < rolesToTest.length; i++) {
        final role = rolesToTest[i];
        final phone = '981100220$i';
        const pass = 'StaffPass#123';

        // Separate isolated SharedPreferences before initializing Device B
        SharedPreferences.setMockInitialValues({
          'assist_clean_delivery_wiped_v3': true,
        });
        await StorageService.init(await SharedPreferences.getInstance());
        final staffDevice = AuthProvider();

        // 2. Staff signs up on Device B requesting [role]
        final pendingUser = staffDevice.signUp(
          fullName: 'Staff ${role.name}',
          phone: phone,
          requestedRole: role,
          password: pass,
          syncCloud: false,
        );
        expect(pendingUser.status, UserAccountStatus.pendingApproval);

        // Staff cannot sign in while pending
        expect(await staffDevice.loginAsync(phone, pass), isFalse);
        expect(staffDevice.lastAuthError, contains('pending approval'));

        // Push pending signup to cloud -> Proprietor receives incoming request
        cloud.pushFromDevice(staffDevice);
        cloud.broadcastToDevice(proprietorDevice);

        expect(
          proprietorDevice.pendingUsers.any(
            (u) => AuthProvider.normalizePhone(u.phone) == phone,
          ),
          isTrue,
          reason: 'Incoming request for ${role.name} must appear on Proprietor',
        );

        // 3. Proprietor approves the request on Device A
        final propPending = proprietorDevice.pendingUsers.firstWhere(
          (u) => AuthProvider.normalizePhone(u.phone) == phone,
        );
        expect(proprietorDevice.approveUser(propPending.id, role), isTrue);
        cloud.pushFromDevice(proprietorDevice);

        // Cloud broadcasts approval to Staff Device B -> Staff logs in!
        cloud.broadcastToDevice(staffDevice);
        final staffLoggedIn = await staffDevice.loginAsync(phone, pass);
        expect(
          staffLoggedIn,
          isTrue,
          reason: 'Approved ${role.name} must be able to sign in on Device B',
        );
        expect(staffDevice.currentRole, role);
        expect(staffDevice.currentUser?.hasCustomAccess, isFalse);

        // Verify strict finance isolation for every role
        if (role == UserRole.accounts) {
          expect(staffDevice.canViewFinancials, isTrue);
          expect(staffDevice.canViewScreen(6), isTrue);
        } else {
          expect(
            staffDevice.canViewFinancials,
            isFalse,
            reason: '${role.name} must NOT have access to financials',
          );
          expect(staffDevice.canViewScreen(6), isFalse);
        }

        // Verify Site Supervisor is strictly view-only on Projects, Materials & Muster Roll
        if (role == UserRole.supervisor) {
          expect(staffDevice.allowedTabIndices, equals([0, 2, 4]));
          expect(
            AppPermissions.canCreateProject(
              staffDevice.currentRole,
              user: staffDevice.currentUser,
            ),
            isFalse,
          );
          expect(
            AppPermissions.canManageMaterials(
              staffDevice.currentRole,
              user: staffDevice.currentUser,
            ),
            isFalse,
          );
          expect(
            AppPermissions.canLogMusterRoll(
              staffDevice.currentRole,
              user: staffDevice.currentUser,
            ),
            isFalse,
          );
        }
      }

      // 4. Deep live role-mutation test on the active logged-in staff device
      //    (currently logged in as the last role: Site Engineer on `9811002205`)
      const targetPhone = '9811002205';
      const targetPass = 'StaffPass#123';
      SharedPreferences.setMockInitialValues({
        'assist_clean_delivery_wiped_v3': true,
      });
      await StorageService.init(await SharedPreferences.getInstance());
      final liveStaffDevice = AuthProvider();
      cloud.broadcastToDevice(liveStaffDevice);
      expect(await liveStaffDevice.loginAsync(targetPhone, targetPass), isTrue);
      expect(liveStaffDevice.currentRole, UserRole.siteEngineer);

      final propStaffRecord = proprietorDevice.approvedUsers.firstWhere(
        (u) => AuthProvider.normalizePhone(u.phone) == targetPhone,
      );

      // 4a. Proprietor assigns a Custom Role ("Design & Sales Coordinator")
      final assignedCustom = proprietorDevice.updateApprovedUserAccess(
        userId: propStaffRecord.id,
        customRoleName: 'Design & Sales Coordinator',
        customPermissions: {
          AppPermissionKey.viewSalesScreen,
          AppPermissionKey.viewDesignScreen,
          AppPermissionKey.manageSales,
        },
        saveAsReusableRole: true,
      );
      expect(assignedCustom, isTrue);
      cloud.pushFromDevice(proprietorDevice);
      cloud.broadcastToDevice(liveStaffDevice);

      expect(liveStaffDevice.currentUser?.hasCustomAccess, isTrue);
      expect(
        liveStaffDevice.currentUser?.customRoleName,
        'Design & Sales Coordinator',
      );
      expect(liveStaffDevice.allowedTabIndices, equals([0, 1, 3]));
      expect(liveStaffDevice.canViewFinancials, isFalse);

      // 4b. Proprietor edits the saved Custom Role to add Tasks screen
      final savedRole = proprietorDevice.customRoles.firstWhere(
        (r) => r.name == 'Design & Sales Coordinator',
      );
      expect(
        proprietorDevice.updateCustomRole(
          roleId: savedRole.id,
          name: 'Design & Sales Lead',
          permissions: {
            AppPermissionKey.viewSalesScreen,
            AppPermissionKey.viewDesignScreen,
            AppPermissionKey.viewTasksScreen,
            AppPermissionKey.createTask,
          },
        ),
        isTrue,
      );
      cloud.pushFromDevice(proprietorDevice);
      cloud.broadcastToDevice(liveStaffDevice);

      expect(liveStaffDevice.currentUser?.customRoleName, 'Design & Sales Lead');
      expect(liveStaffDevice.allowedTabIndices, equals([0, 1, 3, 9]));

      // 4c. CRITICAL MERGE REGRESSION TEST: Proprietor switches staff from Custom
      //     Role BACK to a Built-in Role (Accounts). With Firestore merge:true,
      //     null customRoleId/customRoleName/customPermissions MUST overwrite old values!
      expect(
        proprietorDevice.updateApprovedUserAccess(
          userId: propStaffRecord.id,
          presetRole: UserRole.accounts,
        ),
        isTrue,
      );
      cloud.pushFromDevice(proprietorDevice);
      cloud.broadcastToDevice(liveStaffDevice);

      expect(liveStaffDevice.currentUser?.hasCustomAccess, isFalse);
      expect(liveStaffDevice.currentRole, UserRole.accounts);
      expect(liveStaffDevice.canViewFinancials, isTrue);

      // 4d. Proprietor switches staff from Accounts -> Designer -> finance access
      //     immediately disappears on liveStaffDevice!
      expect(
        proprietorDevice.updateApprovedUserAccess(
          userId: propStaffRecord.id,
          presetRole: UserRole.designer,
        ),
        isTrue,
      );
      cloud.pushFromDevice(proprietorDevice);
      cloud.broadcastToDevice(liveStaffDevice);

      expect(liveStaffDevice.currentRole, UserRole.designer);
      expect(liveStaffDevice.canViewFinancials, isFalse);

      // 5. Proprietor SUSPENDS active Designer -> liveStaffDevice immediately
      //    enters greyed-out suspended state, blocks all writes (e.g. adding
      //    drawings), and blocks re-login until reactivated!
      expect(proprietorDevice.suspendStaff(propStaffRecord.id), isTrue);
      cloud.pushFromDevice(proprietorDevice);
      cloud.broadcastToDevice(liveStaffDevice);

      expect(liveStaffDevice.isAuthenticated, isFalse);
      expect(liveStaffDevice.isSuspendedSession, isTrue);
      expect(StorageService.isSessionSuspended, isTrue);
      expect(liveStaffDevice.lastAuthError, contains('suspended'));

      // Designer attempts to add a drawing while suspended -> MUST be blocked!
      await StorageService.saveDesignItems([
        {'id': 'BLOCKED-DRW', 'title': 'Should Not Save'},
      ]);
      expect(
        StorageService.getDesignItems(),
        isEmpty,
        reason: 'Suspended designer must not be able to add items',
      );

      // Signing out clears suspended overlay, and logging back in stays blocked
      liveStaffDevice.logout();
      expect(liveStaffDevice.isSuspendedSession, isFalse);
      expect(
        await liveStaffDevice.loginAsync(targetPhone, targetPass),
        isFalse,
      );
      expect(liveStaffDevice.lastAuthError, contains('suspended'));

      // 6. Proprietor REACTIVATES staff -> liveStaffDevice can log back in and
      //    add drawings again!
      expect(proprietorDevice.reactivateStaff(propStaffRecord.id), isTrue);
      cloud.pushFromDevice(proprietorDevice);
      cloud.broadcastToDevice(liveStaffDevice);

      expect(await liveStaffDevice.loginAsync(targetPhone, targetPass), isTrue);
      expect(liveStaffDevice.isAuthenticated, isTrue);
      expect(liveStaffDevice.isSuspendedSession, isFalse);
      expect(StorageService.isSessionSuspended, isFalse);
      expect(liveStaffDevice.currentRole, UserRole.designer);

      // 7. Proprietor REVERTS approved staff back to Pending -> kicked out!
      expect(
        proprietorDevice.revertApprovedToPending(propStaffRecord.id),
        isTrue,
      );
      cloud.pushFromDevice(proprietorDevice);
      cloud.broadcastToDevice(liveStaffDevice);

      expect(liveStaffDevice.isAuthenticated, isFalse);
      expect(
        await liveStaffDevice.loginAsync(targetPhone, targetPass),
        isFalse,
      );

      // Re-approve so we can test permanent dismissal
      final rePending = proprietorDevice.pendingUsers.firstWhere(
        (u) => AuthProvider.normalizePhone(u.phone) == targetPhone,
      );
      expect(
        proprietorDevice.approveUser(rePending.id, UserRole.projectManager),
        isTrue,
      );
      cloud.pushFromDevice(proprietorDevice);
      cloud.broadcastToDevice(liveStaffDevice);
      expect(await liveStaffDevice.loginAsync(targetPhone, targetPass), isTrue);
      expect(liveStaffDevice.currentRole, UserRole.projectManager);

      // 8. Proprietor REMOVES (dismisses) staff -> document is DELETED from
      //    Firestore AND active sessions on other devices are immediately
      //    kicked out and permanently blocked!
      final toRemove = proprietorDevice.approvedUsers.firstWhere(
        (u) => AuthProvider.normalizePhone(u.phone) == targetPhone,
      );
      proprietorDevice.dismissStaff(toRemove.id);
      // Mirror _deleteUserFromCloud deleting the user doc from Firestore
      cloud.usersCollection.removeWhere(
        (docId, data) =>
            docId == toRemove.id ||
            AuthProvider.normalizePhone((data['phone'] ?? '').toString()) ==
                targetPhone,
      );
      cloud.pushFromDevice(proprietorDevice);
      expect(
        cloud.usersCollection.values.any(
          (d) =>
              AuthProvider.normalizePhone((d['phone'] ?? '').toString()) ==
              targetPhone,
        ),
        isFalse,
        reason: 'Dismissed user document must be deleted from database',
      );
      cloud.broadcastToDevice(liveStaffDevice);

      expect(liveStaffDevice.isAuthenticated, isFalse);
      expect(liveStaffDevice.lastAuthError, contains('removed'));
      expect(
        await liveStaffDevice.loginAsync(targetPhone, targetPass),
        isFalse,
      );

      // 9. Dismissed user re-submits Request Access with a NEW password,
      //    appears on Proprietor's pending list, gets re-approved as Sales,
      //    and logs right back in!
      const newPass = 'ReboundPass#789';
      final reRequested = await liveStaffDevice.signUpWithCloud(
        fullName: 'Staff Re-Applicant',
        phone: targetPhone,
        requestedRole: UserRole.sales,
        password: newPass,
      );
      expect(reRequested.status, UserAccountStatus.pendingApproval);
      cloud.pushFromDevice(liveStaffDevice);
      cloud.broadcastToDevice(proprietorDevice);

      final rePendingOnProp = proprietorDevice.pendingUsers.firstWhere(
        (u) => AuthProvider.normalizePhone(u.phone) == targetPhone,
      );
      expect(
        proprietorDevice.approveUser(rePendingOnProp.id, UserRole.sales),
        isTrue,
      );
      cloud.pushFromDevice(proprietorDevice);
      cloud.broadcastToDevice(liveStaffDevice);

      expect(await liveStaffDevice.loginAsync(targetPhone, newPass), isTrue);
      expect(liveStaffDevice.isAuthenticated, isTrue);
      expect(liveStaffDevice.currentRole, UserRole.sales);
    },
  );

  testWidgets(
    'Active Designer UI immediately turns greyed-out and unclickable when '
    'suspended via self-user doc stream, and restores live when reactivated',
    (tester) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final designerAuth = AuthProvider()
        ..establishTestSession(role: UserRole.designer);
      final activeDesigner = designerAuth.currentUser!;

      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: designerAuth,
          child: const AssistInteriorsApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('suspended_session_banner')),
        findsNothing,
      );

      // Simulate real-time `/users/{uid}` snapshot delivering `status: suspended`
      designerAuth.applyRemoteSelfUser(
        activeDesigner.copyWith(
          status: UserAccountStatus.suspended,
          updatedAt: DateTime.now(),
        ),
      );
      await tester.pumpAndSettle();

      expect(designerAuth.isSuspendedSession, isTrue);
      expect(
        find.byKey(const Key('suspended_session_banner')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('suspended_sign_out_btn')),
        findsOneWidget,
      );
      expect(find.byType(ColorFiltered), findsWidgets);

      // Simulate Proprietor reactivating Designer in real time -> un-greys live!
      designerAuth.applyRemoteSelfUser(
        activeDesigner.copyWith(
          status: UserAccountStatus.approved,
          updatedAt: DateTime.now(),
        ),
      );
      await tester.pumpAndSettle();

      expect(designerAuth.isSuspendedSession, isFalse);
      expect(designerAuth.isAuthenticated, isTrue);
      expect(
        find.byKey(const Key('suspended_session_banner')),
        findsNothing,
      );
    },
  );
}
