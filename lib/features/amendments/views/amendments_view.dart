import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/services/backend_manager.dart';
import '../../../core/services/storage_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_sizes.dart';
import '../../../core/utils/app_notification.dart';
import '../../../core/utils/currency_utils.dart';
import '../../../core/widgets/expanded_detail_dialog.dart';
import '../../../core/widgets/screen_filter_button.dart';
import '../../../core/widgets/screen_layout.dart';
import '../../../core/widgets/stat_card.dart';
import '../../../core/widgets/stat_strip.dart';
import '../../../core/widgets/app_modal_sheet.dart';
import '../../../core/widgets/custom_entry_dropdown.dart';
import '../../../core/widgets/quick_fade_dropdown.dart';
import '../../dashboard/widgets/mobile_action_sheets.dart';

class AmendmentsView extends StatefulWidget {
  const AmendmentsView({super.key});

  static final ValueNotifier<int> openAddModalTrigger = ValueNotifier<int>(0);
  static final ValueNotifier<int> togglePendingSignOffTrigger =
      ValueNotifier<int>(0);

  @override
  State<AmendmentsView> createState() => _AmendmentsViewState();
}

class _AmendmentsViewState extends State<AmendmentsView> {
  String _selectedFilter = 'All';
  String _selectedProject = 'All';
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  final List<Map<String, dynamic>> _amendments = [];

  final List<String> _filterChips = [
    'All',
    'Under Review',
    'Client Approved',
    'In Execution',
    'Completed',
    'Urgent',
  ];

  @override
  void initState() {
    super.initState();
    _loadAmendments();
    MobileActionSheets.projectCreatedNotifier.addListener(_onProjectCreated);
    AmendmentsView.openAddModalTrigger.addListener(_onOpenAddModalTriggered);
    AmendmentsView.togglePendingSignOffTrigger.addListener(
      _onTogglePendingSignOffTriggered,
    );
    StorageService.cloudSyncNotifier.addListener(_onProjectCreated);
  }

  @override
  void dispose() {
    StorageService.cloudSyncNotifier.removeListener(_onProjectCreated);
    MobileActionSheets.projectCreatedNotifier.removeListener(_onProjectCreated);
    AmendmentsView.openAddModalTrigger.removeListener(_onOpenAddModalTriggered);
    AmendmentsView.togglePendingSignOffTrigger.removeListener(
      _onTogglePendingSignOffTriggered,
    );
    _searchController.dispose();
    super.dispose();
  }

  void _onTogglePendingSignOffTriggered() {
    if (!mounted) return;
    setState(() {
      _selectedFilter = _selectedFilter == 'Under Review'
          ? 'All'
          : 'Under Review';
    });
    AppNotification.show(
      context,
      message: _selectedFilter == 'Under Review'
          ? 'Showing change requests awaiting client sign-off.'
          : 'Showing all change requests.',
    );
  }

  void _onOpenAddModalTriggered() {
    if (mounted) {
      _showAddAmendmentModal(context);
    }
  }

  void _onProjectCreated() {
    if (mounted) {
      _loadAmendments();
    }
  }

  void _loadAmendments() {
    final list = StorageService.getAmendments();
    setState(() {
      _amendments.clear();
      _amendments.addAll(list);
    });
  }

  void _saveAmendments() {
    StorageService.saveAmendments(_amendments);
  }

  String? _previousStatus(String status) {
    switch (status) {
      case 'Client Approved':
        return 'Under Review';
      case 'In Execution':
        return 'Client Approved';
      case 'Completed':
        return 'In Execution';
      default:
        return null;
    }
  }

  void _declineAmendment(Map<String, dynamic> amd) {
    final id = (amd['id'] ?? 'AMD').toString();
    final removedIndex = _amendments.indexOf(amd);
    if (removedIndex == -1) return;
    final snapshot = Map<String, dynamic>.from(amd);

    setState(() => _amendments.removeAt(removedIndex));
    _saveAmendments();

    AppNotification.showUndo(
      context,
      message: 'Amendment $id declined & archived.',
      onUndo: () {
        if (!mounted) return;
        setState(() {
          final insertIdx = removedIndex.clamp(0, _amendments.length);
          _amendments.insert(insertIdx, snapshot);
        });
        _saveAmendments();
      },
      onCommit: () {
        BackendManager.instance.deleteDocument('amendments', id);
      },
    );
  }

  void _setAmendmentStatus(
    Map<String, dynamic> amd, {
    required String newStatus,
    required String message,
    String? newSignOffDate,
  }) {
    final prevStatus = amd['status'];
    final prevSignOff = amd['clientSignOffDate'];

    setState(() {
      amd['status'] = newStatus;
      if (newSignOffDate != null) {
        amd['clientSignOffDate'] = newSignOffDate;
      }
    });
    _saveAmendments();
    AppNotification.showUndo(
      context,
      message: message,
      onUndo: () {
        if (!mounted) return;
        setState(() {
          amd['status'] = prevStatus ?? 'Under Review';
          if (prevSignOff == null) {
            amd.remove('clientSignOffDate');
          } else {
            amd['clientSignOffDate'] = prevSignOff;
          }
        });
        _saveAmendments();
      },
    );
  }

  void _stepAmendmentBack(Map<String, dynamic> amd) {
    final current = (amd['status'] ?? 'Under Review').toString();
    final prev = _previousStatus(current);
    if (prev == null) return;
    final id = (amd['id'] ?? 'AMD').toString();
    _setAmendmentStatus(
      amd,
      newStatus: prev,
      newSignOffDate: prev == 'Under Review' ? 'Pending Client Sign-off' : null,
      message: 'Amendment $id moved back to $prev.',
    );
  }

  Widget _buildStepBackButton(
    Map<String, dynamic> amd,
    bool isDark, {
    VoidCallback? onBeforeStepBack,
  }) {
    final prev = _previousStatus((amd['status'] ?? '').toString());
    if (prev == null) return const SizedBox.shrink();
    return OutlinedButton.icon(
      style: AppSizes.compactOutlinedStyle(
        foregroundColor: isDark
            ? AppColors.textLightPrimary
            : AppColors.textDarkPrimary,
        borderColor: (isDark ? AppColors.darkBorder : AppColors.lightBorder)
            .withValues(alpha: 0.85),
        padding: const EdgeInsets.symmetric(horizontal: 13),
      ),
      onPressed: () {
        onBeforeStepBack?.call();
        _stepAmendmentBack(amd);
      },
      icon: const Icon(Icons.undo_rounded, size: 16),
      label: const Text(
        'Step Back',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: AppSizes.compactButtonFontSize,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Color _getStatusColor(String status) {
    final lower = status.toLowerCase();
    if (lower.contains('approved')) return AppColors.success;
    if (lower.contains('execution')) return AppColors.info;
    if (lower.contains('completed')) return const Color(0xFF9B51E0);
    if (lower.contains('review')) return AppColors.warning;
    return AppColors.textDarkMuted;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    int totalApproved = 0;
    int totalNetCostInt = 0;
    int totalDaysImpact = 0;

    for (final a in _amendments) {
      final status = (a['status'] ?? '').toString().toLowerCase();
      if (status.contains('approved') ||
          status.contains('execution') ||
          status.contains('completed')) {
        totalApproved++;
      }

      totalNetCostInt += CurrencyUtils.parseAmount(
        a['costImpact'] ?? a['cost'],
      );
      totalDaysImpact += CurrencyUtils.parseAmount(a['timelineImpact']);
    }

    final totalCostStr = totalNetCostInt > 0
        ? CurrencyUtils.formatInr(totalNetCostInt, symbol: '+₹ ')
        : '₹ 0';

    final filteredAmendments = _amendments.where((a) {
      final status = (a['status'] ?? '').toString();
      final priority = (a['priority'] ?? '').toString();
      final project = (a['project'] ?? '').toString();

      if (_selectedFilter != 'All') {
        if (_selectedFilter == 'Urgent') {
          if (!priority.toLowerCase().contains('urgent')) return false;
        } else if (!status.toLowerCase().contains(
          _selectedFilter.toLowerCase(),
        )) {
          return false;
        }
      }

      if (_selectedProject != 'All' && project != _selectedProject) {
        return false;
      }

      if (_searchQuery.isNotEmpty) {
        final title = (a['title'] ?? '').toString().toLowerCase();
        final proj = (a['project'] ?? '').toString().toLowerCase();
        final desc = (a['description'] ?? '').toString().toLowerCase();
        final reqBy = (a['requestedBy'] ?? '').toString().toLowerCase();
        final id = (a['id'] ?? '').toString().toLowerCase();

        if (!title.contains(_searchQuery) &&
            !proj.contains(_searchQuery) &&
            !desc.contains(_searchQuery) &&
            !reqBy.contains(_searchQuery) &&
            !id.contains(_searchQuery)) {
          return false;
        }
      }
      return true;
    }).toList();

    final projectsList = ['All', ...AppConstants.preExistingProjects];

    return ScreenScrollView(
      children: [
        const ScreenHeader('Change Requests'),
        const SizedBox(height: ScreenLayout.headerGap),

        // Stat Strip
        StatStrip(
          cards: [
            StatCard(
              title: 'Total Variations',
              value: '${_amendments.length} Logged',
              icon: Icons.published_with_changes_rounded,
              accentColor: AppColors.brandPeach,
            ),
            StatCard(
              title: 'Net Value Added',
              value: totalCostStr,
              icon: Icons.add_chart_rounded,
              accentColor: AppColors.success,
            ),
            StatCard(
              title: 'Schedule Deviation',
              value: '+$totalDaysImpact Days',
              icon: Icons.schedule_rounded,
              accentColor: AppColors.warning,
            ),
            StatCard(
              title: 'Client Approved',
              value: '$totalApproved Signed',
              icon: Icons.verified_user_rounded,
              accentColor: AppColors.info,
            ),
          ],
        ),
        const SizedBox(height: ScreenLayout.sectionGap),

        // Search Bar
        ScreenSearchField(
          controller: _searchController,
          hintText: 'Search variations, project, client or amendment ID...',
          onChanged: (q) => setState(() => _searchQuery = q),
        ),
        const SizedBox(height: ScreenLayout.controlGap),

        // Filter Change Requests Button (matches Projects filter button)
        Builder(
          builder: (_) {
            final isFiltered =
                _selectedFilter != 'All' || _selectedProject != 'All';
            final activeParts = <String>[
              if (_selectedFilter != 'All') _selectedFilter,
              if (_selectedProject != 'All') _selectedProject,
            ];
            return ScreenFilterButton(
              buttonKey: const Key('amendments_filter_btn'),
              isFiltered: isFiltered,
              label: !isFiltered
                  ? 'Filter Change Requests (${_amendments.length})'
                  : 'Filter: ${activeParts.join(' · ')} (${filteredAmendments.length})',
              onClear: () => setState(() {
                _selectedFilter = 'All';
                _selectedProject = 'All';
              }),
              onPressed: () {
                showScreenFilterSheet(
                  context: context,
                  title: 'Filter Change Requests',
                  selectedValue: _selectedFilter,
                  options: [
                    for (final filter in _filterChips)
                      ScreenFilterOption(
                        value: filter,
                        label: filter == 'All' ? 'All Change Requests' : filter,
                        icon: filter == 'Urgent'
                            ? Icons.flag_rounded
                            : Icons.published_with_changes_rounded,
                        count: filter == 'All'
                            ? _amendments.length
                            : filter == 'Urgent'
                            ? _amendments
                                  .where(
                                    (a) => (a['priority'] ?? '')
                                        .toString()
                                        .toLowerCase()
                                        .contains('urgent'),
                                  )
                                  .length
                            : _amendments
                                  .where(
                                    (a) => (a['status'] ?? '')
                                        .toString()
                                        .toLowerCase()
                                        .contains(filter.toLowerCase()),
                                  )
                                  .length,
                      ),
                  ],
                  onSelected: (val) => setState(() => _selectedFilter = val),
                  secondarySectionTitle: 'Project',
                  selectedSecondaryValue: _selectedProject,
                  secondaryOptions: projectsList.length > 1
                      ? [
                          for (final p in projectsList)
                            ScreenFilterOption(
                              value: p,
                              label: p == 'All' ? 'All Projects' : p,
                              icon: Icons.apartment_rounded,
                              count: p == 'All'
                                  ? _amendments.length
                                  : _amendments
                                        .where(
                                          (a) =>
                                              (a['project'] ?? '').toString() ==
                                              p,
                                        )
                                        .length,
                            ),
                        ]
                      : null,
                  onSecondarySelected: (proj) =>
                      setState(() => _selectedProject = proj),
                  onReset: () => setState(() {
                    _selectedFilter = 'All';
                    _selectedProject = 'All';
                  }),
                );
              },
            );
          },
        ),
        const SizedBox(height: ScreenLayout.listGap),

        // Amendments List — smooth cross-fade on filter change
        FilterSwitcher(
          child: filteredAmendments.isEmpty
              ? EmptyStateCard(
                  key: ValueKey(
                    'empty_amd_${_selectedFilter}_$_selectedProject',
                  ),
                  icon: Icons.published_with_changes_outlined,
                  title: AppStrings.tr('No Change Requests Found'),
                  message:
                      (_searchQuery.isNotEmpty ||
                          _selectedFilter != 'All' ||
                          _selectedProject != 'All')
                      ? 'No change requests match your current filter.'
                      : AppStrings.tr(
                          'No change requests yet. Tap below to log a scope or cost change.',
                        ),
                  action:
                      (_searchQuery.isNotEmpty ||
                          _selectedFilter != 'All' ||
                          _selectedProject != 'All')
                      ? ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.brandPeach,
                            foregroundColor: Colors.black,
                          ),
                          onPressed: () {
                            setState(() {
                              _selectedFilter = 'All';
                              _selectedProject = 'All';
                              _searchQuery = '';
                              _searchController.clear();
                            });
                          },
                          icon: const Icon(Icons.refresh_rounded, size: 16),
                          label: const Text(
                            'Clear Filters & View All',
                            style: TextStyle(
                              fontSize: AppSizes.buttonFontSize,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        )
                      : ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.brandPeach,
                            foregroundColor: Colors.black,
                          ),
                          onPressed: () => _showAddAmendmentModal(context),
                          icon: const Icon(
                            Icons.add_circle_outline_rounded,
                            size: 18,
                          ),
                          label: Text(
                            AppStrings.tr('New Change Request'),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                )
              : ResponsiveCardGrid(
                  key: ValueKey(
                    'amd_${_selectedFilter}_${_selectedProject}_${filteredAmendments.length}',
                  ),
                  children: [
                    for (final amd in filteredAmendments)
                      _buildAmendmentCard(context, amd, isDark),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildAmendmentCard(
    BuildContext context,
    Map<String, dynamic> amd,
    bool isDark,
  ) {
    final id = (amd['id'] ?? 'AMD-001').toString();
    final title = (amd['title'] ?? 'Scope Amendment').toString();
    final project = (amd['project'] ?? 'General Site').toString();
    final initiatedBy = (amd['initiatedBy'] ?? 'Client Request').toString();
    final costImpact = (amd['costImpact'] ?? '₹ 0').toString();
    final timelineImpact = (amd['timelineImpact'] ?? '+0 Days').toString();
    final priority = (amd['priority'] ?? 'Medium').toString();
    final status = (amd['status'] ?? 'Under Review').toString();
    final requestedBy = (amd['requestedBy'] ?? 'Client').toString();
    final description = (amd['description'] ?? '').toString();
    final signOffDate = (amd['clientSignOffDate'] ?? 'Pending').toString();

    final statusColor = _getStatusColor(status);
    final isUrgent = priority.toLowerCase().contains('urgent');

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(6.0),
        onTap: () => _showAmendmentExpandedBox(context, amd, isDark),
        child: Container(
          decoration: AppSizes.cardDecoration(isDark),
          padding: AppSizes.cardPadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header Row: ID + Priority + Status Badge
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    Wrap(
                      spacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color:
                                (isDark
                                        ? AppColors.darkCardElevated
                                        : AppColors.lightBackground)
                                    .withValues(alpha: 0.8),
                            borderRadius: BorderRadius.circular(4.0),
                          ),
                          child: Text(
                            id,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: isDark
                                  ? AppColors.textLightMuted
                                  : AppColors.textDarkMuted,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color:
                                (isUrgent
                                        ? AppColors.error
                                        : AppColors.brandPeach)
                                    .withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(4.0),
                          ),
                          child: Text(
                            priority.toUpperCase(),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: isUrgent
                                  ? AppColors.error
                                  : AppColors.brandPeach,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3.5,
                      ),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(4.0),
                        border: Border.all(
                          color: statusColor.withValues(alpha: 0.5),
                          width: 0.8,
                        ),
                      ),
                      child: Text(
                        status.toUpperCase(),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                          color: statusColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              // Title & Project
              Text(
                title,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: isDark
                      ? AppColors.textLightPrimary
                      : AppColors.textDarkPrimary,
                ),
              ),
              const SizedBox(height: 3),
              Row(
                children: [
                  const Icon(
                    Icons.apartment_rounded,
                    size: 13,
                    color: AppColors.brandPeach,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      project,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: isDark
                            ? AppColors.textLightSecondary
                            : AppColors.textDarkSecondary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1.5,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.brandPeach.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(4.0),
                    ),
                    child: Text(
                      initiatedBy,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppColors.brandPeach,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Cost & Timeline Impact Highlights
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.success.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(4.0),
                        border: Border.all(
                          color: AppColors.success.withValues(alpha: 0.3),
                          width: 0.8,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'FINANCIAL IMPACT',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                              color: AppColors.success,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            costImpact,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: AppColors.success,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.warning.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(4.0),
                        border: Border.all(
                          color: AppColors.warning.withValues(alpha: 0.3),
                          width: 0.8,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'SCHEDULE IMPACT',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                              color: AppColors.warning,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            timelineImpact,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: AppColors.warning,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Description & Scope Narrative
              if (description.isNotEmpty) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color:
                        (isDark
                                ? AppColors.darkCardElevated
                                : AppColors.lightBackground)
                            .withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(4.0),
                  ),
                  child: Text(
                    description,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.4,
                      color: isDark
                          ? AppColors.textLightSecondary
                          : AppColors.textDarkSecondary,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
              ],

              // Client Sign-off & Requested By Row
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  StatusTagPill(label: 'By: $requestedBy'),
                  StatusTagPill(
                    label: 'Sign-off: $signOffDate',
                    accentColor: signOffDate != 'Pending'
                        ? AppColors.success
                        : null,
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Action Progression Buttons
              Row(
                children: [
                  if (status == 'Under Review') ...[
                    Expanded(
                      child: OutlinedButton.icon(
                        style: AppSizes.compactOutlinedStyle(
                          foregroundColor: AppColors.error,
                          borderColor: AppColors.error.withValues(alpha: 0.7),
                        ),
                        onPressed: () => _declineAmendment(amd),
                        icon: const Icon(Icons.close_rounded, size: 16),
                        label: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'Decline',
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: AppSizes.compactButtonFontSize,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: AppSizes.compactElevatedStyle(
                          backgroundColor: AppColors.brandPeach,
                          foregroundColor: Colors.black,
                        ),
                        onPressed: () {
                          _setAmendmentStatus(
                            amd,
                            newStatus: 'Client Approved',
                            newSignOffDate: DateFormat('dd MMM yyyy')
                                .format(DateTime.now()),
                            message: 'Amendment $id approved by client.',
                          );
                        },
                        icon: const Icon(Icons.thumb_up_alt_rounded, size: 16),
                        label: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'Client Approved ✓',
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: AppSizes.compactButtonFontSize,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ] else if (status == 'Client Approved') ...[
                    _buildStepBackButton(amd, isDark),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: AppSizes.compactElevatedStyle(
                          backgroundColor: AppColors.info,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                        ),
                        onPressed: () {
                          _setAmendmentStatus(
                            amd,
                            newStatus: 'In Execution',
                            message:
                                'Amendment $id transitioned into Site Execution.',
                          );
                        },
                        icon: const Icon(Icons.construction_rounded, size: 16),
                        label: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'Move to Site Execution',
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: AppSizes.compactButtonFontSize,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ] else if (status == 'In Execution') ...[
                    _buildStepBackButton(amd, isDark),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: AppSizes.compactElevatedStyle(
                          backgroundColor: AppColors.success,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                        ),
                        onPressed: () {
                          _setAmendmentStatus(
                            amd,
                            newStatus: 'Completed',
                            message:
                                'Amendment $id completed and marked for invoicing.',
                          );
                        },
                        icon: const Icon(Icons.check_circle_rounded, size: 16),
                        label: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'Mark Scope Completed',
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: AppSizes.compactButtonFontSize,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ] else ...[
                    _buildStepBackButton(amd, isDark),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Container(
                        height: AppSizes.compactButtonHeight,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFF9B51E0)
                              .withValues(alpha: 0.12),
                          borderRadius: AppSizes.borderRadiusMd,
                          border: Border.all(
                            color: const Color(0xFF9B51E0)
                                .withValues(alpha: 0.3),
                            width: 0.8,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.verified_rounded,
                              size: 15,
                              color: Color(0xFF9B51E0),
                            ),
                            SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                'Variation Executed & Completed ✓',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF9B51E0),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showAmendmentExpandedBox(
    BuildContext context,
    Map<String, dynamic> amd,
    bool isDark,
  ) {
    final id = (amd['id'] ?? 'AMD-001').toString();
    final title = (amd['title'] ?? 'Scope Amendment').toString();
    final project = (amd['project'] ?? 'General Site').toString();
    final initiatedBy = (amd['initiatedBy'] ?? 'Client Request').toString();
    final costImpact = (amd['costImpact'] ?? '₹ 0').toString();
    final timelineImpact = (amd['timelineImpact'] ?? '+0 Days').toString();
    final priority = (amd['priority'] ?? 'Medium').toString();
    final status = (amd['status'] ?? 'Under Review').toString();
    final requestedBy = (amd['requestedBy'] ?? 'Client').toString();
    final description = (amd['description'] ?? '').toString();
    final signOffDate = (amd['clientSignOffDate'] ?? 'Pending').toString();
    final statusColor = _getStatusColor(status);

    showExpandedDetailBox(
      context: context,
      title: title,
      subtitle: '$id • $project',
      headerIcon: Icons.published_with_changes_rounded,
      accentColor: statusColor,
      badgeLabel: status,
      badgeColor: statusColor,
      bodyBuilder: (dialogCtx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DetailMetricGrid(
            isDark: isDark,
            metrics: [
              DetailMetric(
                label: 'Financial Impact',
                value: costImpact,
                color: AppColors.success,
                icon: Icons.currency_rupee_rounded,
              ),
              DetailMetric(
                label: 'Schedule Impact',
                value: timelineImpact,
                color: AppColors.warning,
                icon: Icons.schedule_rounded,
              ),
              DetailMetric(
                label: 'Priority',
                value: priority,
                color: priority.toLowerCase().contains('urgent')
                    ? AppColors.error
                    : AppColors.brandPeach,
                icon: Icons.priority_high_rounded,
              ),
              DetailMetric(
                label: 'Client Sign-off',
                value: signOffDate,
                color: signOffDate != 'Pending' ? AppColors.success : null,
                icon: Icons.verified_outlined,
              ),
            ],
          ),
          const SizedBox(height: 16),
          DetailSectionTitle(label: 'Variation Details', isDark: isDark),
          DetailInfoRow(
            icon: Icons.apartment_rounded,
            label: 'Project Site',
            value: project,
            isDark: isDark,
          ),
          DetailInfoRow(
            icon: Icons.assignment_ind_outlined,
            label: 'Initiated By',
            value: initiatedBy,
            isDark: isDark,
          ),
          DetailInfoRow(
            icon: Icons.person_outline_rounded,
            label: 'Requested By',
            value: requestedBy,
            isDark: isDark,
          ),
          if (description.isNotEmpty) ...[
            const SizedBox(height: 12),
            DetailNoteBox(
              label: 'SCOPE DESCRIPTION',
              text: description,
              isDark: isDark,
            ),
          ],
        ],
      ),
      actionsBuilder: (dialogCtx) => [
        if (status == 'Under Review') ...[
          OutlinedButton(
            style: OutlinedButton.styleFrom(foregroundColor: AppColors.error),
            onPressed: () {
              Navigator.of(dialogCtx).pop();
              _declineAmendment(amd);
            },
            child: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('Decline', maxLines: 1),
            ),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.brandPeach,
              foregroundColor: Colors.black,
            ),
            icon: const Icon(Icons.thumb_up_alt_rounded, size: 15),
            label: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('Client Approved', maxLines: 1),
            ),
            onPressed: () {
              Navigator.of(dialogCtx).pop();
              _setAmendmentStatus(
                amd,
                newStatus: 'Client Approved',
                newSignOffDate: DateFormat('dd MMM yyyy')
                    .format(DateTime.now()),
                message: 'Amendment $id approved by client.',
              );
            },
          ),
        ] else if (status == 'Client Approved') ...[
          _buildStepBackButton(
            amd,
            isDark,
            onBeforeStepBack: () => Navigator.of(dialogCtx).pop(),
          ),
          ElevatedButton.icon(
            style: AppSizes.compactElevatedStyle(
              backgroundColor: AppColors.info,
              foregroundColor: Colors.white,
            ),
            icon: const Icon(Icons.construction_rounded, size: 15),
            label: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('Move to Site Execution', maxLines: 1),
            ),
            onPressed: () {
              Navigator.of(dialogCtx).pop();
              _setAmendmentStatus(
                amd,
                newStatus: 'In Execution',
                message: 'Amendment $id transitioned into Site Execution.',
              );
            },
          ),
        ] else if (status == 'In Execution') ...[
          _buildStepBackButton(
            amd,
            isDark,
            onBeforeStepBack: () => Navigator.of(dialogCtx).pop(),
          ),
          ElevatedButton.icon(
            style: AppSizes.compactElevatedStyle(
              backgroundColor: AppColors.success,
              foregroundColor: Colors.white,
            ),
            icon: const Icon(Icons.check_circle_rounded, size: 15),
            label: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('Mark Completed', maxLines: 1),
            ),
            onPressed: () {
              Navigator.of(dialogCtx).pop();
              _setAmendmentStatus(
                amd,
                newStatus: 'Completed',
                message: 'Amendment $id completed and marked for invoicing.',
              );
            },
          ),
        ] else ...[
          _buildStepBackButton(
            amd,
            isDark,
            onBeforeStepBack: () => Navigator.of(dialogCtx).pop(),
          ),
          OutlinedButton(
            style: AppSizes.compactOutlinedStyle(
              foregroundColor: isDark
                  ? AppColors.textLightPrimary
                  : AppColors.textDarkPrimary,
              borderColor: isDark
                  ? AppColors.darkBorder
                  : AppColors.lightBorder,
            ),
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(AppStrings.tr('Close'), maxLines: 1),
            ),
          ),
        ],
      ],
    );
  }

  void _showAddAmendmentModal(BuildContext context) {
    final titleCtrl = TextEditingController();
    final costCtrl = TextEditingController();
    final daysCtrl = TextEditingController(text: '3');
    final reqByCtrl = TextEditingController(text: 'Client Request');
    final descCtrl = TextEditingController();

    String selectedProj = AppConstants.preExistingProjects.isNotEmpty
        ? AppConstants.preExistingProjects.first
        : 'Aurelia Sea-Facing Penthouse 42';
    String selectedReason = 'Client Request';
    String selectedPriority = 'Medium';

    final isDark = Theme.of(context).brightness == Brightness.dark;

    showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Container(
          decoration: BoxDecoration(
            color: isDark ? AppColors.darkCardElevated : AppColors.lightCard,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
          ),
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Text(
                        'Log Scope Amendment / Variation',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text('Amendment Title *'),
                    ),
                    hintText: 'e.g. Master Bedroom Motorized Curtain Tracks',
                  ),
                ),
                const SizedBox(height: 12),
                QuickFadeDropdown<String>(
                  initialValue: selectedProj,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Associated Project Site *',
                  ),
                  items: AppConstants.preExistingProjects
                      .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setModalState(() => selectedProj = val);
                  },
                ),
                const SizedBox(height: 12),
                CustomEntryDropdown(
                  value: selectedReason,
                  decoration: const InputDecoration(
                    labelText: 'Variation Trigger *',
                  ),
                  customFieldLabel: 'Custom Variation Trigger',
                  customFieldHint: 'Enter custom trigger...',
                  options: const [
                    'Client Request',
                    'Site Engineering Condition',
                    'Design Refinement',
                    'Material Upgrade',
                  ],
                  onChanged: (val) {
                    setModalState(() => selectedReason = val);
                  },
                ),
                const SizedBox(height: 12),
                CustomEntryDropdown(
                  value: selectedPriority,
                  decoration: const InputDecoration(labelText: 'Priority *'),
                  customFieldLabel: 'Custom Priority',
                  customFieldHint: 'Enter custom priority...',
                  options: const ['Urgent', 'High', 'Medium', 'Low'],
                  onChanged: (val) {
                    setModalState(() => selectedPriority = val);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: costCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text('Cost Impact (INR ₹)'),
                    ),
                    hintText: 'e.g. 185000',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: daysCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text('Schedule Impact (+Days)'),
                    ),
                    hintText: 'e.g. 5',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: reqByCtrl,
                  decoration: const InputDecoration(
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text('Requested By / Approver'),
                    ),
                    hintText: 'e.g. Mrs. Ananya Goenka',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: descCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Scope Details & Architectural Justification',
                      ),
                    ),
                    hintText: 'Explain exact changes to drawings, joinery, materials, and automation...',
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.brandPeach,
                      foregroundColor: Colors.black,
                      elevation: 0,
                    ),
                    onPressed: () {
                      final title = titleCtrl.text.trim();
                      if (title.isEmpty) {
                        AppNotification.show(
                          context,
                          message: 'Please provide an amendment title.',
                        );
                        return;
                      }

                      final parsedCost = CurrencyUtils.parseAmount(
                        costCtrl.text,
                      );
                      final costFormatted = parsedCost > 0
                          ? CurrencyUtils.formatInr(parsedCost, symbol: '+₹ ')
                          : '₹ 0';

                      final parsedDays = CurrencyUtils.parseAmount(
                        daysCtrl.text,
                      );
                      final daysFormatted = '+$parsedDays Days';

                      final newAmd = {
                        'id':
                            'AMD-${DateTime.now().millisecondsSinceEpoch % 10000}',
                        'title': title,
                        'project': selectedProj,
                        'initiatedBy': selectedReason,
                        'costImpact': costFormatted,
                        'timelineImpact': daysFormatted,
                        'priority': selectedPriority,
                        'status': 'Under Review',
                        'requestedBy': reqByCtrl.text.trim().isEmpty
                            ? 'Client Request'
                            : reqByCtrl.text.trim(),
                        'description': descCtrl.text.trim(),
                        'clientSignOffDate': 'Pending Client Sign-off',
                      };

                      setState(() {
                        _amendments.insert(0, newAmd);
                      });
                      _saveAmendments();

                      Navigator.pop(ctx);
                      AppNotification.show(
                        context,
                        message:
                            'Scope amendment "$title" logged successfully.',
                      );
                    },
                    icon: const Icon(Icons.save_rounded, size: 18),
                    label: const Text(
                      'Log & Publish Amendment',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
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
}
