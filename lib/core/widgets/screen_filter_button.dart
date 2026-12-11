import 'package:flutter/material.dart';

import '../localization/app_strings.dart';
import '../theme/app_colors.dart';
import '../theme/app_sizes.dart';
import '../theme/app_typography.dart';
import 'app_modal_sheet.dart';

/// Single filter option shown inside [showScreenFilterSheet].
class ScreenFilterOption {
  final String value;
  final String label;
  final IconData icon;
  final int? count;

  const ScreenFilterOption({
    required this.value,
    required this.label,
    this.icon = Icons.filter_list_rounded,
    this.count,
  });
}

/// Standardized full-width 44px filter button matching the Projects screen
/// filter button across every screen in the app.
class ScreenFilterButton extends StatelessWidget {
  final Key? buttonKey;
  final String label;
  final bool isFiltered;
  final VoidCallback onPressed;
  final VoidCallback? onClear;

  const ScreenFilterButton({
    super.key,
    this.buttonKey,
    required this.label,
    required this.isFiltered,
    required this.onPressed,
    this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return SizedBox(
      width: double.infinity,
      height: 44,
      child: OutlinedButton(
        key: buttonKey,
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: isFiltered
              ? AppColors.brandPeach.withValues(alpha: isDark ? 0.16 : 0.12)
              : (isDark ? AppColors.darkCard : AppColors.lightCard),
          foregroundColor: isFiltered
              ? AppColors.brandPeach
              : (isDark
                    ? AppColors.textLightPrimary
                    : AppColors.textDarkPrimary),
          side: BorderSide(
            color: isFiltered
                ? AppColors.brandPeach.withValues(alpha: 0.7)
                : (isDark ? AppColors.darkBorder : AppColors.lightBorder)
                      .withValues(alpha: 0.8),
            width: 0.9,
          ),
          shape: const RoundedRectangleBorder(
            borderRadius: AppSizes.borderRadiusMd,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.filter_list_rounded,
              size: 18,
              color: isFiltered
                  ? AppColors.brandPeach
                  : (isDark
                        ? AppColors.textLightSecondary
                        : AppColors.textDarkSecondary),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                AppStrings.tr(label),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (isFiltered && onClear != null) ...[
              const SizedBox(width: 8),
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onClear,
                child: const Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: AppColors.brandPeach,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Opens a standardized modal filter sheet identical in layout and styling to
/// `ProjectFilterSheet`, supporting primary filter options plus an optional
/// secondary filter section (such as project filtering).
Future<void> showScreenFilterSheet({
  required BuildContext context,
  required String title,
  required String selectedValue,
  required List<ScreenFilterOption> options,
  required ValueChanged<String> onSelected,
  String? secondarySectionTitle,
  String? selectedSecondaryValue,
  List<ScreenFilterOption>? secondaryOptions,
  ValueChanged<String>? onSecondarySelected,
  VoidCallback? onReset,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final hasActiveFilter =
      selectedValue != 'All' ||
      (selectedSecondaryValue != null && selectedSecondaryValue != 'All');

  return showAppModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 560),
    backgroundColor: isDark ? AppColors.darkCard : AppColors.lightCard,
    shape: AppSizes.sheetShape,
    builder: (bottomSheetContext) {
      return SafeArea(
        top: false,
        maintainBottomViewPadding: true,
        minimum: const EdgeInsets.only(bottom: 12.0),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(bottomSheetContext).size.height * 0.78,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: AppColors.brandPeach.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(AppSizes.radiusSm),
                      ),
                      child: const Icon(
                        Icons.filter_list_rounded,
                        color: AppColors.brandPeach,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        title,
                        style: AppTypography.titleMedium(isDark),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.close_rounded,
                        size: 20,
                        color: isDark
                            ? AppColors.textLightMuted
                            : AppColors.textDarkMuted,
                      ),
                      onPressed: () => Navigator.of(bottomSheetContext).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (final opt in options)
                          _buildFilterRow(
                            context: bottomSheetContext,
                            opt: opt,
                            isSelected: selectedValue == opt.value,
                            isDark: isDark,
                            onTap: () {
                              Navigator.of(bottomSheetContext).pop();
                              onSelected(opt.value);
                            },
                          ),
                        if (secondaryOptions != null &&
                            secondaryOptions.length > 1 &&
                            onSecondarySelected != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            secondarySectionTitle ?? 'Project',
                            style: AppTypography.labelSmall(isDark).copyWith(
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.6,
                            ),
                          ),
                          const SizedBox(height: 8),
                          for (final opt in secondaryOptions)
                            _buildFilterRow(
                              context: bottomSheetContext,
                              opt: opt,
                              isSelected: selectedSecondaryValue == opt.value,
                              isDark: isDark,
                              onTap: () {
                                Navigator.of(bottomSheetContext).pop();
                                onSecondarySelected(opt.value);
                              },
                            ),
                        ],
                      ],
                    ),
                  ),
                ),
                if (hasActiveFilter && onReset != null) ...[
                  const SizedBox(height: 6),
                  TextButton.icon(
                    onPressed: () {
                      Navigator.of(bottomSheetContext).pop();
                      onReset();
                    },
                    icon: const Icon(Icons.filter_alt_off_rounded, size: 16),
                    label: const Text('Reset Filter'),
                    style: TextButton.styleFrom(
                      foregroundColor: isDark
                          ? AppColors.textLightMuted
                          : AppColors.textDarkMuted,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    },
  );
}

Widget _buildFilterRow({
  required BuildContext context,
  required ScreenFilterOption opt,
  required bool isSelected,
  required bool isDark,
  required VoidCallback onTap,
}) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: InkWell(
      key: Key('screen_filter_option_${opt.value}'),
      borderRadius: AppSizes.borderRadiusMd,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.brandPeach.withValues(alpha: isDark ? 0.20 : 0.12)
              : Colors.transparent,
          borderRadius: AppSizes.borderRadiusMd,
          border: Border.all(
            color: isSelected
                ? AppColors.brandPeach
                : (isDark ? AppColors.darkBorder : AppColors.lightBorder)
                      .withValues(alpha: 0.5),
            width: isSelected ? 1.2 : 0.8,
          ),
        ),
        child: Row(
          children: [
            Icon(
              opt.icon,
              size: 16,
              color: isSelected
                  ? AppColors.brandPeach
                  : (isDark
                        ? AppColors.textLightMuted
                        : AppColors.textDarkMuted),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                opt.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                  color: isSelected
                      ? (isDark
                            ? AppColors.textLightPrimary
                            : AppColors.textDarkPrimary)
                      : (isDark
                            ? AppColors.textLightSecondary
                            : AppColors.textDarkSecondary),
                ),
              ),
            ),
            if (opt.count != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: isSelected
                      ? AppColors.brandPeach
                      : (isDark ? AppColors.darkBorder : AppColors.lightBorder),
                  borderRadius: BorderRadius.circular(6.0),
                ),
                child: Text(
                  '${opt.count}',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: isSelected
                        ? Colors.white
                        : (isDark
                              ? AppColors.textLightMuted
                              : AppColors.textDarkMuted),
                  ),
                ),
              ),
            if (isSelected) ...[
              const SizedBox(width: 8),
              const Icon(
                Icons.check_rounded,
                size: 16,
                color: AppColors.brandPeach,
              ),
            ],
          ],
        ),
      ),
    ),
  );
}
