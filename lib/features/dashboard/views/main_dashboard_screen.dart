import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/app_sizes.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/widgets/instant_press_feedback.dart';
import '../../../core/widgets/app_modal_sheet.dart';
import '../../../core/widgets/screen_layout.dart';
import '../../../core/widgets/sync_status_badge.dart';
import '../../../core/utils/app_notification.dart';
import '../../../core/permissions/app_permissions.dart';
import '../../auth/state/auth_provider.dart';
import '../../projects/views/projects_view.dart';
import '../../design/views/design_view.dart';
import '../../material_requests/views/material_requests_view.dart';
import '../../amendments/views/amendments_view.dart';
import '../../team/views/team_view.dart';
import '../../tasks/views/tasks_view.dart';
import '../../team/widgets/staff_management_sheet.dart';
import '../../../core/services/storage_service.dart';
import '../../../core/services/pdf_service.dart';
import '../widgets/mobile_action_sheets.dart';
import '../../projects/sheets/take_site_photo_sheet.dart';
import '../widgets/role_bottom_bar.dart';
import '../widgets/studio_side_pane_drawer.dart';
import 'accounts_dashboard.dart';
import 'proprietor_dashboard.dart';
import '../../sales/views/sales_view.dart';

// ---------------------------------------------------------------------------
// Animated IndexedStack — all children stay alive, active child fades cleanly
// ---------------------------------------------------------------------------
class _AnimatedIndexedStack extends StatefulWidget {
  final int index;
  final List<Widget> children;

  const _AnimatedIndexedStack({required this.index, required this.children});

  @override
  State<_AnimatedIndexedStack> createState() => _AnimatedIndexedStackState();
}

class _AnimatedIndexedStackState extends State<_AnimatedIndexedStack>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _opacity;
  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.index;
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 180),
    );
    _opacity = CurvedAnimation(parent: _ctrl, curve: Curves.easeOutCubic);
    _ctrl.forward();
  }

  @override
  void didUpdateWidget(_AnimatedIndexedStack old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) {
      _currentIndex = widget.index;
      _ctrl.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: widget.children.asMap().entries.map((entry) {
        final isActive = entry.key == _currentIndex;
        return Offstage(
          offstage: !isActive,
          child: isActive
              ? FadeTransition(opacity: _opacity, child: entry.value)
              : entry.value,
        );
      }).toList(),
    );
  }
}

// ---------------------------------------------------------------------------
// Main Dashboard Screen
// ---------------------------------------------------------------------------
class MainDashboardScreen extends StatefulWidget {
  const MainDashboardScreen({super.key});

  static final ValueNotifier<int> activeTabNotifier = ValueNotifier<int>(0);

  static void navigateToTab(int index) {
    activeTabNotifier.value = index;
  }

  @override
  State<MainDashboardScreen> createState() => _MainDashboardScreenState();
}

class _MainDashboardScreenState extends State<MainDashboardScreen> {
  int _selectedTabIndex = 0;
  bool _hasShownInitialPendingAlert = false;
  AuthProvider? _auth;

  @override
  void initState() {
    super.initState();
    _selectedTabIndex = MainDashboardScreen.activeTabNotifier.value;
    MainDashboardScreen.activeTabNotifier.addListener(_onActiveTabChanged);
    _auth = context.read<AuthProvider>();
    _auth?.newSignupNotificationNotifier.addListener(_onNewSignupNotification);
    MobileActionSheets.leadCreatedNotifier.addListener(_onFollowUpRemindersChanged);
    MobileActionSheets.leadUpdatedNotifier.addListener(_onFollowUpRemindersChanged);
    StorageService.cloudSyncNotifier.addListener(_onFollowUpRemindersChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _maybeShowInitialProprietorAlert();
    });
  }

  @override
  void dispose() {
    MainDashboardScreen.activeTabNotifier.removeListener(_onActiveTabChanged);
    _auth?.newSignupNotificationNotifier.removeListener(
      _onNewSignupNotification,
    );
    MobileActionSheets.leadCreatedNotifier.removeListener(
      _onFollowUpRemindersChanged,
    );
    MobileActionSheets.leadUpdatedNotifier.removeListener(
      _onFollowUpRemindersChanged,
    );
    StorageService.cloudSyncNotifier.removeListener(_onFollowUpRemindersChanged);
    MainDashboardScreen.activeTabNotifier.value = 0;
    super.dispose();
  }

  void _onFollowUpRemindersChanged() {
    if (mounted) setState(() {});
  }

  void _onActiveTabChanged() {
    if (mounted &&
        _selectedTabIndex != MainDashboardScreen.activeTabNotifier.value) {
      setState(() {
        _selectedTabIndex = MainDashboardScreen.activeTabNotifier.value;
      });
    }
  }

  void _maybeShowInitialProprietorAlert() {
    if (!mounted || _hasShownInitialPendingAlert) return;
    final auth = context.read<AuthProvider>();
    if (!auth.canManageTeam) return;
    final unseen = auth.unseenPendingCount;
    if (unseen <= 0) return;
    _hasShownInitialPendingAlert = true;
    _showPendingApprovalSnackbar(
      pendingCount: unseen,
      applicantName: auth.pendingUsers.last.fullName,
    );
  }

  void _onNewSignupNotification() {
    if (!mounted) return;
    final auth = context.read<AuthProvider>();
    final applicant = auth.newSignupNotificationNotifier.value;
    if (applicant == null) return;
    if (!auth.canManageTeam) return;
    _showPendingApprovalSnackbar(
      pendingCount: auth.pendingUsers.length,
      applicantName: applicant.fullName,
      roleRequested: applicant.effectiveRoleTitle,
    );
  }

  void _showPendingApprovalSnackbar({
    required int pendingCount,
    required String applicantName,
    String? roleRequested,
  }) {
    final msg = roleRequested != null
        ? '$applicantName requested access ($roleRequested). $pendingCount awaiting approval.'
        : '$pendingCount new team account request(s) awaiting your approval (latest: $applicantName).';
    AppNotification.show(
      context,
      message: msg,
      backgroundColor: AppColors.darkCardElevated,
      content: Row(
        children: [
          const Icon(
            Icons.notifications_active_rounded,
            color: AppColors.brandPeach,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              msg,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
      action: SnackBarAction(
        label: 'REVIEW',
        textColor: AppColors.brandPeach,
        onPressed: () {
          if (!mounted) return;
          showStaffManagementSheet(context, initialTabIndex: 0);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isWide = MediaQuery.of(context).size.width > 900;

    return PopScope(
      canPop: _selectedTabIndex == 0,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (_selectedTabIndex != 0) {
          MainDashboardScreen.navigateToTab(0);
        }
      },
      child: Scaffold(
        drawer: const StudioSidePaneDrawer(),
        appBar: AppBar(
          leadingWidth: 50,
          leading: Builder(
            builder: (drawerCtx) => Padding(
              padding: const EdgeInsets.only(left: 10),
              child: Center(
                child: _buildLeftSidePaneButton(drawerCtx, auth, isDark),
              ),
            ),
          ),
          titleSpacing: 6,
          title: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset(
                  AppConstants.logoPath,
                  height: 28,
                  errorBuilder: (context, error, stackTrace) => Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: const BoxDecoration(
                          color: AppColors.brandPeach,
                          borderRadius: BorderRadius.all(Radius.circular(6.0)),
                        ),
                        child: const Text(
                          'ASSIST',
                          style: TextStyle(
                            color: Colors.black,
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                            letterSpacing: 1.2,
                          ),
                        ),
                      ),
                      if (isWide) ...[
                        const SizedBox(width: 8),
                        const Text(
                          'INTERIORS',
                          style: TextStyle(fontSize: 14, letterSpacing: 2),
                        ),
                      ],
                    ],
                  ),
                ),
                if (isWide) ...[
                  const SizedBox(width: 24),
                  Container(
                    height: 20,
                    width: 1,
                    color: isDark
                        ? AppColors.darkBorder
                        : AppColors.lightBorder,
                  ),
                  const SizedBox(width: 20),
                  Text(AppStrings.tr('STUDIO'),
                    style: AppTypography.bodySmall(isDark).copyWith(
                      letterSpacing: 2.0,
                      fontWeight: FontWeight.w700,
                      color: AppColors.brandPeach,
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Center(child: SyncStatusBadge(compact: !isWide)),
            ),
          ],
          bottom: isWide
              ? PreferredSize(
                  preferredSize: const Size.fromHeight(48),
                  child: Container(
                    decoration: BoxDecoration(
                      color: isDark ? AppColors.darkCard : AppColors.lightCard,
                      border: Border(
                        top: BorderSide(
                          color:
                              (isDark
                                      ? AppColors.darkBorder
                                      : AppColors.lightBorder)
                                  .withValues(alpha: 0.6),
                          width: 0.8,
                        ),
                        bottom: BorderSide(
                          color:
                              (isDark
                                      ? AppColors.darkBorder
                                      : AppColors.lightBorder)
                                  .withValues(alpha: 0.6),
                          width: 0.8,
                        ),
                      ),
                    ),
                    child: ScreenContentFrame(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          physics: const BouncingScrollPhysics(),
                          child: Row(
                            children: [
                              _buildWideNavTab(
                                0,
                                AppStrings.tabHub,
                                Icons.hub_rounded,
                                isDark,
                              ),
                              if (auth.canViewScreen(1))
                                _buildWideNavTab(
                                  1,
                                  AppStrings.tabSales,
                                  Icons.campaign_rounded,
                                  isDark,
                                ),
                              if (auth.canViewScreen(2))
                                _buildWideNavTab(
                                  2,
                                  AppStrings.tabProjects,
                                  Icons.apartment_rounded,
                                  isDark,
                                ),
                              if (auth.canViewScreen(3))
                                _buildWideNavTab(
                                  3,
                                  AppStrings.tabDesign,
                                  Icons.draw_rounded,
                                  isDark,
                                ),
                              if (auth.canViewScreen(4))
                                _buildWideNavTab(
                                  4,
                                  AppStrings.tabMaterials,
                                  Icons.inventory_2_rounded,
                                  isDark,
                                ),
                              if (auth.canViewFinancials)
                                _buildWideNavTab(
                                  6,
                                  AppStrings.tabAccounts,
                                  Icons.account_balance_wallet_rounded,
                                  isDark,
                                ),
                              if (auth.canViewScreen(7))
                                _buildWideNavTab(
                                  7,
                                  AppStrings.tabTeam,
                                  Icons.badge_rounded,
                                  isDark,
                                  badgeCount: auth.canManageTeam
                                      ? auth.pendingUsers.length
                                      : 0,
                                ),
                              if (auth.canViewScreen(9))
                                _buildWideNavTab(
                                  9,
                                  AppStrings.tr('Tasks'),
                                  Icons.task_alt_rounded,
                                  isDark,
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                )
              : null,
        ),
        body: Column(
          children: [
            if ((auth.canViewScreen(_selectedTabIndex)
                        ? _selectedTabIndex
                        : 0) !=
                    0 ||
                isWide)
              _buildScreenActionSection(context, auth, isDark, isWide),
            Expanded(
              child: _AnimatedIndexedStack(
                index: auth.canViewScreen(_selectedTabIndex)
                    ? _selectedTabIndex
                    : 0,
                children: [
                  const ProprietorDashboard(),
                  auth.canViewScreen(1)
                      ? const SalesView()
                      : const SizedBox.shrink(),
                  auth.canViewScreen(2)
                      ? const ProjectsView()
                      : const SizedBox.shrink(),
                  auth.canViewScreen(3)
                      ? const DesignView()
                      : const SizedBox.shrink(),
                  auth.canViewScreen(4)
                      ? const MaterialRequestsView()
                      : const SizedBox.shrink(),
                  const SizedBox.shrink(),
                  auth.canViewFinancials
                      ? const AccountsDashboard()
                      : const SizedBox.shrink(),
                  auth.canViewScreen(7)
                      ? const TeamView()
                      : const SizedBox.shrink(),
                  const SizedBox.shrink(),
                  auth.canViewScreen(9)
                      ? const TasksView()
                      : const SizedBox.shrink(),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: !isWide
            ? RoleBottomBar(
                role: auth.currentRole,
                selectedIndex: auth.canViewScreen(_selectedTabIndex)
                    ? _selectedTabIndex
                    : 0,
                allowedTabIndices: auth.allowedTabIndices,
                pendingStaffCount: auth.canManageTeam
                    ? auth.pendingUsers.length
                    : 0,
                onTabSelected: (idx) {
                  if (!auth.canViewScreen(idx)) return;
                  HapticFeedback.selectionClick();
                  MainDashboardScreen.navigateToTab(idx);
                },
              )
            : null,
      ),
    );
  }

  Widget _buildWideNavTab(
    int index,
    String label,
    IconData icon,
    bool isDark, {
    int badgeCount = 0,
  }) {
    final isSelected = _selectedTabIndex == index;
    return InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        MainDashboardScreen.navigateToTab(index);
      },
      borderRadius: BorderRadius.circular(6.0),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.brandPeach.withValues(alpha: 0.15)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(6.0),
          border: isSelected
              ? Border.all(
                  color: AppColors.brandPeach.withValues(alpha: 0.5),
                  width: 1.0,
                )
              : null,
        ),
        child: Row(
          children: [
            Icon(
              icon,
              size: 18,
              color: isSelected
                  ? AppColors.brandPeach
                  : (isDark
                        ? AppColors.textLightMuted
                        : AppColors.textDarkMuted),
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                color: isSelected
                    ? AppColors.brandPeach
                    : (isDark
                          ? AppColors.textLightSecondary
                          : AppColors.textDarkSecondary),
              ),
            ),
            if (badgeCount > 0) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: const BoxDecoration(
                  color: AppColors.brandPeachDark,
                  borderRadius: BorderRadius.all(Radius.circular(6.0)),
                ),
                child: Text(
                  '$badgeCount',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildLeftSidePaneButton(
    BuildContext drawerCtx,
    AuthProvider auth,
    bool isDark,
  ) {
    final pendingCount = auth.canManageTeam ? auth.pendingUsers.length : 0;
    final unseenCount = auth.canManageTeam ? auth.unseenPendingCount : 0;
    final hasPending = pendingCount > 0;
    final hasUnseen = unseenCount > 0;

    final followUpReminders = auth.canViewScreen(1)
        ? ScheduleCallSheet.getActiveFollowUpReminders()
        : const <Map<String, dynamic>>[];
    final hasFollowUpReminders = followUpReminders.isNotEmpty;
    final hasUrgentFollowUp = followUpReminders.any(
      ScheduleCallSheet.isFollowUpDueOrOverdue,
    );
    final isHighlighted = hasUnseen || hasFollowUpReminders;

    return Tooltip(
      message: hasFollowUpReminders
          ? 'Open Menu & Settings (${followUpReminders.length} follow-up reminder${followUpReminders.length == 1 ? '' : 's'})'
          : 'Open Menu & Settings',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: const Key('left_side_pane_btn'),
          borderRadius: BorderRadius.circular(AppSizes.topActionRadius),
          onTap: () => Scaffold.of(drawerCtx).openDrawer(),
          child: Container(
            width: AppSizes.topActionButtonSize,
            height: AppSizes.topActionButtonSize,
            decoration: BoxDecoration(
              color: isHighlighted
                  ? (hasUrgentFollowUp
                            ? AppColors.error
                            : AppColors.brandPeach)
                        .withValues(alpha: 0.16)
                  : (isDark ? AppColors.darkCardElevated : AppColors.lightCard)
                        .withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(AppSizes.topActionRadius),
              border: Border.all(
                color: isHighlighted
                    ? (hasUrgentFollowUp
                          ? AppColors.error
                          : AppColors.brandPeach)
                    : (isDark ? AppColors.darkBorder : AppColors.lightBorder)
                          .withValues(alpha: 0.7),
                width: isHighlighted ? 1.1 : 0.8,
              ),
            ),
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                Icon(
                  Icons.menu_rounded,
                  size: 20,
                  color: hasUrgentFollowUp
                      ? AppColors.error
                      : (hasPending || hasFollowUpReminders)
                      ? AppColors.brandPeach
                      : (isDark
                            ? AppColors.textLightPrimary
                            : AppColors.textDarkPrimary),
                ),
                if (hasPending)
                  Positioned(
                    top: -4,
                    right: -4,
                    child: Container(
                      key: const Key('proprietor_notifications_badge'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: hasUnseen
                            ? AppColors.error
                            : AppColors.brandPeach,
                        borderRadius: BorderRadius.circular(6.0),
                        border: Border.all(
                          color: isDark
                              ? AppColors.darkBackground
                              : AppColors.lightBackground,
                          width: 1.2,
                        ),
                      ),
                      child: Text(
                        '$pendingCount',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          height: 1.0,
                        ),
                      ),
                    ),
                  ),
                if (hasFollowUpReminders)
                  Positioned(
                    top: hasPending ? null : -5,
                    bottom: hasPending ? -5 : null,
                    right: -5,
                    child: Container(
                      key: const Key('drawer_followup_exclamation_badge'),
                      width: 17,
                      height: 17,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: hasUrgentFollowUp
                            ? AppColors.error
                            : AppColors.warning,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isDark
                              ? AppColors.darkBackground
                              : AppColors.lightBackground,
                          width: 1.3,
                        ),
                      ),
                      child: const Text(
                        '!',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w900,
                          height: 1.0,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Action Section Below Top Bar (Dedicated per screen, excluded on Hub)
  // ---------------------------------------------------------------------------
  Widget _buildScreenActionSection(
    BuildContext context,
    AuthProvider auth,
    bool isDark,
    bool isWide,
  ) {
    final buttons = _getScreenActionButtons(context, auth, isDark);
    if (buttons.isEmpty && !isWide) return const SizedBox.shrink();

    final screenTitle = _getScreenTitle(_selectedTabIndex);

    return Container(
      width: double.infinity,
      constraints: isWide
          ? const BoxConstraints(
              minHeight:
                  AppSizes.compactButtonHeight + 16 + AppSizes.borderWidth,
            )
          : null,
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkCard : AppColors.lightCard,
        border: Border(
          bottom: BorderSide(
            color: (isDark ? AppColors.darkBorder : AppColors.lightBorder)
                .withValues(alpha: 0.7),
            width: AppSizes.borderWidth,
          ),
        ),
      ),
      child: ScreenContentFrame(
        verticalPadding: 8,
        child: isWide
            ? Row(
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 3.5,
                        height: 14,
                        decoration: BoxDecoration(
                          color: AppColors.brandPeach,
                          borderRadius: BorderRadius.circular(4.0),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        screenTitle.toUpperCase(),
                        style: AppTypography.labelSmall(isDark).copyWith(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.5,
                          color: isDark
                              ? AppColors.textLightSecondary
                              : AppColors.textDarkSecondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: buttons.isEmpty
                          ? StatusTagPill(
                              label:
                                  auth.currentUser?.effectiveRoleTitle ??
                                  auth.currentRole.title,
                              accentColor: AppColors.brandPeach,
                            )
                          : SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              physics: const BouncingScrollPhysics(),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  for (int i = 0; i < buttons.length; i++) ...[
                                    if (i > 0) const SizedBox(width: 8),
                                    buttons[i],
                                  ],
                                ],
                              ),
                            ),
                    ),
                  ),
                ],
              )
            : _buildMobileActionButtonsGrid(buttons),
      ),
    );
  }

  Widget _buildMobileActionButtonsGrid(List<Widget> buttons) {
    if (buttons.isEmpty) return const SizedBox.shrink();
    if (buttons.length <= 2) {
      return Row(
        children: [
          for (int i = 0; i < buttons.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(
              child: SizedBox(width: double.infinity, child: buttons[i]),
            ),
          ],
        ],
      );
    }
    // 3+ buttons (e.g. Team, Accounts): clean balanced 2-column rows filling 100% width
    final rows = <Widget>[];
    for (int i = 0; i < buttons.length; i += 2) {
      final hasSecond = i + 1 < buttons.length;
      if (i > 0) rows.add(const SizedBox(height: 6));
      rows.add(
        Row(
          children: [
            Expanded(
              child: SizedBox(width: double.infinity, child: buttons[i]),
            ),
            if (hasSecond) ...[
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(width: double.infinity, child: buttons[i + 1]),
              ),
            ],
          ],
        ),
      );
    }
    return Column(mainAxisSize: MainAxisSize.min, children: rows);
  }

  Widget _buildPrimaryActionButton({
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
    Key? key,
  }) {
    return InstantPressFeedback(
      child: ElevatedButton.icon(
        key: key,
        style: AppSizes.compactElevatedStyle(
          backgroundColor: AppColors.brandPeach,
          foregroundColor: Colors.black,
          padding: const EdgeInsets.symmetric(horizontal: 15),
        ),
        onPressed: onPressed,
        icon: Icon(icon, size: 16, color: Colors.black),
        label: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(AppStrings.tr(label), maxLines: 1),
        ),
      ),
    );
  }

  Widget _buildSecondaryActionButton({
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
    required bool isDark,
    Color? accentColor,
    Key? key,
  }) {
    final effectiveColor =
        accentColor ??
        (isDark ? AppColors.brandPeach : AppColors.brandPeachDark);
    return InstantPressFeedback(
      child: OutlinedButton.icon(
        key: key,
        style: AppSizes.compactOutlinedStyle(
          foregroundColor: effectiveColor,
          borderColor: effectiveColor.withValues(alpha: 0.8),
          padding: const EdgeInsets.symmetric(horizontal: 15),
        ),
        onPressed: onPressed,
        icon: Icon(icon, size: 16, color: effectiveColor),
        label: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(AppStrings.tr(label), maxLines: 1),
        ),
      ),
    );
  }

  List<Widget> _getScreenActionButtons(
    BuildContext context,
    AuthProvider auth,
    bool isDark,
  ) {
    final role = auth.currentRole;
    final user = auth.currentUser;
    final activeTab = auth.canViewScreen(_selectedTabIndex)
        ? _selectedTabIndex
        : 0;
    switch (activeTab) {
      case 1:
        // SALES & PIPELINE
        final canManageSales = AppPermissions.canManageSales(role, user: user);
        return [
          if (canManageSales)
            _buildPrimaryActionButton(
              key: const Key('action_bar_add_lead'),
              icon: Icons.person_add_alt_1_rounded,
              label: 'Add Lead',
              onPressed: () => MobileActionSheets.showAddLeadSheet(context),
            ),
        ];

      case 2:
        // PROJECTS PORTFOLIO
        final canCreateProject = AppPermissions.canCreateProject(
          role,
          user: user,
        );
        final canTakePhotos = AppPermissions.canAddProjectPhotos(
          role,
          user: user,
        );
        final canLogMuster = AppPermissions.canLogMusterRoll(
          role,
          user: user,
        );
        return [
          if ((role == UserRole.supervisor || role == UserRole.siteEngineer) &&
              canTakePhotos)
            _buildPrimaryActionButton(
              key: const Key('action_bar_take_site_photo'),
              icon: Icons.add_a_photo_rounded,
              label: 'Take Site Photo',
              onPressed: () => TakeSitePhotoSheet.openQuickCapture(context),
            ),
          if (canCreateProject)
            _buildPrimaryActionButton(
              key: const Key('action_bar_add_project'),
              icon: Icons.add_circle_outline_rounded,
              label: 'Add Project',
              onPressed: () =>
                  MobileActionSheets.showCreateProjectSheet(context),
            ),
          _buildSecondaryActionButton(
            key: const Key('action_bar_projects_view_muster_roll'),
            icon: Icons.calendar_month_rounded,
            label: 'Muster Roll',
            isDark: isDark,
            onPressed: () => MobileActionSheets.showLabourRollViewer(context),
          ),
          if (canLogMuster)
            _buildSecondaryActionButton(
              key: const Key('action_bar_projects_log_muster_roll'),
              icon: Icons.groups_rounded,
              label: 'Log Attendance',
              isDark: isDark,
              onPressed: () =>
                  MobileActionSheets.showLabourAttendanceSheet(context),
            ),
        ];

      case 3:
        // DESIGN & TECHNICAL DRAWINGS
        final canManageDesign = AppPermissions.canManageDesignAssets(
          role,
          user: user,
        );
        return [
          if (canManageDesign)
            _buildPrimaryActionButton(
              key: const Key('action_bar_upload_design'),
              icon: Icons.cloud_upload_rounded,
              label: 'Upload Drawing',
              onPressed: () =>
                  MobileActionSheets.showUploadRenderSheet(context),
            ),
          _buildSecondaryActionButton(
            key: const Key('action_bar_filter_designs'),
            icon: Icons.filter_list_rounded,
            label: 'Filter Drawings',
            isDark: isDark,
            onPressed: () {
              DesignView.openFilterModalTrigger.value++;
            },
          ),
        ];

      case 4:
        // MATERIAL REQUESTS & PROCUREMENT
        final canManageMaterials = AppPermissions.canManageMaterials(
          role,
          user: user,
        );
        return [
          if (canManageMaterials)
            _buildPrimaryActionButton(
              key: const Key('action_bar_add_material_request'),
              icon: Icons.add_shopping_cart_rounded,
              label: 'New Request',
              onPressed: () {
                MaterialRequestsView.openCreateModalTrigger.value++;
              },
            ),
        ];

      case 5:
        // CHANGE REQUESTS & SCOPE VARIATIONS
        return [
          _buildPrimaryActionButton(
            key: const Key('action_bar_add_amendment'),
            icon: Icons.post_add_rounded,
            label: 'New Change Request',
            onPressed: () {
              AmendmentsView.openAddModalTrigger.value++;
            },
          ),
          _buildSecondaryActionButton(
            key: const Key('action_bar_urgent_only'),
            icon: Icons.flag_rounded,
            label: 'Pending Sign-Off',
            isDark: isDark,
            onPressed: () {
              AmendmentsView.togglePendingSignOffTrigger.value++;
            },
          ),
        ];

      case 6:
        // ACCOUNTS & BILLING
        final canManageAccounts = AppPermissions.canManageAccounts(
          role,
          user: user,
        );
        final canExportFinancials = AppPermissions.canExportFinancials(
          role,
          user: user,
        );

        if (!canManageAccounts && !canExportFinancials) {
          return [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: (isDark ? AppColors.darkBorder : AppColors.lightBorder)
                    .withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(4.0),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.lock_outline_rounded,
                    size: 14,
                    color: AppColors.brandPeach,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Financial ledger read-only for ${user?.effectiveRoleTitle ?? role.title}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isDark
                          ? AppColors.textLightMuted
                          : AppColors.textDarkMuted,
                    ),
                  ),
                ],
              ),
            ),
          ];
        }

        return [
          if (canManageAccounts) ...[
            _buildPrimaryActionButton(
              key: const Key('action_bar_add_incoming'),
              icon: Icons.south_west_rounded,
              label: 'Add Incoming',
              onPressed: () => MobileActionSheets.showAddReceiptSheet(context),
            ),
            _buildPrimaryActionButton(
              key: const Key('action_bar_add_outgoing'),
              icon: Icons.north_east_rounded,
              label: 'Add Outgoing',
              onPressed: () => MobileActionSheets.showAddExpenseSheet(context),
            ),
          ],
          if (canExportFinancials)
            _buildSecondaryActionButton(
              key: const Key('action_bar_pnl_report'),
              icon: Icons.picture_as_pdf_outlined,
              label: 'P&L Report',
              isDark: isDark,
              onPressed: () => PdfService.showProfitLoss(context),
            ),
          if (canManageAccounts || canExportFinancials)
            _buildSecondaryActionButton(
              key: const Key('action_bar_print_receipt'),
              icon: Icons.print_rounded,
              label: 'Print',
              isDark: isDark,
              onPressed: () => _onPrintAccountsPressed(context),
            ),
        ];

      case 7:
        // TEAM & WORKFORCE
        final canManageTeam = AppPermissions.canManageTeam(role, user: user);
        return [
          if (canManageTeam)
            _buildPrimaryActionButton(
              key: const Key('action_bar_invite_staff'),
              icon: Icons.person_add_rounded,
              label: 'Invite Staff',
              onPressed: () => MobileActionSheets.showInviteStaffSheet(context),
            ),
          _buildSecondaryActionButton(
            key: const Key('action_bar_view_labour_roll'),
            icon: Icons.calendar_month_rounded,
            label: 'View Labour Roll',
            isDark: isDark,
            onPressed: () => MobileActionSheets.showLabourRollViewer(context),
          ),
          _buildSecondaryActionButton(
            key: const Key('action_bar_labour_roll'),
            icon: Icons.groups_rounded,
            label: 'Labour Roll',
            isDark: isDark,
            onPressed: () =>
                MobileActionSheets.showLabourAttendanceSheet(context),
          ),
        ];

      case 8:
        // VENDORS & TRADE PARTNERS
        final canManageVendors = AppPermissions.canManageVendors(
          role,
          user: user,
        );
        return [
          if (canManageVendors)
            _buildPrimaryActionButton(
              key: const Key('action_bar_add_vendor'),
              icon: Icons.storefront_rounded,
              label: 'Add Vendor',
              onPressed: () => MobileActionSheets.showAddVendorSheet(context),
            ),
        ];

      case 9:
        // TASKS & MILESTONES
        final canCreateTask = AppPermissions.canCreateTask(role, user: user);
        return [
          if (canCreateTask)
            _buildPrimaryActionButton(
              key: const Key('action_bar_add_task'),
              icon: Icons.add_task_rounded,
              label: 'Add Task',
              onPressed: () => MobileActionSheets.showCreateTaskSheet(context),
            ),
        ];

      default:
        return [];
    }
  }

  String _getScreenTitle(int index) {
    switch (index) {
      case 0:
        return 'Hub';
      case 1:
        return 'Sales';
      case 2:
        return 'Projects';
      case 3:
        return 'Drawings';
      case 4:
        return 'Materials';
      case 5:
        return 'Change Requests';
      case 6:
        return 'Accounts';
      case 7:
        return 'Team';
      case 8:
        return 'Vendors';
      case 9:
        return 'Tasks';
      default:
        return '';
    }
  }

  void _onPrintAccountsPressed(BuildContext context) {
    final receipts = StorageService.getReceipts();
    final invoices = StorageService.getInvoices();
    if (receipts.isNotEmpty && invoices.isNotEmpty) {
      _showCombinedPrintPickerSheet(context, invoices, receipts);
      return;
    }
    if (receipts.isNotEmpty) {
      _onPrintReceiptPressed(context);
      return;
    }
    if (invoices.isNotEmpty) {
      _onPrintInvoicePressed(context);
      return;
    }
    AppNotification.show(
      context,
      message: 'No transactions available to print yet.',
      backgroundColor: AppColors.warning,
    );
  }

  void _showCombinedPrintPickerSheet(
    BuildContext context,
    List<Map<String, dynamic>> invoices,
    List<Map<String, dynamic>> receipts,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final entries = <({bool isInvoice, Map<String, dynamic> doc})>[
      for (final inv in invoices) (isInvoice: true, doc: inv),
      for (final rec in receipts) (isInvoice: false, doc: rec),
    ];
    showAppModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return Container(
          decoration: BoxDecoration(
            color: isDark ? AppColors.darkCard : AppColors.lightCard,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            border: Border.all(
              color: (isDark ? AppColors.darkBorder : AppColors.lightBorder)
                  .withValues(alpha: 0.8),
              width: 0.8,
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(ctx).size.height * 0.7,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.print_rounded,
                    color: AppColors.brandPeach,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(AppStrings.tr('Select Invoice or Receipt to Print'),
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: isDark
                            ? AppColors.textLightPrimary
                            : AppColors.textDarkPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: entries.length,
                  separatorBuilder: (_, _) => Divider(
                    height: 1,
                    color:
                        (isDark ? AppColors.darkBorder : AppColors.lightBorder)
                            .withValues(alpha: 0.5),
                  ),
                  itemBuilder: (_, idx) {
                    final item = entries[idx];
                    final doc = item.doc;
                    final docId =
                        (doc['id'] ??
                                doc['invoiceNumber'] ??
                                doc['receiptNumber'] ??
                                '')
                            .toString();
                    final label =
                        (doc['title'] ??
                                doc['client'] ??
                                doc['receivedFrom'] ??
                                docId)
                            .toString();
                    final amount = (doc['amount'] ?? '₹ 0').toString();
                    final kindLabel = item.isInvoice
                        ? 'Tax Invoice'
                        : 'Receipt';
                    void openPreview() {
                      Navigator.of(ctx).pop();
                      PdfService.showPdfViewer(
                        context,
                        title: '$kindLabel $docId',
                        documentBuilder: () => item.isInvoice
                            ? PdfService.generateInvoicePdf(doc)
                            : PdfService.generateReceiptPdf(doc),
                      );
                    }

                    return Material(
                      color: Colors.transparent,
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 2,
                        ),
                        leading: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color:
                                (item.isInvoice
                                        ? AppColors.brandPeach
                                        : AppColors.success)
                                    .withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Icon(
                            item.isInvoice
                                ? Icons.receipt_long_rounded
                                : Icons.task_alt_rounded,
                            color: item.isInvoice
                                ? AppColors.brandPeach
                                : AppColors.success,
                            size: 19,
                          ),
                        ),
                        title: Text(
                          '$kindLabel • $label',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          '$docId • $amount',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: isDark
                                ? AppColors.textLightMuted
                                : AppColors.textDarkMuted,
                          ),
                        ),
                        trailing: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.brandPeach,
                            foregroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            minimumSize: const Size(0, 32),
                          ),
                          onPressed: openPreview,
                          child: Text(AppStrings.tr('Print'),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        onTap: openPreview,
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _onPrintInvoicePressed(BuildContext context) {
    final invoices = StorageService.getInvoices();
    if (invoices.isEmpty) {
      AppNotification.show(
        context,
        message: 'No invoice records available to print.',
      );
      return;
    }
    if (invoices.length == 1) {
      final inv = invoices.first;
      PdfService.showPdfViewer(
        context,
        title: 'Tax Invoice ${inv['id'] ?? inv['invoiceNumber'] ?? ''}',
        documentBuilder: () => PdfService.generateInvoicePdf(inv),
      );
      return;
    }
    _showInvoicePrintPickerSheet(context, invoices);
  }

  void _showInvoicePrintPickerSheet(
    BuildContext context,
    List<Map<String, dynamic>> invoices,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showAppModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return Container(
          decoration: BoxDecoration(
            color: isDark ? AppColors.darkCard : AppColors.lightCard,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            border: Border.all(
              color: (isDark ? AppColors.darkBorder : AppColors.lightBorder)
                  .withValues(alpha: 0.8),
              width: 0.8,
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(ctx).size.height * 0.65,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: (isDark ? Colors.white24 : Colors.black12),
                    borderRadius: BorderRadius.circular(4.0),
                  ),
                ),
              ),
              Row(
                children: [
                  const Icon(
                    Icons.print_rounded,
                    color: AppColors.brandPeach,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Text(AppStrings.tr('Select Invoice to Print'),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: isDark
                          ? AppColors.textLightPrimary
                          : AppColors.textDarkPrimary,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: invoices.length,
                  separatorBuilder: (context, index) => Divider(
                    height: 1,
                    color:
                        (isDark ? AppColors.darkBorder : AppColors.lightBorder)
                            .withValues(alpha: 0.5),
                  ),
                  itemBuilder: (context, index) {
                    final inv = invoices[index];
                    final invId =
                        inv['id'] ?? inv['invoiceNumber'] ?? 'INV-$index';
                    final client = inv['client'] ?? 'Client';
                    final amount = inv['amount'] ?? '₹ 0';
                    final date = inv['date'] ?? '';
                    return Material(
                      color: Colors.transparent,
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        leading: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AppColors.brandPeach.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Icon(
                            Icons.receipt_long_rounded,
                            color: AppColors.brandPeach,
                            size: 20,
                          ),
                        ),
                        title: Text(
                          '$invId • $client',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          '$date • $amount',
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark
                                ? AppColors.textLightMuted
                                : AppColors.textDarkMuted,
                          ),
                        ),
                        trailing: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.brandPeach,
                            foregroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(4.0),
                            ),
                          ),
                          onPressed: () {
                            Navigator.of(ctx).pop();
                            PdfService.showPdfViewer(
                              context,
                              title: 'Tax Invoice $invId',
                              documentBuilder: () =>
                                  PdfService.generateInvoicePdf(inv),
                            );
                          },
                          icon: const Icon(Icons.print_rounded, size: 16),
                          label: Text(AppStrings.tr('Print'),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        onTap: () {
                          Navigator.of(ctx).pop();
                          PdfService.showPdfViewer(
                            context,
                            title: 'Tax Invoice $invId',
                            documentBuilder: () =>
                                PdfService.generateInvoicePdf(inv),
                          );
                        },
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _onPrintReceiptPressed(BuildContext context) {
    final receipts = StorageService.getReceipts();
    if (receipts.isEmpty) {
      AppNotification.show(
        context,
        message: 'No receipts available to print yet. Add a receipt first.',
        backgroundColor: AppColors.warning,
      );
      return;
    }
    if (receipts.length == 1) {
      final rec = receipts.first;
      PdfService.showPdfViewer(
        context,
        title: 'Receipt ${rec['id'] ?? ''}',
        documentBuilder: () => PdfService.generateReceiptPdf(rec),
      );
      return;
    }
    _showReceiptPrintPickerSheet(context, receipts);
  }

  void _showReceiptPrintPickerSheet(
    BuildContext context,
    List<Map<String, dynamic>> receipts,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showAppModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return Container(
          decoration: BoxDecoration(
            color: isDark ? AppColors.darkCard : AppColors.lightCard,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            border: Border.all(
              color: (isDark ? AppColors.darkBorder : AppColors.lightBorder)
                  .withValues(alpha: 0.8),
              width: 0.8,
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(ctx).size.height * 0.65,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: (isDark ? Colors.white24 : Colors.black12),
                    borderRadius: BorderRadius.circular(4.0),
                  ),
                ),
              ),
              Row(
                children: [
                  const Icon(
                    Icons.print_rounded,
                    color: AppColors.brandPeach,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Text(AppStrings.tr('Select Receipt to Print'),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: isDark
                          ? AppColors.textLightPrimary
                          : AppColors.textDarkPrimary,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: receipts.length,
                  separatorBuilder: (context, index) => Divider(
                    height: 1,
                    color:
                        (isDark ? AppColors.darkBorder : AppColors.lightBorder)
                            .withValues(alpha: 0.5),
                  ),
                  itemBuilder: (context, index) {
                    final rec = receipts[index];
                    final recId = rec['id'] ?? 'RCP-$index';
                    final party = rec['party'] ?? 'Client / Vendor';
                    final amount = rec['amount'] ?? '₹ 0';
                    final date = rec['timestamp'] ?? rec['date'] ?? '';
                    return Material(
                      color: Colors.transparent,
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        leading: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AppColors.brandPeach.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Icon(
                            Icons.receipt_rounded,
                            color: AppColors.brandPeach,
                            size: 20,
                          ),
                        ),
                        title: Text(
                          '$recId • $party',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          '$date • $amount',
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark
                                ? AppColors.textLightMuted
                                : AppColors.textDarkMuted,
                          ),
                        ),
                        trailing: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.brandPeach,
                            foregroundColor: Colors.black,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(4.0),
                            ),
                          ),
                          onPressed: () {
                            Navigator.of(ctx).pop();
                            PdfService.showPdfViewer(
                              context,
                              title: 'Receipt $recId',
                              documentBuilder: () =>
                                  PdfService.generateReceiptPdf(rec),
                            );
                          },
                          icon: const Icon(Icons.print_rounded, size: 16),
                          label: Text(AppStrings.tr('Print'),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        onTap: () {
                          Navigator.of(ctx).pop();
                          PdfService.showPdfViewer(
                            context,
                            title: 'Receipt $recId',
                            documentBuilder: () =>
                                PdfService.generateReceiptPdf(rec),
                          );
                        },
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
