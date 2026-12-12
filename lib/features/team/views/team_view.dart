import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_sizes.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/app_notification.dart';
import '../../../core/widgets/expanded_detail_dialog.dart';
import '../../../core/widgets/screen_filter_button.dart';
import '../../../core/widgets/stat_card.dart';
import '../../../core/widgets/stat_strip.dart';
import '../../../core/widgets/screen_layout.dart';
import '../../auth/models/user_model.dart';
import '../../auth/state/auth_provider.dart';
import '../widgets/reset_password_dialog.dart';
import '../widgets/role_permission_config_dialog.dart';
import '../widgets/staff_management_sheet.dart';
import '../../../core/services/phone_call_service.dart';

class TeamView extends StatefulWidget {
  const TeamView({super.key});

  @override
  State<TeamView> createState() => _TeamViewState();
}

class _TeamViewState extends State<TeamView> {
  String _selectedRoleFilter = 'All';

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final allMembers = auth.approvedUsers;
    final pendingList = auth.pendingUsers;

    final adminMembers = allMembers
        .where((m) => m.role == UserRole.proprietor)
        .toList();
    final staffMembers = allMembers
        .where((m) => m.role != UserRole.proprietor)
        .toList();

    final filteredMembers = _selectedRoleFilter == 'All'
        ? staffMembers
        : _selectedRoleFilter == 'Custom'
        ? staffMembers.where((m) => m.hasCustomAccess).toList()
        : staffMembers
              .where(
                (m) =>
                    m.role.title.contains(_selectedRoleFilter) ||
                    m.effectiveRoleTitle.contains(_selectedRoleFilter),
              )
              .toList();

    final supervisorsCount = allMembers
        .where(
          (m) =>
              m.role == UserRole.supervisor || m.role == UserRole.siteEngineer,
        )
        .length;
    final designersCount = allMembers
        .where((m) => m.role == UserRole.designer)
        .length;
    final salesCount = allMembers.where((m) => m.role == UserRole.sales).length;
    final leadsCount = allMembers
        .where(
          (m) =>
              m.role == UserRole.proprietor ||
              m.role == UserRole.projectManager ||
              m.role == UserRole.accounts,
        )
        .length;

    return ScreenScrollView(
      children: [
        const ScreenHeader('Team'),
        const SizedBox(height: ScreenLayout.headerGap),

        // Live Headcount Stats (Computed dynamically from team roster)
        StatStrip(
          cards: [
            StatCard(
              title: 'Field Staff',
              value: '$supervisorsCount Staff',
              icon: Icons.engineering_rounded,
              accentColor: AppColors.brandPeach,
            ),
            StatCard(
              title: 'Design Studio',
              value: '$designersCount Designers',
              icon: Icons.draw_rounded,
              accentColor: AppColors.brandPeach,
            ),
            StatCard(
              title: 'Sales',
              value: '$salesCount Reps',
              icon: Icons.campaign_rounded,
              accentColor: AppColors.brandPeach,
            ),
            StatCard(
              title: 'Management',
              value: '$leadsCount Leads',
              icon: Icons.admin_panel_settings_rounded,
              accentColor: AppColors.brandPeach,
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Pending Approvals Banner (Master Proprietor Exclusive)
        if (auth.canManageTeam && pendingList.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkCard : AppColors.lightCard,
              borderRadius: BorderRadius.circular(6.0),
              border: Border.all(
                color: AppColors.warning.withValues(alpha: 0.4),
                width: 1.0,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.warning,
                        borderRadius: BorderRadius.circular(4.0),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.warning_amber_rounded,
                            size: 13,
                            color: Colors.black,
                          ),
                          SizedBox(width: 4),
                          Text(
                            'PENDING APPROVAL',
                            style: TextStyle(
                              color: Colors.black,
                              fontWeight: FontWeight.w700,
                              fontSize: 11,
                              letterSpacing: 0.6,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '${allMembers.length} Active Staff',
                      style: AppTypography.bodySmall(
                        isDark,
                      ).copyWith(fontWeight: FontWeight.w600, fontSize: 11),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '${pendingList.length} Pending Request${pendingList.length == 1 ? '' : 's'}',
                  style: AppTypography.titleMedium(isDark).copyWith(
                    fontWeight: FontWeight.bold,
                    fontSize: 13.5,
                    color: isDark
                        ? const Color(0xFFFFCC00)
                        : const Color(0xFFB37400),
                  ),
                ),
                const SizedBox(height: 12),
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: pendingList.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final u = pendingList[index];
                    return InkWell(
                      borderRadius: BorderRadius.circular(4.0),
                      onTap: () =>
                          showStaffManagementSheet(context, initialTabIndex: 0),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color:
                              (isDark
                                      ? AppColors.darkCardElevated
                                      : AppColors.lightBackground)
                                  .withValues(alpha: 0.7),
                          borderRadius: BorderRadius.circular(4.0),
                          border: Border.all(
                            color:
                                (isDark
                                        ? AppColors.darkBorder
                                        : AppColors.lightBorder)
                                    .withValues(alpha: 0.7),
                            width: 0.8,
                          ),
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 16,
                              backgroundColor: u.role.color.withValues(
                                alpha: 0.2,
                              ),
                              child: Icon(
                                u.role.icon,
                                color: u.role.color,
                                size: 16,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    u.fullName,
                                    style: AppTypography.titleMedium(isDark),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    '${u.email}  ·  ${u.effectiveRoleTitle}',
                                    style: AppTypography.bodySmall(isDark),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3.5,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.warning.withValues(
                                  alpha: 0.16,
                                ),
                                borderRadius: BorderRadius.circular(4.0),
                                border: Border.all(
                                  color: AppColors.warning.withValues(
                                    alpha: 0.5,
                                  ),
                                  width: 0.7,
                                ),
                              ),
                              child: const Text(
                                'Pending Review',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.warning,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton(
                        style: AppSizes.compactElevatedStyle(
                          backgroundColor: AppColors.warning,
                          foregroundColor: Colors.black,
                        ),
                        onPressed: () => showStaffManagementSheet(
                          context,
                          initialTabIndex: 0,
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.how_to_reg_rounded, size: 14),
                              const SizedBox(width: 5),
                              Text(
                                'Review & Authorize (${pendingList.length})',
                                maxLines: 1,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: AppSizes.compactButtonFontSize,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        style: AppSizes.compactOutlinedStyle(
                          foregroundColor: isDark
                              ? Colors.white
                              : Colors.black87,
                          borderColor: isDark
                              ? AppColors.darkBorder
                              : AppColors.lightBorder,
                        ),
                        onPressed: () => showStaffManagementSheet(
                          context,
                          initialTabIndex: 1,
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.people_outline_rounded,
                                size: 14,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                'View Active Roster (${allMembers.length})',
                                maxLines: 1,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
        ] else if (auth.canManageTeam) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              style: AppSizes.compactOutlinedStyle(
                foregroundColor: isDark ? Colors.white : Colors.black87,
                borderColor: isDark
                    ? AppColors.darkBorder
                    : AppColors.lightBorder,
              ),
              onPressed: () =>
                  showStaffManagementSheet(context, initialTabIndex: 1),
              icon: const Icon(Icons.people_outline_rounded, size: 15),
              label: Text(
                'Staff Access Control (${allMembers.length})',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],

        // Admin Section (Proprietor separated from Staff Directory)
        if (adminMembers.isNotEmpty) ...[
          Text(
            'Admin',
            key: const Key('team_admin_section_header'),
            style: AppTypography.titleLarge(isDark),
          ),
          const SizedBox(height: ScreenLayout.controlGap),
          ResponsiveCardGrid(
            equalRowHeight: true,
            children: [
              for (final m in adminMembers)
                _buildMemberCard(context, m, auth, isDark),
            ],
          ),
          const SizedBox(height: ScreenLayout.sectionGap),
        ],

        // Staff Directory Header Row
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                'Staff Directory (${filteredMembers.length})',
                key: const Key('team_staff_directory_header'),
                style: AppTypography.titleLarge(isDark),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (auth.canManageTeam)
              OutlinedButton(
                style: AppSizes.compactOutlinedStyle(
                  foregroundColor: AppColors.brandPeach,
                  borderColor: AppColors.brandPeach,
                ),
                onPressed: () =>
                    showStaffManagementSheet(context, initialTabIndex: 1),
                child: const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.admin_panel_settings_outlined, size: 14),
                      SizedBox(width: 5),
                      Text(
                        'Staff Access Control',
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: AppSizes.compactButtonFontSize,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: ScreenLayout.controlGap),

        // Staff Role Filter Button (without Proprietor)
        ScreenFilterButton(
          buttonKey: const Key('team_filter_btn'),
          isFiltered: _selectedRoleFilter != 'All',
          label: _selectedRoleFilter == 'All'
              ? 'Filter Staff (${staffMembers.length})'
              : 'Filter: $_selectedRoleFilter (${filteredMembers.length})',
          onClear: () => setState(() => _selectedRoleFilter = 'All'),
          onPressed: () {
            const roleFilters = [
              'Sales',
              'Project Manager',
              'Designer',
              'Accounts',
              'Supervisor',
            ];
            showScreenFilterSheet(
              context: context,
              title: 'Filter Staff',
              selectedValue: _selectedRoleFilter,
              options: [
                ScreenFilterOption(
                  value: 'All',
                  label: 'All Staff',
                  icon: Icons.badge_rounded,
                  count: staffMembers.length,
                ),
                for (final dept in roleFilters)
                  ScreenFilterOption(
                    value: dept,
                    label: dept,
                    icon: Icons.person_outline_rounded,
                    count: staffMembers
                        .where(
                          (m) =>
                              m.role.title.contains(dept) ||
                              m.effectiveRoleTitle.contains(dept),
                        )
                        .length,
                  ),
              ],
              onSelected: (val) => setState(() => _selectedRoleFilter = val),
              onReset: () => setState(() => _selectedRoleFilter = 'All'),
            );
          },
        ),
        const SizedBox(height: ScreenLayout.listGap),

        // Staff Directory — animated on filter change
        FilterSwitcher(
          child: filteredMembers.isEmpty
              ? EmptyStateCard(
                  key: ValueKey('empty_team_$_selectedRoleFilter'),
                  icon: Icons.badge_outlined,
                  title: 'No Staff Members',
                  message: 'No staff found with role "$_selectedRoleFilter".',
                  action: _selectedRoleFilter != 'All'
                      ? OutlinedButton.icon(
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            setState(() => _selectedRoleFilter = 'All');
                          },
                          icon: const Icon(Icons.refresh_rounded, size: 16),
                          label: const Text('Show All Staff'),
                        )
                      : null,
                )
              : ResponsiveCardGrid(
                  key: ValueKey(_selectedRoleFilter),
                  equalRowHeight: true,
                  children: [
                    for (final m in filteredMembers)
                      _buildMemberCard(context, m, auth, isDark),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildMemberCard(
    BuildContext context,
    AppUser m,
    AuthProvider auth,
    bool isDark,
  ) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: AppSizes.borderRadiusMd,
        onTap: () => _showMemberExpandedBox(context, m, auth, isDark),
        child: Container(
          padding: AppSizes.cardPadding,
          decoration: AppSizes.cardDecoration(isDark),
          child: Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: m.role.color.withValues(alpha: 0.18),
                child: Icon(m.role.icon, color: m.role.color, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      m.fullName,
                      style: AppTypography.titleMedium(isDark),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      m.email.endsWith('@phone.assistinteriors.in') ||
                              m.email.endsWith('.local') ||
                              m.email.isEmpty
                          ? m.phone
                          : '${m.email}  ·  ${m.phone}',
                      style: AppTypography.bodySmall(isDark),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                flex: 0,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 150),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: m.role.color.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(4.0),
                      border: Border.all(
                        color: m.role.color.withValues(alpha: 0.35),
                        width: 0.8,
                      ),
                    ),
                    child: Text(
                      m.isSuspended
                          ? 'SUSPENDED • ${m.effectiveRoleTitle}'
                          : m.effectiveRoleTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: m.isSuspended ? AppColors.error : m.role.color,
                      ),
                    ),
                  ),
                ),
              ),
              if (!_isCurrentUser(m, auth)) ...[
                const SizedBox(width: 8),
                SizedBox(
                  width: 40,
                  height: 40,
                  child: IconButton(
                    padding: EdgeInsets.zero,
                    style: IconButton.styleFrom(
                      backgroundColor:
                          (isDark
                                  ? AppColors.darkCardElevated
                                  : AppColors.lightBackground)
                              .withValues(alpha: 0.9),
                      shape: RoundedRectangleBorder(
                        borderRadius: AppSizes.borderRadiusMd,
                        side: BorderSide(
                          color:
                              (isDark
                                      ? AppColors.darkBorder
                                      : AppColors.lightBorder)
                                  .withValues(alpha: 0.8),
                          width: 0.8,
                        ),
                      ),
                    ),
                    icon: const Icon(Icons.phone_outlined, size: 18),
                    tooltip: 'Dial ${m.fullName}',
                    onPressed: () => PhoneCallService.dialNumber(
                      context,
                      phoneNumber: m.phone,
                      contactName: m.fullName,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  bool _isCurrentUser(AppUser m, AuthProvider auth) {
    final current = auth.currentUser;
    if (current == null) return false;
    if (current.id.isNotEmpty && current.id == m.id) return true;
    final currentPhone = AuthProvider.normalizePhone(current.phone);
    final memberPhone = AuthProvider.normalizePhone(m.phone);
    if (currentPhone.isNotEmpty && currentPhone == memberPhone) return true;
    final currentEmail = current.email.trim().toLowerCase();
    final memberEmail = m.email.trim().toLowerCase();
    if (currentEmail.isNotEmpty && currentEmail == memberEmail) return true;
    return false;
  }

  void _showMemberExpandedBox(
    BuildContext context,
    AppUser m,
    AuthProvider auth,
    bool isDark,
  ) {
    final canEditMember =
        auth.canManageTeam &&
        !(m.role == UserRole.proprietor && !m.hasCustomAccess);

    showExpandedDetailBox(
      context: context,
      title: m.fullName,
      subtitle: m.effectiveRoleTitle,
      headerIcon: m.role.icon,
      accentColor: m.role.color,
      badgeLabel: m.effectiveRoleShortCode,
      badgeColor: m.role.color,
      bodyBuilder: (dialogCtx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DetailMetricGrid(
            isDark: isDark,
            metrics: [
              DetailMetric(
                label: 'Department Role',
                value: m.effectiveRoleTitle,
                color: m.role.color,
                icon: m.role.icon,
              ),
              const DetailMetric(
                label: 'Directory Status',
                value: 'Active Authorized',
                color: AppColors.success,
                icon: Icons.verified_user_rounded,
              ),
            ],
          ),
          const SizedBox(height: 16),
          DetailSectionTitle(label: 'Contact & Access Details', isDark: isDark),
          DetailInfoRow(
            icon: Icons.email_outlined,
            label: 'Work Email',
            value: m.email,
            isDark: isDark,
          ),
          DetailInfoRow(
            icon: Icons.phone_rounded,
            label: 'Phone',
            value: m.phone,
            isDark: isDark,
          ),
          DetailInfoRow(
            icon: Icons.badge_outlined,
            label: 'Role Code',
            value: m.effectiveRoleShortCode,
            isDark: isDark,
          ),
        ],
      ),
      actionsBuilder: (dialogCtx) => [
        OutlinedButton.icon(
          icon: const Icon(Icons.close_rounded, size: 15),
          label: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(AppStrings.tr('Close'), maxLines: 1),
          ),
          onPressed: () => Navigator.of(dialogCtx).pop(),
        ),
        if (canEditMember) ...[
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.brandPeach,
              side: const BorderSide(color: AppColors.brandPeach),
            ),
            icon: const Icon(Icons.tune_rounded, size: 15),
            label: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(AppStrings.tr('Edit Role'), maxLines: 1),
            ),
            onPressed: () {
              Navigator.of(dialogCtx).pop();
              RolePermissionConfigDialog.showForApplicantOrStaff(
                context,
                targetUser: m,
                isPendingApproval: false,
              );
            },
          ),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.warning,
              side: BorderSide(color: AppColors.warning.withValues(alpha: 0.7)),
            ),
            icon: const Icon(Icons.lock_reset_rounded, size: 15),
            label: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(AppStrings.tr('Reset Password'), maxLines: 1),
            ),
            onPressed: () {
              Navigator.of(dialogCtx).pop();
              ResetStaffPasswordDialog.show(context, targetUser: m);
            },
          ),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: m.isSuspended
                  ? AppColors.success
                  : AppColors.warning,
              side: BorderSide(
                color: (m.isSuspended ? AppColors.success : AppColors.warning)
                    .withValues(alpha: 0.75),
              ),
            ),
            icon: Icon(
              m.isSuspended
                  ? Icons.play_circle_outline_rounded
                  : Icons.pause_circle_outline_rounded,
              size: 15,
            ),
            label: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                m.isSuspended ? 'Reactivate' : 'Suspend',
                maxLines: 1,
              ),
            ),
            onPressed: () {
              final auth = context.read<AuthProvider>();
              Navigator.of(dialogCtx).pop();
              if (m.isSuspended) {
                auth.reactivateStaff(m.id);
                AppNotification.show(
                  context,
                  message: '${m.fullName} reactivated. Sign-in enabled.',
                  backgroundColor: AppColors.success,
                );
              } else {
                auth.suspendStaff(m.id);
                AppNotification.show(
                  context,
                  message: '${m.fullName} suspended. App sign-in blocked.',
                  backgroundColor: AppColors.warning,
                );
              }
            },
          ),
        ],
        if (!_isCurrentUser(m, auth))
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.brandPeach,
              foregroundColor: Colors.black,
            ),
            icon: const Icon(Icons.phone_rounded, size: 15),
            label: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('Dial Staff', maxLines: 1),
            ),
            onPressed: () {
              Navigator.of(dialogCtx).pop();
              PhoneCallService.dialNumber(
                context,
                phoneNumber: m.phone,
                contactName: m.fullName,
              );
            },
          ),
      ],
    );
  }
}
