import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:assist_interiors_dashboard/core/constants/app_constants.dart';
import 'package:assist_interiors_dashboard/core/permissions/app_permissions.dart';
import 'package:assist_interiors_dashboard/core/services/storage_service.dart';
import 'package:assist_interiors_dashboard/features/auth/state/auth_provider.dart';
import 'package:assist_interiors_dashboard/features/team/widgets/role_permission_config_dialog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'assist_clean_delivery_wiped_v3': true,
    });
    await StorageService.init(await SharedPreferences.getInstance());
    await StorageService.clearAll();
    await StorageService.clearUsers();
  });

  test('Site Supervisor can add project photos by default', () {
    expect(
      AppPermissions.defaultPermissionsForRole(UserRole.supervisor),
      contains(AppPermissionKey.addProjectPhotos),
    );
    expect(
      AppPermissions.canAddProjectPhotos(UserRole.supervisor),
      isTrue,
    );
    // Still does NOT have financial access by default
    expect(
      AppPermissions.canViewFinancials(UserRole.supervisor),
      isFalse,
    );
  });

  testWidgets(
    'Proprietor can edit an employee permissions directly without creating a new role',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final auth = AuthProvider()
        ..establishTestSession(
          role: UserRole.proprietor,
          seedTeamDirectory: false,
        );

      // Sign up and approve a Site Supervisor
      auth.signUp(
        fullName: 'Vikram Rao',
        email: 'vikram@assistinteriors.in',
        phone: '9876543211',
        requestedRole: UserRole.supervisor,
        password: 'Password#123',
      );
      final applicant = auth.pendingUsers.first;
      expect(auth.approveUser(applicant.id, UserRole.supervisor), isTrue);
      expect(auth.customRoles, isEmpty);

      final approved = auth.approvedUsers.firstWhere((u) => u.id == applicant.id);
      expect(approved.effectiveRoleTitle, UserRole.supervisor.title);
      expect(
        AppPermissions.canAddProjectPhotos(approved.role, user: approved),
        isTrue,
      );
      expect(
        AppPermissions.canManageMaterials(approved.role, user: approved),
        isFalse,
      );

      // Open RolePermissionConfigDialog in Edit Permissions mode with blank role name
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: auth,
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () =>
                      RolePermissionConfigDialog.showForApplicantOrStaff(
                        context,
                        targetUser: approved,
                        isPendingApproval: false,
                      ),
                  child: const Text('Open Editor'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open Editor'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('role_mode_custom_tab')));
      await tester.pumpAndSettle();

      // Leave custom role name blank and grant Create & Update Material Requests
      final matCheckbox = find.text('Create & Update Material Requests');
      await tester.ensureVisible(matCheckbox);
      await tester.tap(matCheckbox);
      await tester.pumpAndSettle();

      final saveBtn = find.text('Save Access');
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      // No new reusable role created; keeps Site Supervisor title; permission applied
      expect(auth.customRoles, isEmpty);
      final updated = auth.approvedUsers.firstWhere((u) => u.id == approved.id);
      expect(updated.role, UserRole.supervisor);
      expect(updated.effectiveRoleTitle, UserRole.supervisor.title);
      expect(
        AppPermissions.canManageMaterials(updated.role, user: updated),
        isTrue,
      );
      expect(
        AppPermissions.canAddProjectPhotos(updated.role, user: updated),
        isTrue,
      );
    },
  );
}
