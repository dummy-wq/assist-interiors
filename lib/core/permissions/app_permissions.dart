import 'package:flutter/material.dart';

import '../constants/app_constants.dart';
import '../../features/auth/models/user_model.dart';

/// Granular, checkable capabilities that the Proprietor can assign to custom
/// roles or per-applicant access configurations.
/// Note: Staff/Role Governance (`canManageTeam`) is intentionally excluded and
/// reserved strictly for the Master Proprietor account to prevent privilege escalation.
enum AppPermissionKey {
  viewSalesScreen,
  viewProjectsScreen,
  viewDesignScreen,
  viewMaterialsScreen,
  viewAccountsScreen,
  viewTeamScreen,
  viewTasksScreen,
  manageSales,
  createProject,
  editProjectDetails,
  modifyProjectStatus,
  toggleOrReorderStages,
  addProjectPhotos,
  manageDesignAssets,
  manageMaterials,
  createTask,
  updateTaskStatus,
  deleteTask,
  manageVendors,
  manageAccounts,
  exportFinancials,
}

extension AppPermissionKeyMeta on AppPermissionKey {
  bool get isScreenVisibilityKey {
    switch (this) {
      case AppPermissionKey.viewSalesScreen:
      case AppPermissionKey.viewProjectsScreen:
      case AppPermissionKey.viewDesignScreen:
      case AppPermissionKey.viewMaterialsScreen:
      case AppPermissionKey.viewAccountsScreen:
      case AppPermissionKey.viewTeamScreen:
      case AppPermissionKey.viewTasksScreen:
        return true;
      default:
        return false;
    }
  }

  String get label {
    switch (this) {
      case AppPermissionKey.viewSalesScreen:
        return 'Show Sales Screen & Hub Category';
      case AppPermissionKey.viewProjectsScreen:
        return 'Show Projects & Muster Roll Screen';
      case AppPermissionKey.viewDesignScreen:
        return 'Show Drawings Screen';
      case AppPermissionKey.viewMaterialsScreen:
        return 'Show Material Requests Screen';
      case AppPermissionKey.viewAccountsScreen:
        return 'Show Accounts & Financial Details';
      case AppPermissionKey.viewTeamScreen:
        return 'Show Team Directory Screen';
      case AppPermissionKey.viewTasksScreen:
        return 'Show Tasks Screen';
      case AppPermissionKey.manageSales:
        return 'Manage Sales Leads & Pipeline';
      case AppPermissionKey.createProject:
        return 'Create & Launch Projects';
      case AppPermissionKey.editProjectDetails:
        return 'Edit Project Details';
      case AppPermissionKey.modifyProjectStatus:
        return 'Modify Project Status / Delays';
      case AppPermissionKey.toggleOrReorderStages:
        return 'Update Stages & Muster Roll Attendance';
      case AppPermissionKey.addProjectPhotos:
        return 'Capture & Attach Site Photos';
      case AppPermissionKey.manageDesignAssets:
        return 'Upload & Manage Design Deliverables';
      case AppPermissionKey.manageMaterials:
        return 'Create & Update Material Requests';
      case AppPermissionKey.createTask:
        return 'Create & Assign Tasks / Milestones';
      case AppPermissionKey.updateTaskStatus:
        return 'Complete & Update Task Deliverables';
      case AppPermissionKey.deleteTask:
        return 'Delete Tasks';
      case AppPermissionKey.manageVendors:
        return 'Onboard & Manage Vendors';
      case AppPermissionKey.manageAccounts:
        return 'Create Invoices, Receipts & Expenses';
      case AppPermissionKey.exportFinancials:
        return 'View & Export Financial P&L Reports';
    }
  }

  String get category {
    switch (this) {
      case AppPermissionKey.viewSalesScreen:
      case AppPermissionKey.viewProjectsScreen:
      case AppPermissionKey.viewDesignScreen:
      case AppPermissionKey.viewMaterialsScreen:
      case AppPermissionKey.viewAccountsScreen:
      case AppPermissionKey.viewTeamScreen:
      case AppPermissionKey.viewTasksScreen:
        return 'Visible Screens & Hub Categories';
      case AppPermissionKey.manageSales:
        return 'Sales & Client Pipeline';
      case AppPermissionKey.createProject:
      case AppPermissionKey.editProjectDetails:
      case AppPermissionKey.modifyProjectStatus:
      case AppPermissionKey.toggleOrReorderStages:
      case AppPermissionKey.addProjectPhotos:
      case AppPermissionKey.manageMaterials:
        return 'Projects, Materials & Site Execution';
      case AppPermissionKey.manageDesignAssets:
        return 'Design Studio';
      case AppPermissionKey.createTask:
      case AppPermissionKey.updateTaskStatus:
      case AppPermissionKey.deleteTask:
        return 'Tasks & Milestones';
      case AppPermissionKey.manageVendors:
      case AppPermissionKey.manageAccounts:
      case AppPermissionKey.exportFinancials:
        return 'Accounts & Finance (Restricted)';
    }
  }

  IconData get icon {
    switch (this) {
      case AppPermissionKey.viewSalesScreen:
        return Icons.campaign_outlined;
      case AppPermissionKey.viewProjectsScreen:
        return Icons.apartment_outlined;
      case AppPermissionKey.viewDesignScreen:
        return Icons.draw_outlined;
      case AppPermissionKey.viewMaterialsScreen:
        return Icons.inventory_2_outlined;
      case AppPermissionKey.viewAccountsScreen:
        return Icons.account_balance_wallet_outlined;
      case AppPermissionKey.viewTeamScreen:
        return Icons.badge_outlined;
      case AppPermissionKey.viewTasksScreen:
        return Icons.task_alt_outlined;
      case AppPermissionKey.manageSales:
        return Icons.campaign_rounded;
      case AppPermissionKey.createProject:
        return Icons.add_business_rounded;
      case AppPermissionKey.editProjectDetails:
        return Icons.edit_note_rounded;
      case AppPermissionKey.modifyProjectStatus:
        return Icons.flag_outlined;
      case AppPermissionKey.toggleOrReorderStages:
        return Icons.checklist_rounded;
      case AppPermissionKey.addProjectPhotos:
        return Icons.add_a_photo_outlined;
      case AppPermissionKey.manageDesignAssets:
        return Icons.draw_rounded;
      case AppPermissionKey.manageMaterials:
        return Icons.inventory_2_rounded;
      case AppPermissionKey.createTask:
        return Icons.add_task_rounded;
      case AppPermissionKey.updateTaskStatus:
        return Icons.task_alt_rounded;
      case AppPermissionKey.deleteTask:
        return Icons.delete_outline_rounded;
      case AppPermissionKey.manageVendors:
        return Icons.storefront_outlined;
      case AppPermissionKey.manageAccounts:
        return Icons.receipt_long_rounded;
      case AppPermissionKey.exportFinancials:
        return Icons.analytics_outlined;
    }
  }
}

/// Centralized Role-Based Access Control (RBAC) Permissions System.
/// Supports both built-in [UserRole] templates and custom Proprietor-configured
/// per-role / per-user [AppPermissionKey] sets.
class AppPermissions {
  AppPermissions._();

  /// Returns the canonical permission set for any built-in [UserRole].
  static Set<AppPermissionKey> defaultPermissionsForRole(UserRole role) {
    switch (role) {
      case UserRole.proprietor:
        return Set<AppPermissionKey>.from(AppPermissionKey.values);
      case UserRole.sales:
        return const {
          AppPermissionKey.viewSalesScreen,
          AppPermissionKey.viewProjectsScreen,
          AppPermissionKey.manageSales,
        };
      case UserRole.projectManager:
        return const {
          AppPermissionKey.viewProjectsScreen,
          AppPermissionKey.viewDesignScreen,
          AppPermissionKey.viewMaterialsScreen,
          AppPermissionKey.viewTasksScreen,
          AppPermissionKey.createProject,
          AppPermissionKey.editProjectDetails,
          AppPermissionKey.modifyProjectStatus,
          AppPermissionKey.toggleOrReorderStages,
          AppPermissionKey.addProjectPhotos,
          AppPermissionKey.manageDesignAssets,
          AppPermissionKey.manageMaterials,
          AppPermissionKey.createTask,
          AppPermissionKey.updateTaskStatus,
          AppPermissionKey.deleteTask,
          AppPermissionKey.manageVendors,
        };
      case UserRole.designer:
        return const {
          AppPermissionKey.viewDesignScreen,
          AppPermissionKey.viewProjectsScreen,
          AppPermissionKey.viewTasksScreen,
          AppPermissionKey.toggleOrReorderStages,
          AppPermissionKey.addProjectPhotos,
          AppPermissionKey.manageDesignAssets,
          AppPermissionKey.updateTaskStatus,
        };
      case UserRole.accounts:
        return const {
          AppPermissionKey.viewAccountsScreen,
          AppPermissionKey.viewProjectsScreen,
          AppPermissionKey.viewMaterialsScreen,
          AppPermissionKey.manageMaterials,
          AppPermissionKey.manageVendors,
          AppPermissionKey.manageAccounts,
          AppPermissionKey.exportFinancials,
        };
      case UserRole.supervisor:
        // View-only on Projects, Material Requests & Muster Roll, plus adding site photos by default.
        return const {
          AppPermissionKey.viewProjectsScreen,
          AppPermissionKey.viewMaterialsScreen,
          AppPermissionKey.addProjectPhotos,
        };
      case UserRole.siteEngineer:
        return const {
          AppPermissionKey.viewProjectsScreen,
          AppPermissionKey.viewDesignScreen,
          AppPermissionKey.viewMaterialsScreen,
          AppPermissionKey.viewTasksScreen,
          AppPermissionKey.editProjectDetails,
          AppPermissionKey.modifyProjectStatus,
          AppPermissionKey.toggleOrReorderStages,
          AppPermissionKey.addProjectPhotos,
          AppPermissionKey.manageMaterials,
          AppPermissionKey.createTask,
          AppPermissionKey.updateTaskStatus,
        };
    }
  }

  /// Resolves the effective permission set for [user] (or [role] fallback).
  /// Pending or rejected users always receive an empty set (deny by default).
  static Set<AppPermissionKey> resolvePermissions(
    UserRole role, {
    AppUser? user,
  }) {
    if (user != null) {
      if (user.status != UserAccountStatus.approved) {
        return const <AppPermissionKey>{};
      }
      if (user.role == UserRole.proprietor && !user.hasCustomAccess) {
        return Set<AppPermissionKey>.from(AppPermissionKey.values);
      }
      if (user.hasCustomAccess) {
        return Set<AppPermissionKey>.from(
          user.customPermissions ?? const <AppPermissionKey>{},
        );
      }
      return defaultPermissionsForRole(user.role);
    }
    return defaultPermissionsForRole(role);
  }

  static bool hasPermission(
    UserRole role,
    AppPermissionKey key, {
    AppUser? user,
  }) {
    return resolvePermissions(role, user: user).contains(key);
  }

  // ===============================================================
  // 1. Projects & Architecture Portfolio
  // ===============================================================

  /// Whether this role/user can create new projects/sites.
  static bool canCreateProject(UserRole role, {AppUser? user}) =>
      hasPermission(role, AppPermissionKey.createProject, user: user);

  /// Whether this role/user can edit project metadata (budget, client, handover, PM, etc.).
  static bool canEditProjectDetails(UserRole role, {AppUser? user}) =>
      hasPermission(role, AppPermissionKey.editProjectDetails, user: user);

  /// Whether this role/user can mark project delay or archive/delete projects.
  static bool canModifyProjectStatus(UserRole role, {AppUser? user}) =>
      hasPermission(role, AppPermissionKey.modifyProjectStatus, user: user);

  /// Whether this role/user can check off, add, or reorder physical site stages.
  static bool canToggleOrReorderStages(UserRole role, {AppUser? user}) =>
      hasPermission(role, AppPermissionKey.toggleOrReorderStages, user: user);

  /// Whether this role/user can capture or attach site photos to a project.
  static bool canAddProjectPhotos(UserRole role, {AppUser? user}) =>
      hasPermission(role, AppPermissionKey.addProjectPhotos, user: user);

  /// Whether this role/user can upload, modify, or delete architectural design deliverables.
  static bool canManageDesignAssets(UserRole role, {AppUser? user}) =>
      hasPermission(role, AppPermissionKey.manageDesignAssets, user: user);

  /// Whether this role/user can create, update, archive, or delete material requests.
  static bool canManageMaterials(UserRole role, {AppUser? user}) =>
      hasPermission(role, AppPermissionKey.manageMaterials, user: user);

  /// Whether this role/user can log or edit Muster Roll / Labour Attendance entries.
  static bool canLogMusterRoll(UserRole role, {AppUser? user}) =>
      canToggleOrReorderStages(role, user: user) ||
      canEditProjectDetails(role, user: user) ||
      canCreateProject(role, user: user);

  // ===============================================================
  // 2. Tasks & Site Deliverables
  // ===============================================================

  /// Whether this role/user can author and assign new tasks or milestones.
  static bool canCreateTask(UserRole role, {AppUser? user}) =>
      hasPermission(role, AppPermissionKey.createTask, user: user);

  /// Whether this role/user can check off, execute, or update deliverables.
  static bool canUpdateTaskStatus(UserRole role, {AppUser? user}) =>
      hasPermission(role, AppPermissionKey.updateTaskStatus, user: user);

  /// Whether this role/user can delete deliverables.
  static bool canDeleteTask(UserRole role, {AppUser? user}) =>
      hasPermission(role, AppPermissionKey.deleteTask, user: user);

  // ===============================================================
  // 3. Vendors & Trade Suppliers
  // ===============================================================

  /// Whether this role/user can register or edit trade partner profiles.
  static bool canManageVendors(UserRole role, {AppUser? user}) =>
      hasPermission(role, AppPermissionKey.manageVendors, user: user);

  // ===============================================================
  // 4. Accounts, Invoicing & Billing Ledgers
  // ===============================================================

  /// Whether this role/user can create client invoices and log expense vouchers.
  static bool canManageAccounts(UserRole role, {AppUser? user}) =>
      hasPermission(role, AppPermissionKey.manageAccounts, user: user);

  /// Whether this role/user can export P&L reports and view financial movement details.
  static bool canExportFinancials(UserRole role, {AppUser? user}) =>
      hasPermission(role, AppPermissionKey.exportFinancials, user: user);

  /// Strictly gates ALL financial figures, budgets, contract values, receivables,
  /// cash flow, spent amounts, costs, and Accounts access to Master Admin & Accounts
  /// (or a custom role explicitly granted Accounts/Financial permissions by Master Admin).
  static bool canViewFinancials(UserRole role, {AppUser? user}) {
    if (user != null && user.status != UserAccountStatus.approved) {
      return false;
    }
    if (canManageTeam(role, user: user)) return true;
    final perms = resolvePermissions(role, user: user);
    return perms.contains(AppPermissionKey.viewAccountsScreen) ||
        perms.contains(AppPermissionKey.manageAccounts) ||
        perms.contains(AppPermissionKey.exportFinancials);
  }

  /// Determines whether [tabIndex] is visible/accessible to [role] / [user].
  /// Indices: 0=Hub, 1=Sales, 2=Projects, 3=Drawings, 4=Materials, 6=Accounts, 7=Team, 9=Tasks.
  /// (Indices 5 and 8 are retired modules and always return false.)
  static bool canViewScreen(int tabIndex, UserRole role, {AppUser? user}) {
    if (tabIndex == 5 || tabIndex == 8) return false;
    if (user != null && user.status != UserAccountStatus.approved) {
      return false;
    }
    if (tabIndex == 0) return true;
    if (canManageTeam(role, user: user)) return true;

    final perms = resolvePermissions(role, user: user);
    switch (tabIndex) {
      case 1:
        return perms.contains(AppPermissionKey.viewSalesScreen) ||
            perms.contains(AppPermissionKey.manageSales);
      case 2:
        return perms.contains(AppPermissionKey.viewProjectsScreen) ||
            perms.contains(AppPermissionKey.createProject) ||
            perms.contains(AppPermissionKey.editProjectDetails) ||
            perms.contains(AppPermissionKey.modifyProjectStatus) ||
            perms.contains(AppPermissionKey.toggleOrReorderStages) ||
            perms.contains(AppPermissionKey.addProjectPhotos);
      case 3:
        return perms.contains(AppPermissionKey.viewDesignScreen) ||
            perms.contains(AppPermissionKey.manageDesignAssets);
      case 4:
        return perms.contains(AppPermissionKey.viewMaterialsScreen) ||
            perms.contains(AppPermissionKey.manageMaterials);
      case 6:
        return canViewFinancials(role, user: user);
      case 7:
        return perms.contains(AppPermissionKey.viewTeamScreen);
      case 9:
        return perms.contains(AppPermissionKey.viewTasksScreen) ||
            perms.contains(AppPermissionKey.createTask) ||
            perms.contains(AppPermissionKey.updateTaskStatus) ||
            perms.contains(AppPermissionKey.deleteTask);
      default:
        return false;
    }
  }

  /// Ordered list of active tab indices allowed for [role] / [user] (always includes Hub `0`).
  static List<int> allowedTabIndices(UserRole role, {AppUser? user}) {
    const candidates = <int>[0, 1, 2, 3, 4, 6, 7, 9];
    return [
      for (final idx in candidates)
        if (canViewScreen(idx, role, user: user)) idx,
    ];
  }

  // ===============================================================
  // 5. Sales & Lead Acquisition
  // ===============================================================

  /// Whether this role/user can create new leads, update pipeline stages, or schedule calls.
  static bool canManageSales(UserRole role, {AppUser? user}) =>
      hasPermission(role, AppPermissionKey.manageSales, user: user);

  // ===============================================================
  // 6. Team & Staff Governance (STRICTLY MASTER PROPRIETOR ONLY)
  // ===============================================================

  /// Strictly limited to built-in Proprietor (Master Owner). Custom roles can
  /// never acquire team-governance or role-authoring privileges.
  static bool canManageTeam(UserRole role, {AppUser? user}) {
    if (user != null) {
      return user.status == UserAccountStatus.approved &&
          user.role == UserRole.proprietor &&
          !user.hasCustomAccess;
    }
    return role == UserRole.proprietor;
  }

  // ===============================================================
  // Descriptive Badges & Explainers
  // ===============================================================

  static String getRoleAccessSummary(UserRole role, {AppUser? user}) {
    if (user != null && user.hasCustomAccess) {
      final count = resolvePermissions(role, user: user).length;
      final label =
          (user.customRoleName != null &&
              user.customRoleName!.trim().isNotEmpty)
          ? 'Custom Role'
          : role.title;
      return '$label • $count Permission${count == 1 ? '' : 's'}';
    }
    switch (role) {
      case UserRole.proprietor:
        return 'Full Studio Authority';
      case UserRole.projectManager:
        return 'Operations & Sites Lead';
      case UserRole.designer:
        return 'Creative & Stage Progress';
      case UserRole.supervisor:
        return 'View Projects, Materials, Muster Roll & Add Photos';
      case UserRole.siteEngineer:
        return 'Site Engineering, Snags & Stage Progress';
      case UserRole.accounts:
        return 'Finance & Billing Lead (Projects Read-Only)';
      case UserRole.sales:
        return 'Client Acquisition (Projects Read-Only)';
    }
  }
}
