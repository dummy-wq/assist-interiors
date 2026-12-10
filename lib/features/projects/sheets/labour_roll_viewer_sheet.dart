import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../core/permissions/app_permissions.dart';
import '../../../core/services/storage_service.dart';
import '../../auth/state/auth_provider.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_sizes.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/app_notification.dart';
import '../../../core/widgets/app_modal_sheet.dart';
import '../../dashboard/widgets/mobile_action_sheets.dart';

/// Sort direction for labour roll dates and entries.
enum LabourRollSortOrder { newestFirst, oldestFirst }

/// View mode inside [LabourRollViewerSheet].
enum _LabourRollViewMode { dayDetail, allByDate, monthsTimeline }

/// Represents a single calendar month inside a year segment.
class LabourRollMonthSegment {
  final int year;
  final int month;

  const LabourRollMonthSegment({required this.year, required this.month});

  DateTime get firstDay => DateTime(year, month, 1);

  int get daysInMonth => DateUtils.getDaysInMonth(year, month);

  String get monthLabel => DateFormat('MMMM yyyy').format(firstDay);

  String get shortMonthLabel => DateFormat('MMM yyyy').format(firstDay);

  List<DateTime> get days => List<DateTime>.generate(
    daysInMonth,
    (index) => DateTime(year, month, index + 1),
  );
}

/// Represents a year section containing its ordered month segments.
class LabourRollYearSegment {
  final int year;
  final List<LabourRollMonthSegment> months;

  const LabourRollYearSegment({required this.year, required this.months});
}

/// Represents all labour roll entries recorded on a single calendar day.
class LabourRollDayGroup {
  final DateTime date;
  final String dayKey;
  final List<Map<String, dynamic>> entries;

  const LabourRollDayGroup({
    required this.date,
    required this.dayKey,
    required this.entries,
  });
}

/// Pure helpers for parsing labour roll entry dates, sorting across days, and
/// building year -> month -> day segments starting from December 1, 2026.
class LabourRollCalendarHelper {
  LabourRollCalendarHelper._();

  /// Canonical start date for the segmented monthly/daily roll archive.
  static final DateTime startDate = DateTime(2026, 12, 1);

  static final DateFormat _isoFormat = DateFormat('yyyy-MM-dd');
  static final DateFormat _legacyDayFormat = DateFormat('EEE, dd MMM yyyy');

  /// Normalizes a [DateTime] to midnight local time (year, month, day).
  static DateTime dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

  /// Formats a date into the canonical `yyyy-MM-dd` bucket key.
  static String dayKey(DateTime dt) => _isoFormat.format(dateOnly(dt));

  /// Parses the calendar date of a stored labour roll entry.
  /// Checks `dateIso`, then legacy `day` (`EEE, dd MMM yyyy`), then `createdAt`.
  static DateTime? parseEntryDate(Map<String, dynamic> entry) {
    final dateIso = entry['dateIso']?.toString().trim();
    if (dateIso != null && dateIso.isNotEmpty) {
      final parsed = DateTime.tryParse(dateIso);
      if (parsed != null) return dateOnly(parsed);
    }

    final dayStr = entry['day']?.toString().trim();
    if (dayStr != null && dayStr.isNotEmpty) {
      try {
        return dateOnly(_legacyDayFormat.parseStrict(dayStr));
      } catch (_) {
        final fallback = DateTime.tryParse(dayStr);
        if (fallback != null) return dateOnly(fallback);
      }
    }

    final createdAt = entry['createdAt']?.toString().trim();
    if (createdAt != null && createdAt.isNotEmpty) {
      final parsed = DateTime.tryParse(createdAt);
      if (parsed != null) return dateOnly(parsed);
    }

    return null;
  }

  /// Returns a new list of labour roll entries sorted chronologically by their
  /// attendance date (and `createdAt` tie-breaker).
  static List<Map<String, dynamic>> sortEntriesByDate(
    List<Map<String, dynamic>> entries, {
    LabourRollSortOrder order = LabourRollSortOrder.newestFirst,
  }) {
    final sorted = List<Map<String, dynamic>>.from(entries);
    sorted.sort((a, b) {
      final da = parseEntryDate(a) ?? DateTime(1970);
      final db = parseEntryDate(b) ?? DateTime(1970);
      final cmp = da.compareTo(db);
      if (cmp != 0) {
        return order == LabourRollSortOrder.newestFirst ? -cmp : cmp;
      }
      final ca =
          DateTime.tryParse(a['createdAt']?.toString() ?? '') ?? DateTime(1970);
      final cb =
          DateTime.tryParse(b['createdAt']?.toString() ?? '') ?? DateTime(1970);
      final createdCmp = ca.compareTo(cb);
      return order == LabourRollSortOrder.newestFirst
          ? -createdCmp
          : createdCmp;
    });
    return sorted;
  }

  /// Groups stored labour roll entries by their canonical `yyyy-MM-dd` key.
  static Map<String, List<Map<String, dynamic>>> groupEntriesByDay(
    List<Map<String, dynamic>> entries, {
    LabourRollSortOrder order = LabourRollSortOrder.newestFirst,
  }) {
    final grouped = <String, List<Map<String, dynamic>>>{};
    for (final entry in sortEntriesByDate(entries, order: order)) {
      final parsed = parseEntryDate(entry);
      if (parsed == null) continue;
      final key = dayKey(parsed);
      grouped.putIfAbsent(key, () => <Map<String, dynamic>>[]).add(entry);
    }
    return grouped;
  }

  /// Returns all days that have recorded entries, sorted by date according to
  /// [order].
  static List<LabourRollDayGroup> sortedDayGroups(
    List<Map<String, dynamic>> entries, {
    LabourRollSortOrder order = LabourRollSortOrder.newestFirst,
  }) {
    final grouped = groupEntriesByDay(entries, order: order);
    final groups = <LabourRollDayGroup>[];
    for (final kv in grouped.entries) {
      final parsed = DateTime.tryParse(kv.key);
      if (parsed == null) continue;
      groups.add(
        LabourRollDayGroup(
          date: dateOnly(parsed),
          dayKey: kv.key,
          entries: kv.value,
        ),
      );
    }
    groups.sort((a, b) {
      final cmp = a.date.compareTo(b.date);
      return order == LabourRollSortOrder.newestFirst ? -cmp : cmp;
    });
    return groups;
  }

  /// Generates year-segmented months starting strictly from December 2026
  /// up through [endYear] (inclusive, covering Jan..Dec for years > 2026).
  static List<LabourRollYearSegment> buildYearSegments({
    required DateTime referenceDate,
    int? maxYearOverride,
    Iterable<DateTime> entryDates = const [],
    LabourRollSortOrder order = LabourRollSortOrder.oldestFirst,
  }) {
    var endYear = referenceDate.year >= startDate.year
        ? referenceDate.year + 1
        : startDate.year + 1;

    for (final dt in entryDates) {
      if (dt.year > endYear) {
        endYear = dt.year;
      }
    }
    if (maxYearOverride != null && maxYearOverride > endYear) {
      endYear = maxYearOverride;
    }

    final segments = <LabourRollYearSegment>[];
    for (var year = startDate.year; year <= endYear; year++) {
      final firstMonth = year == startDate.year ? startDate.month : 1;
      var months = <LabourRollMonthSegment>[
        for (var month = firstMonth; month <= 12; month++)
          LabourRollMonthSegment(year: year, month: month),
      ];
      if (order == LabourRollSortOrder.newestFirst) {
        months = months.reversed.toList();
      }
      segments.add(LabourRollYearSegment(year: year, months: months));
    }
    if (order == LabourRollSortOrder.newestFirst) {
      return segments.reversed.toList();
    }
    return segments;
  }
}

/// Clean, compact interactive viewer for the Labour Roll.
///
/// Uses a balanced 3-segment header (`Day` | `By Date` | `Archive`), a slim
/// single-row contextual toolbar, and constrained desktop geometry.
class LabourRollViewerSheet extends StatefulWidget {
  final DateTime? nowOverride;

  const LabourRollViewerSheet({super.key, this.nowOverride});

  static void show(BuildContext context, {DateTime? nowOverride}) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 680),
      backgroundColor: isDark ? AppColors.darkCard : AppColors.lightCard,
      shape: AppSizes.sheetShape,
      builder: (_) => LabourRollViewerSheet(nowOverride: nowOverride),
    );
  }

  @override
  State<LabourRollViewerSheet> createState() => _LabourRollViewerSheetState();
}

class _LabourRollViewerSheetState extends State<LabourRollViewerSheet> {
  late DateTime _today;
  late DateTime _selectedDay;
  late List<Map<String, dynamic>> _allEntries;

  _LabourRollViewMode _viewMode = _LabourRollViewMode.dayDetail;
  LabourRollSortOrder _sortOrder = LabourRollSortOrder.newestFirst;
  bool _onlyLoggedDays = false;
  int? _extraEndYear;
  final Set<String> _expandedMonths = <String>{};

  @override
  void initState() {
    super.initState();
    _today = LabourRollCalendarHelper.dateOnly(
      widget.nowOverride ?? DateTime.now(),
    );
    _selectedDay = _today;
    _allEntries = StorageService.getLabourRoll();
    StorageService.cloudSyncNotifier.addListener(_reloadEntries);
    MobileActionSheets.attendanceCountNotifier.addListener(_reloadEntries);
  }

  @override
  void dispose() {
    StorageService.cloudSyncNotifier.removeListener(_reloadEntries);
    MobileActionSheets.attendanceCountNotifier.removeListener(_reloadEntries);
    super.dispose();
  }

  String _monthKey(int year, int month) =>
      '$year-${month.toString().padLeft(2, '0')}';

  void _reloadEntries() {
    if (!mounted) return;
    setState(() {
      _allEntries = StorageService.getLabourRoll();
    });
  }

  Future<void> _deleteEntry(Map<String, dynamic> target) async {
    final targetId = target['id'];
    final removedIndex = targetId != null
        ? _allEntries.indexWhere((e) => e['id'] == targetId)
        : _allEntries.indexOf(target);
    if (removedIndex == -1) return;
    final snapshot = Map<String, dynamic>.from(target);

    setState(() {
      _allEntries.removeAt(removedIndex);
    });
    await StorageService.saveLabourRoll(_allEntries);
    MobileActionSheets.attendanceCountNotifier.value = _allEntries.length;
    if (!mounted) return;
    AppNotification.showUndo(
      context,
      message: 'Removed ${snapshot['personName'] ?? 'entry'} from labour roll.',
      onUndo: () {
        final restored = StorageService.getLabourRoll();
        final alreadyPresent =
            targetId != null && restored.any((e) => e['id'] == targetId);
        if (!alreadyPresent) {
          final insertIdx = removedIndex.clamp(0, restored.length);
          restored.insert(insertIdx, snapshot);
        }
        if (mounted) {
          setState(() {
            _allEntries = restored;
          });
        }
        StorageService.saveLabourRoll(restored);
        MobileActionSheets.attendanceCountNotifier.value = restored.length;
      },
    );
  }

  void _selectDay(DateTime day) {
    final normalized = LabourRollCalendarHelper.dateOnly(day);
    setState(() {
      _selectedDay = normalized;
      _viewMode = _LabourRollViewMode.dayDetail;
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDay,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null) {
      _selectDay(picked);
    }
  }

  void _toggleSortOrder() {
    setState(() {
      _sortOrder = _sortOrder == LabourRollSortOrder.newestFirst
          ? LabourRollSortOrder.oldestFirst
          : LabourRollSortOrder.newestFirst;
    });
  }

  void _openAttendanceForSelectedDay() {
    LabourAttendanceSheet.show(
      context,
      initialDay: _selectedDay,
      onUpdated: _reloadEntries,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final media = MediaQuery.of(context);
    final grouped = LabourRollCalendarHelper.groupEntriesByDay(
      _allEntries,
      order: _sortOrder,
    );
    final dayGroups = LabourRollCalendarHelper.sortedDayGroups(
      _allEntries,
      order: _sortOrder,
    );
    final selectedKey = LabourRollCalendarHelper.dayKey(_selectedDay);
    final dayEntries = grouped[selectedKey] ?? const <Map<String, dynamic>>[];
    final isToday = selectedKey == LabourRollCalendarHelper.dayKey(_today);

    final parsedDates = _allEntries
        .map(LabourRollCalendarHelper.parseEntryDate)
        .whereType<DateTime>()
        .toList();
    final ascendingSegments = LabourRollCalendarHelper.buildYearSegments(
      referenceDate: _today,
      maxYearOverride: _extraEndYear,
      entryDates: parsedDates,
      order: LabourRollSortOrder.oldestFirst,
    );
    final orderedTimelineSegments = LabourRollCalendarHelper.buildYearSegments(
      referenceDate: _today,
      maxYearOverride: _extraEndYear,
      entryDates: parsedDates,
      order: _sortOrder,
    );

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: (media.size.height * 0.82).clamp(420.0, 740.0),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Clean Single-Row Header
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Labour Roll',
                      style: AppTypography.titleLarge(isDark),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if ((() {
                    final auth = Provider.of<AuthProvider?>(
                      context,
                      listen: true,
                    );
                    return auth == null
                        ? true
                        : AppPermissions.canLogMusterRoll(
                            auth.currentRole,
                            user: auth.currentUser,
                          );
                  })()) ...[
                    ElevatedButton.icon(
                      key: const Key('labour_roll_log_attendance_btn'),
                      style: AppSizes.compactElevatedStyle(
                        backgroundColor: AppColors.brandPeach,
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                      ),
                      onPressed: _openAttendanceForSelectedDay,
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Log'),
                    ),
                    const SizedBox(width: 6),
                  ],
                  IconButton(
                    key: const Key('labour_roll_viewer_close_btn'),
                    icon: const Icon(Icons.close_rounded, size: 22),
                    constraints: AppSizes.iconButtonConstraints,
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // 2. Balanced 3-Column Segmented Switcher (zero wrapping)
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.darkBackground
                      : AppColors.lightBackground,
                  borderRadius: BorderRadius.circular(8.0),
                  border: Border.all(
                    color:
                        (isDark ? AppColors.darkBorder : AppColors.lightBorder)
                            .withValues(alpha: 0.75),
                    width: AppSizes.borderWidth,
                  ),
                ),
                child: Row(
                  children: [
                    _buildSegmentTab(
                      key: const Key('labour_roll_day_tab_btn'),
                      label: 'Day',
                      icon: Icons.today_rounded,
                      selected: _viewMode == _LabourRollViewMode.dayDetail,
                      isDark: isDark,
                      onTap: () => setState(
                        () => _viewMode = _LabourRollViewMode.dayDetail,
                      ),
                    ),
                    _buildSegmentTab(
                      key: const Key('labour_roll_all_dates_btn'),
                      label: 'By Date',
                      icon: Icons.swap_vert_rounded,
                      selected: _viewMode == _LabourRollViewMode.allByDate,
                      isDark: isDark,
                      onTap: () => setState(
                        () => _viewMode = _LabourRollViewMode.allByDate,
                      ),
                    ),
                    _buildSegmentTab(
                      key: const Key('labour_roll_browse_timeline_btn'),
                      label: 'Archive',
                      icon: Icons.calendar_month_rounded,
                      selected: _viewMode == _LabourRollViewMode.monthsTimeline,
                      isDark: isDark,
                      onTap: () => setState(
                        () => _viewMode = _LabourRollViewMode.monthsTimeline,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              // 3. Slim Contextual Sub-Bar (single aligned row)
              _buildSubToolbar(
                isDark: isDark,
                isToday: isToday,
                dayEntriesCount: dayEntries.length,
                totalDaysCount: dayGroups.length,
              ),
              const SizedBox(height: 10),

              // 4. Main Content Body
              Expanded(
                child: switch (_viewMode) {
                  _LabourRollViewMode.dayDetail => _buildDayDetailView(
                    isDark: isDark,
                    dayEntries: dayEntries,
                  ),
                  _LabourRollViewMode.allByDate => _buildAllByDateView(
                    isDark: isDark,
                    dayGroups: dayGroups,
                  ),
                  _LabourRollViewMode.monthsTimeline => _buildTimelineBrowser(
                    isDark: isDark,
                    yearSegments: orderedTimelineSegments,
                    maxYear: ascendingSegments.last.year,
                    grouped: grouped,
                  ),
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSegmentTab({
    required Key key,
    required String label,
    required IconData icon,
    required bool selected,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        key: key,
        borderRadius: AppSizes.borderRadiusMd,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          height: AppSizes.segmentedTabHeight,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: selected ? AppColors.brandPeach : Colors.transparent,
            borderRadius: AppSizes.borderRadiusMd,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected
                    ? Colors.black
                    : (isDark
                          ? AppColors.textLightSecondary
                          : AppColors.textDarkSecondary),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                    color: selected
                        ? Colors.black
                        : (isDark
                              ? AppColors.textLightSecondary
                              : AppColors.textDarkSecondary),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSubToolbar({
    required bool isDark,
    required bool isToday,
    required int dayEntriesCount,
    required int totalDaysCount,
  }) {
    final borderColor = (isDark ? AppColors.darkBorder : AppColors.lightBorder)
        .withValues(alpha: 0.75);

    if (_viewMode == _LabourRollViewMode.dayDetail) {
      final dayLabel = DateFormat('EEE, dd MMM yyyy').format(_selectedDay);
      return Container(
        height: AppSizes.controlBoxHeight,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          color: isDark
              ? AppColors.darkCardElevated
              : AppColors.lightBackground,
          borderRadius: AppSizes.borderRadiusMd,
          border: Border.all(color: borderColor, width: AppSizes.borderWidth),
        ),
        child: Row(
          children: [
            IconButton(
              key: const Key('labour_roll_prev_day_btn'),
              icon: const Icon(Icons.chevron_left_rounded, size: 22),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
              tooltip: 'Previous Day',
              onPressed: () {
                setState(() {
                  _selectedDay = _selectedDay.subtract(const Duration(days: 1));
                });
              },
            ),
            Expanded(
              child: InkWell(
                key: const Key('labour_roll_pick_date_btn'),
                borderRadius: BorderRadius.circular(5.0),
                onTap: _pickDate,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (isToday) ...[
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.brandPeach,
                            borderRadius: BorderRadius.circular(4.0),
                          ),
                          child: const Text(
                            'TODAY',
                            style: TextStyle(
                              color: Colors.black,
                              fontSize: 9.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      Flexible(
                        child: Text(
                          dayLabel,
                          key: const Key('labour_roll_selected_day_label'),
                          style: AppTypography.titleMedium(isDark)
                              .copyWith(fontSize: 13.5),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '($dayEntriesCount)',
                        style: AppTypography.bodySmall(isDark)
                            .copyWith(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (!isToday)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: InkWell(
                  key: const Key('labour_roll_jump_today_btn'),
                  borderRadius: AppSizes.borderRadiusMd,
                  onTap: () => _selectDay(_today),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.brandPeach.withValues(alpha: 0.16),
                      borderRadius: AppSizes.borderRadiusMd,
                      border: Border.all(
                        color: AppColors.brandPeach.withValues(alpha: 0.45),
                        width: 0.8,
                      ),
                    ),
                    child: Text(
                      'Today',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: isDark
                            ? AppColors.brandPeach
                            : AppColors.brandPeachDark,
                      ),
                    ),
                  ),
                ),
              ),
            IconButton(
              key: const Key('labour_roll_next_day_btn'),
              icon: const Icon(Icons.chevron_right_rounded, size: 22),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
              tooltip: 'Next Day',
              onPressed: () {
                setState(() {
                  _selectedDay = _selectedDay.add(const Duration(days: 1));
                });
              },
            ),
          ],
        ),
      );
    }

    final sortLabel = _sortOrder == LabourRollSortOrder.newestFirst
        ? 'Date: Newest First'
        : 'Date: Oldest First';

    return SizedBox(
      height: 40,
      child: Row(
        children: [
          if (_viewMode == _LabourRollViewMode.monthsTimeline)
            InkWell(
              key: const Key('labour_roll_only_logged_chip'),
              borderRadius: AppSizes.borderRadiusMd,
              onTap: () => setState(() => _onlyLoggedDays = !_onlyLoggedDays),
              child: Container(
                height: 38,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: _onlyLoggedDays
                      ? AppColors.brandPeach.withValues(alpha: 0.18)
                      : Colors.transparent,
                  borderRadius: AppSizes.borderRadiusMd,
                  border: Border.all(
                    color: _onlyLoggedDays ? AppColors.brandPeach : borderColor,
                    width: AppSizes.borderWidth,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _onlyLoggedDays
                          ? Icons.check_box_rounded
                          : Icons.check_box_outline_blank_rounded,
                      size: 16,
                      color: _onlyLoggedDays
                          ? AppColors.brandPeach
                          : (isDark
                                ? AppColors.textLightMuted
                                : AppColors.textDarkMuted),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Logged only',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: isDark
                            ? AppColors.textLightPrimary
                            : AppColors.textDarkPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            Expanded(
              child: Text(
                '${_allEntries.length} entries · $totalDaysCount day${totalDaysCount == 1 ? '' : 's'}',
                style: AppTypography.bodySmall(isDark),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          if (_viewMode == _LabourRollViewMode.monthsTimeline) const Spacer(),
          InkWell(
            key: const Key('labour_roll_sort_toggle_btn'),
            borderRadius: AppSizes.borderRadiusMd,
            onTap: _toggleSortOrder,
            child: Container(
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                borderRadius: AppSizes.borderRadiusMd,
                border: Border.all(
                  color: borderColor,
                  width: AppSizes.borderWidth,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _sortOrder == LabourRollSortOrder.newestFirst
                        ? Icons.arrow_downward_rounded
                        : Icons.arrow_upward_rounded,
                    size: 15,
                    color: AppColors.brandPeach,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    sortLabel,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: isDark
                          ? AppColors.textLightPrimary
                          : AppColors.textDarkPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          InkWell(
            key: const Key('labour_roll_jump_today_btn'),
            borderRadius: AppSizes.borderRadiusMd,
            onTap: () => _selectDay(_today),
            child: Container(
              height: 38,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 13),
              decoration: BoxDecoration(
                color: AppColors.brandPeach.withValues(alpha: 0.14),
                borderRadius: AppSizes.borderRadiusMd,
                border: Border.all(
                  color: AppColors.brandPeach.withValues(alpha: 0.55),
                  width: AppSizes.borderWidth,
                ),
              ),
              child: Text(
                'Today',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: isDark
                      ? AppColors.brandPeach
                      : AppColors.brandPeachDark,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDayDetailView({
    required bool isDark,
    required List<Map<String, dynamic>> dayEntries,
  }) {
    if (dayEntries.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.groups_outlined,
              size: 30,
              color: isDark
                  ? AppColors.textLightMuted
                  : AppColors.textDarkMuted,
            ),
            const SizedBox(height: 8),
            Text(
              'No attendance for this day',
              style: AppTypography.bodyMedium(isDark),
            ),
          ],
        ),
      );
    }

    return Container(
      decoration: AppSizes.cardDecoration(
        isDark,
        color: isDark ? AppColors.darkBackground : AppColors.lightBackground,
      ),
      child: ListView.separated(
        key: const Key('labour_roll_day_entries_list'),
        padding: EdgeInsets.zero,
        itemCount: dayEntries.length,
        separatorBuilder: (_, _) => Divider(
          height: 1,
          color: (isDark ? AppColors.darkBorder : AppColors.lightBorder)
              .withValues(alpha: 0.55),
        ),
        itemBuilder: (_, idx) => _buildWorkerRow(dayEntries[idx], isDark),
      ),
    );
  }

  Widget _buildAllByDateView({
    required bool isDark,
    required List<LabourRollDayGroup> dayGroups,
  }) {
    if (dayGroups.isEmpty) {
      return Center(
        child: Text(
          'No attendance records yet',
          style: AppTypography.bodyMedium(isDark),
        ),
      );
    }

    final todayKey = LabourRollCalendarHelper.dayKey(_today);

    return ListView.separated(
      key: const Key('labour_roll_all_dates_list'),
      itemCount: dayGroups.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, idx) {
        final group = dayGroups[idx];
        final isTodayGroup = group.dayKey == todayKey;
        final dateHeader = DateFormat('EEE, dd MMM yyyy').format(group.date);

        return Container(
          key: Key('labour_roll_date_group_${group.dayKey}'),
          decoration: AppSizes.cardDecoration(
            isDark,
            color: isDark
                ? AppColors.darkBackground
                : AppColors.lightBackground,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InkWell(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(AppSizes.radiusMd),
                ),
                onTap: () => _selectDay(group.date),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppColors.darkCardElevated
                        : AppColors.lightCard,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(AppSizes.radiusMd),
                    ),
                  ),
                  child: Row(
                    children: [
                      Text(
                        dateHeader,
                        style: AppTypography.titleMedium(isDark)
                            .copyWith(fontSize: 12.5),
                      ),
                      if (isTodayGroup) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.brandPeach,
                            borderRadius: BorderRadius.circular(3.0),
                          ),
                          child: const Text(
                            'TODAY',
                            style: TextStyle(
                              color: Colors.black,
                              fontSize: 8.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                      const Spacer(),
                      Text(
                        '${group.entries.length}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: isDark
                              ? AppColors.brandPeach
                              : AppColors.brandPeachDark,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              for (var i = 0; i < group.entries.length; i++) ...[
                Divider(
                  height: 1,
                  color: (isDark ? AppColors.darkBorder : AppColors.lightBorder)
                      .withValues(alpha: 0.5),
                ),
                _buildWorkerRow(group.entries[i], isDark),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildWorkerRow(Map<String, dynamic> item, bool isDark) {
    final name = (item['personName'] ?? 'Worker').toString();
    final initial = name.trim().isNotEmpty ? name.trim()[0].toUpperCase() : 'W';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.brandPeach.withValues(alpha: 0.16),
              borderRadius: AppSizes.borderRadiusMd,
            ),
            child: Text(
              initial,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: isDark ? AppColors.brandPeach : AppColors.brandPeachDark,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: isDark
                        ? AppColors.textLightPrimary
                        : AppColors.textDarkPrimary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  'By ${item['takenBy'] ?? 'Supervisor'}',
                  style: AppTypography.bodySmall(isDark).copyWith(fontSize: 11),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: isDark ? AppColors.darkCardElevated : AppColors.lightCard,
              borderRadius: AppSizes.borderRadiusSm,
              border: Border.all(
                color: (isDark ? AppColors.darkBorder : AppColors.lightBorder)
                    .withValues(alpha: 0.65),
                width: 0.8,
              ),
            ),
            child: Text(
              '${item['timeIn'] ?? '--'} – ${item['timeOut'] ?? '--'}',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: isDark
                    ? AppColors.textLightSecondary
                    : AppColors.textDarkSecondary,
              ),
            ),
          ),
          if ((() {
            final auth = Provider.of<AuthProvider?>(context, listen: false);
            return auth == null
                ? true
                : AppPermissions.canLogMusterRoll(
                    auth.currentRole,
                    user: auth.currentUser,
                  );
          })()) ...[
            const SizedBox(width: 4),
            SizedBox(
              width: 38,
              height: 38,
              child: IconButton(
                padding: EdgeInsets.zero,
                icon: const Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: AppColors.error,
                ),
                tooltip: 'Remove',
                onPressed: () => _deleteEntry(item),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTimelineBrowser({
    required bool isDark,
    required List<LabourRollYearSegment> yearSegments,
    required int maxYear,
    required Map<String, List<Map<String, dynamic>>> grouped,
  }) {
    final selectedKey = LabourRollCalendarHelper.dayKey(_selectedDay);
    final todayKey = LabourRollCalendarHelper.dayKey(_today);

    return ListView(
      key: const Key('labour_roll_timeline_list'),
      children: [
        for (final yearSeg in yearSegments) ...[
          _buildYearHeader(
            isDark: isDark,
            yearSegment: yearSeg,
            grouped: grouped,
          ),
          const SizedBox(height: 6),
          Container(
            decoration: AppSizes.cardDecoration(
              isDark,
              color: isDark
                  ? AppColors.darkBackground
                  : AppColors.lightBackground,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < yearSeg.months.length; i++) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      color:
                          (isDark
                                  ? AppColors.darkBorder
                                  : AppColors.lightBorder)
                              .withValues(alpha: 0.55),
                    ),
                  _buildMonthRow(
                    isDark: isDark,
                    monthSegment: yearSeg.months[i],
                    grouped: grouped,
                    selectedKey: selectedKey,
                    todayKey: todayKey,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
        OutlinedButton.icon(
          key: const Key('labour_roll_add_year_btn'),
          style: OutlinedButton.styleFrom(
            foregroundColor: isDark
                ? AppColors.textLightPrimary
                : AppColors.textDarkPrimary,
            minimumSize: const Size.fromHeight(AppSizes.compactButtonHeight),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            side: BorderSide(
              color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
              width: 0.9,
            ),
            shape: const RoundedRectangleBorder(
              borderRadius: AppSizes.borderRadiusMd,
            ),
          ),
          onPressed: () {
            setState(() {
              _extraEndYear = maxYear + 1;
            });
          },
          icon: const Icon(Icons.add_rounded, size: 17),
          label: Text(
            'Add ${maxYear + 1}',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }

  Widget _buildYearHeader({
    required bool isDark,
    required LabourRollYearSegment yearSegment,
    required Map<String, List<Map<String, dynamic>>> grouped,
  }) {
    var yearEntryCount = 0;
    for (final m in yearSegment.months) {
      for (final d in m.days) {
        yearEntryCount +=
            grouped[LabourRollCalendarHelper.dayKey(d)]?.length ?? 0;
      }
    }

    return Padding(
      key: Key('labour_roll_year_${yearSegment.year}'),
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Row(
        children: [
          Text(
            '${yearSegment.year}',
            style: AppTypography.titleMedium(isDark).copyWith(
              fontWeight: FontWeight.w800,
              color: isDark ? AppColors.brandPeach : AppColors.brandPeachDark,
            ),
          ),
          const Spacer(),
          Text(
            '$yearEntryCount entr${yearEntryCount == 1 ? 'y' : 'ies'}',
            style: AppTypography.bodySmall(isDark),
          ),
        ],
      ),
    );
  }

  Widget _buildMonthRow({
    required bool isDark,
    required LabourRollMonthSegment monthSegment,
    required Map<String, List<Map<String, dynamic>>> grouped,
    required String selectedKey,
    required String todayKey,
  }) {
    final mKey = _monthKey(monthSegment.year, monthSegment.month);
    final isExpanded = _expandedMonths.contains(mKey);
    var allDays = monthSegment.days;
    if (_sortOrder == LabourRollSortOrder.newestFirst) {
      allDays = allDays.reversed.toList();
    }

    var monthRecords = 0;
    var loggedDaysCount = 0;
    for (final d in allDays) {
      final count = grouped[LabourRollCalendarHelper.dayKey(d)]?.length ?? 0;
      if (count > 0) {
        monthRecords += count;
        loggedDaysCount++;
      }
    }

    final visibleDays = _onlyLoggedDays
        ? allDays
              .where(
                (d) =>
                    (grouped[LabourRollCalendarHelper.dayKey(d)]?.length ?? 0) >
                    0,
              )
              .toList()
        : allDays;

    return Column(
      key: Key('labour_roll_month_$mKey'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          key: Key('labour_roll_month_toggle_$mKey'),
          onTap: () {
            setState(() {
              if (isExpanded) {
                _expandedMonths.remove(mKey);
              } else {
                _expandedMonths.add(mKey);
              }
            });
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(
                  isExpanded
                      ? Icons.keyboard_arrow_down_rounded
                      : Icons.keyboard_arrow_right_rounded,
                  size: 18,
                  color: AppColors.brandPeach,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    DateFormat('MMMM').format(monthSegment.firstDay),
                    style: AppTypography.titleMedium(isDark)
                        .copyWith(fontSize: 13),
                  ),
                ),
                if (loggedDaysCount > 0)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Text(
                      '$loggedDaysCount d',
                      style: AppTypography.bodySmall(isDark)
                          .copyWith(fontSize: 11),
                    ),
                  ),
                Container(
                  constraints: const BoxConstraints(minWidth: 26),
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: monthRecords > 0
                        ? AppColors.brandPeach.withValues(alpha: 0.18)
                        : (isDark
                                  ? AppColors.darkBorder
                                  : AppColors.lightBorder)
                              .withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(4.0),
                  ),
                  child: Text(
                    '$monthRecords',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: monthRecords > 0
                          ? (isDark
                                ? AppColors.brandPeach
                                : AppColors.brandPeachDark)
                          : (isDark
                                ? AppColors.textLightMuted
                                : AppColors.textDarkMuted),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (isExpanded)
          Container(
            color: isDark
                ? AppColors.darkCardElevated.withValues(alpha: 0.5)
                : AppColors.lightCard,
            child: visibleDays.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    child: Text(
                      'No entries logged',
                      style: AppTypography.bodySmall(isDark),
                    ),
                  )
                : ListView.separated(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: visibleDays.length,
                    separatorBuilder: (_, _) => Divider(
                      height: 1,
                      indent: 16,
                      endIndent: 12,
                      color:
                          (isDark
                                  ? AppColors.darkBorder
                                  : AppColors.lightBorder)
                              .withValues(alpha: 0.3),
                    ),
                    itemBuilder: (_, dayIdx) {
                      final day = visibleDays[dayIdx];
                      final dKey = LabourRollCalendarHelper.dayKey(day);
                      final count = grouped[dKey]?.length ?? 0;
                      final isSelected = dKey == selectedKey;
                      final isTodayRow = dKey == todayKey;

                      return InkWell(
                        key: Key('labour_roll_day_$dKey'),
                        onTap: () => _selectDay(day),
                        child: Container(
                          color: isSelected
                              ? AppColors.brandPeach.withValues(alpha: 0.12)
                              : Colors.transparent,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 7,
                          ),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 32,
                                child: Text(
                                  DateFormat('EEE').format(day),
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: isDark
                                        ? AppColors.textLightMuted
                                        : AppColors.textDarkMuted,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Row(
                                  children: [
                                    Text(
                                      DateFormat('dd MMM').format(day),
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: count > 0 || isSelected
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        color: isDark
                                            ? AppColors.textLightPrimary
                                            : AppColors.textDarkPrimary,
                                      ),
                                    ),
                                    if (isTodayRow) ...[
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 4,
                                          vertical: 1,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppColors.brandPeach,
                                          borderRadius: BorderRadius.circular(
                                            3.0,
                                          ),
                                        ),
                                        child: const Text(
                                          'TODAY',
                                          style: TextStyle(
                                            color: Colors.black,
                                            fontSize: 8,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              Text(
                                '$count',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: count > 0
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: count > 0
                                      ? (isDark
                                            ? AppColors.brandPeach
                                            : AppColors.brandPeachDark)
                                      : (isDark
                                            ? AppColors.textLightMuted
                                            : AppColors.textDarkMuted),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                Icons.chevron_right_rounded,
                                size: 15,
                                color: isDark
                                    ? AppColors.textLightMuted
                                    : AppColors.textDarkMuted,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
      ],
    );
  }
}
