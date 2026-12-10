import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_sizes.dart';
import '../../../core/widgets/app_modal_sheet.dart';

class _MoreModuleSpec {
  final int screenIndex;
  final Key key;
  final String title;
  final IconData icon;
  final Color accentColor;

  const _MoreModuleSpec({
    required this.screenIndex,
    required this.key,
    required this.title,
    required this.icon,
    required this.accentColor,
  });
}

/// Compact, role-aware modal sheet for all modules not shown in the primary 4-tab bottom bar.
class MoreModulesSheet extends StatelessWidget {
  final int currentScreenIndex;
  final int pendingStaffCount;
  final ValueChanged<int> onSelectTab;
  final List<int> primaryTabIndices;
  final List<int>? allowedTabIndices;

  const MoreModulesSheet({
    super.key,
    required this.currentScreenIndex,
    required this.pendingStaffCount,
    required this.onSelectTab,
    this.primaryTabIndices = const [0, 1, 2, 6],
    this.allowedTabIndices,
  });

  static const List<_MoreModuleSpec> _allModuleSpecs = [
    _MoreModuleSpec(
      screenIndex: 1,
      key: Key('more_sheet_module_sales'),
      title: 'Sales',
      icon: Icons.campaign_rounded,
      accentColor: Color(0xFFEC4899),
    ),
    _MoreModuleSpec(
      screenIndex: 2,
      key: Key('more_sheet_module_projects'),
      title: 'Projects',
      icon: Icons.apartment_rounded,
      accentColor: Color(0xFF3B82F6),
    ),
    _MoreModuleSpec(
      screenIndex: 3,
      key: Key('more_sheet_module_design'),
      title: 'Drawings',
      icon: Icons.draw_rounded,
      accentColor: Color(0xFF6366F1),
    ),
    _MoreModuleSpec(
      screenIndex: 4,
      key: Key('more_sheet_module_materials'),
      title: 'Materials',
      icon: Icons.inventory_2_rounded,
      accentColor: Color(0xFFF59E0B),
    ),
    _MoreModuleSpec(
      screenIndex: 6,
      key: Key('more_sheet_module_accounts'),
      title: 'Accounts',
      icon: Icons.account_balance_wallet_rounded,
      accentColor: Color(0xFF14B8A6),
    ),
    _MoreModuleSpec(
      screenIndex: 7,
      key: Key('more_sheet_module_team'),
      title: 'Team',
      icon: Icons.badge_rounded,
      accentColor: Color(0xFF10B981),
    ),
    _MoreModuleSpec(
      screenIndex: 9,
      key: Key('more_sheet_module_tasks'),
      title: 'Tasks',
      icon: Icons.task_alt_rounded,
      accentColor: Color(0xFF06B6D4),
    ),
  ];

  static void show(
    BuildContext context, {
    required int currentScreenIndex,
    required int pendingStaffCount,
    required ValueChanged<int> onSelectTab,
    List<int> primaryTabIndices = const [0, 1, 2, 6],
    List<int>? allowedTabIndices,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandleBar: true,
      backgroundColor: isDark ? AppColors.darkCard : AppColors.lightCard,
      shape: AppSizes.sheetShape,
      builder: (ctx) => MoreModulesSheet(
        currentScreenIndex: currentScreenIndex,
        pendingStaffCount: pendingStaffCount,
        onSelectTab: onSelectTab,
        primaryTabIndices: primaryTabIndices,
        allowedTabIndices: allowedTabIndices,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final secondarySpecs = _allModuleSpecs
        .where(
          (spec) =>
              !primaryTabIndices.contains(spec.screenIndex) &&
              (allowedTabIndices == null ||
                  allowedTabIndices!.contains(spec.screenIndex)),
        )
        .toList();

    final rows = <Widget>[];
    for (int i = 0; i < secondarySpecs.length; i += 2) {
      if (i > 0) {
        rows.add(const SizedBox(height: 8));
      }
      final left = secondarySpecs[i];
      final right = i + 1 < secondarySpecs.length
          ? secondarySpecs[i + 1]
          : null;
      rows.add(
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _buildModuleCard(
                  context: context,
                  spec: left,
                  isDark: isDark,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: right != null
                    ? _buildModuleCard(
                        context: context,
                        spec: right,
                        isDark: isDark,
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      );
    }

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: rows,
        ),
      ),
    );
  }

  Widget _buildModuleCard({
    required BuildContext context,
    required _MoreModuleSpec spec,
    required bool isDark,
  }) {
    final isActive = currentScreenIndex == spec.screenIndex;
    final badgeText = spec.screenIndex == 7 && pendingStaffCount > 0
        ? '$pendingStaffCount Pending'
        : null;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: spec.key,
        onTap: () {
          Navigator.pop(context);
          onSelectTab(spec.screenIndex);
        },
        borderRadius: BorderRadius.circular(10.0),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
          decoration: BoxDecoration(
            color: isActive
                ? AppColors.brandPeach.withValues(alpha: isDark ? 0.16 : 0.12)
                : (isDark
                      ? AppColors.darkCardElevated
                      : AppColors.lightBackground),
            borderRadius: BorderRadius.circular(10.0),
            border: Border.all(
              color: isActive
                  ? AppColors.brandPeach
                  : (isDark ? AppColors.darkBorder : AppColors.lightBorder)
                        .withValues(alpha: 0.7),
              width: isActive ? 1.2 : 0.8,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: spec.accentColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8.0),
                    ),
                    child: Icon(spec.icon, color: spec.accentColor, size: 18),
                  ),
                  if (badgeText != null)
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.brandPeachDark,
                          borderRadius: BorderRadius.circular(4.0),
                        ),
                        child: Text(
                          badgeText,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    )
                  else if (isActive)
                    const Icon(
                      Icons.check_circle_rounded,
                      color: AppColors.brandPeach,
                      size: 16,
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                spec.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: isActive
                      ? AppColors.brandPeach
                      : (isDark
                            ? AppColors.textLightPrimary
                            : AppColors.textDarkPrimary),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
