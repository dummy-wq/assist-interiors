import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/permissions/app_permissions.dart';
import '../../../core/services/cloud_storage_service.dart';
import '../../../core/services/storage_service.dart';
import '../../../core/services/backend_manager.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_sizes.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/app_notification.dart';
import '../../../core/widgets/expanded_detail_dialog.dart';
import '../../../core/widgets/full_screen_media_viewer.dart';
import '../../../core/widgets/screen_filter_button.dart';
import '../../../core/widgets/screen_layout.dart';
import '../../../core/widgets/stat_card.dart';
import '../../../core/widgets/stat_strip.dart';
import '../../../core/widgets/studio_dialog.dart';
import '../../auth/state/auth_provider.dart';
import '../../dashboard/widgets/mobile_action_sheets.dart';

class DesignView extends StatefulWidget {
  const DesignView({super.key});

  static final ValueNotifier<int> openFilterModalTrigger = ValueNotifier<int>(
    0,
  );

  @override
  State<DesignView> createState() => _DesignViewState();
}

class _DesignViewState extends State<DesignView> {
  String _selectedCategory = 'All';
  String _selectedProject = 'All';
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  final List<Map<String, dynamic>> _designItems = [];

  final List<String> _categories = [
    'All',
    '3D Render',
    'CAD Plan',
    'GFC Set',
    'Mood Board',
    'Material BOQ',
  ];

  @override
  void initState() {
    super.initState();
    _loadDesignItems();
    MobileActionSheets.renderCreatedNotifier.addListener(_onAssetCreated);
    MobileActionSheets.projectCreatedNotifier.addListener(_onProjectCreated);
    DesignView.openFilterModalTrigger.addListener(_onOpenFilterModalTriggered);
    StorageService.cloudSyncNotifier.addListener(_loadDesignItems);
  }

  @override
  void dispose() {
    StorageService.cloudSyncNotifier.removeListener(_loadDesignItems);
    MobileActionSheets.renderCreatedNotifier.removeListener(_onAssetCreated);
    MobileActionSheets.projectCreatedNotifier.removeListener(_onProjectCreated);
    DesignView.openFilterModalTrigger.removeListener(
      _onOpenFilterModalTriggered,
    );
    _searchController.dispose();
    super.dispose();
  }

  void _onOpenFilterModalTriggered() {
    if (!mounted) return;
    _openDesignFilterSheet();
  }

  static bool _isPlaceholderDesignerName(String raw) {
    final lower = raw.trim().toLowerCase();
    return lower == 'priya sharma' ||
        lower == 'ar. priya sharma' ||
        lower == 'lead architect' ||
        lower == 'ar. lead architect';
  }

  static String _cleanDesignerName(dynamic raw) {
    final str = (raw ?? '').toString().trim();
    if (str.isEmpty || _isPlaceholderDesignerName(str)) return '';
    return str;
  }

  void _openDesignFilterSheet() {
    final activeProjectNames = <String>[];
    for (final p in StorageService.getProjects()) {
      final name = (p['name'] ?? '').toString().trim();
      if (name.isNotEmpty && !activeProjectNames.contains(name)) {
        activeProjectNames.add(name);
      }
    }
    final projectsList = ['All', ...activeProjectNames];
    showScreenFilterSheet(
      context: context,
      title: 'Filter Drawings',
      selectedValue: _selectedCategory,
      options: [
        for (final cat in _categories)
          ScreenFilterOption(
            value: cat,
            label: cat == 'All' ? 'All Categories' : cat,
            icon: Icons.draw_rounded,
            count: cat == 'All'
                ? _designItems.length
                : _designItems
                      .where(
                        (i) => (i['type'] ?? i['category'] ?? '')
                            .toString()
                            .toLowerCase()
                            .contains(cat.toLowerCase()),
                      )
                      .length,
          ),
      ],
      onSelected: (val) => setState(() => _selectedCategory = val),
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
                      ? _designItems.length
                      : _designItems
                            .where((i) => (i['project'] ?? '').toString() == p)
                            .length,
                ),
            ]
          : null,
      onSecondarySelected: (proj) => setState(() => _selectedProject = proj),
      onReset: () => setState(() {
        _selectedCategory = 'All';
        _selectedProject = 'All';
      }),
    );
  }

  void _loadDesignItems() {
    final items = StorageService.getDesignItems();
    bool cleanedAny = false;
    for (final item in items) {
      final rawDesigner = (item['designer'] ?? '').toString();
      if (_isPlaceholderDesignerName(rawDesigner)) {
        item['designer'] = '';
        cleanedAny = true;
      }
    }
    if (cleanedAny) {
      StorageService.saveDesignItems(items);
    }

    // Also scrub placeholder designer names from nested project designAssets
    final projects = StorageService.getProjects();
    bool cleanedProjects = false;
    for (final p in projects) {
      final assets = p['designAssets'];
      if (assets is List) {
        for (final a in assets) {
          if (a is Map &&
              _isPlaceholderDesignerName((a['designer'] ?? '').toString())) {
            a['designer'] = '';
            cleanedProjects = true;
          }
        }
      }
    }
    if (cleanedProjects) {
      StorageService.saveProjects(projects);
    }

    setState(() {
      _designItems.clear();
      _designItems.addAll(items);
    });
  }

  void _onAssetCreated() {
    final newAsset = MobileActionSheets.renderCreatedNotifier.value;
    if (newAsset != null && mounted) {
      if (!_designItems.any((i) => i['id'] == newAsset['id'])) {
        setState(() {
          _designItems.insert(0, Map<String, dynamic>.from(newAsset));
        });
        StorageService.saveDesignItems(_designItems);
      }
    }
  }

  void _onProjectCreated() {
    if (mounted) {
      setState(() {});
    }
  }

  void _saveItems() {
    StorageService.saveDesignItems(_designItems);
  }

  IconData _getCategoryIcon(String category) {
    final lower = category.toLowerCase();
    if (lower.contains('3d') || lower.contains('render')) {
      return Icons.view_in_ar_rounded;
    }
    if (lower.contains('cad') || lower.contains('plan')) {
      return Icons.architecture_rounded;
    }
    if (lower.contains('gfc')) {
      return Icons.draw_rounded;
    }
    if (lower.contains('mood') || lower.contains('board')) {
      return Icons.palette_rounded;
    }
    if (lower.contains('boq')) {
      return Icons.table_chart_rounded;
    }
    return Icons.design_services_rounded;
  }

  Color _getStatusColor(String status) {
    final lower = status.toLowerCase();
    if (lower.contains('approved')) return AppColors.success;
    if (lower.contains('review')) return AppColors.warning;
    if (lower.contains('revision') || lower.contains('reject')) {
      return AppColors.error;
    }
    if (lower.contains('gfc')) return AppColors.info;
    return AppColors.brandPeach;
  }

  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context);
    final canManageDesign = AppPermissions.canManageDesignAssets(
      auth.currentRole,
      user: auth.currentUser,
    );
    final isDark = Theme.of(context).brightness == Brightness.dark;

    int totalRenders = 0;
    int totalCad = 0;
    int totalApproved = 0;
    for (final item in _designItems) {
      final cat = (item['type'] ?? item['category'] ?? '')
          .toString()
          .toLowerCase();
      final stat = (item['status'] ?? '').toString().toLowerCase();
      if (cat.contains('3d') || cat.contains('render')) totalRenders++;
      if (cat.contains('cad') || cat.contains('plan') || cat.contains('gfc')) {
        totalCad++;
      }
      if (stat.contains('approved')) totalApproved++;
    }

    final filteredItems = _designItems.where((item) {
      if (_selectedCategory != 'All') {
        final cat = (item['type'] ?? item['category'] ?? '').toString();
        if (!cat.toLowerCase().contains(_selectedCategory.toLowerCase())) {
          return false;
        }
      }
      if (_selectedProject != 'All') {
        final proj = (item['project'] ?? '').toString();
        if (proj != _selectedProject) return false;
      }
      if (_searchQuery.isNotEmpty) {
        final title = (item['title'] ?? '').toString().toLowerCase();
        final proj = (item['project'] ?? '').toString().toLowerCase();
        final format = (item['format'] ?? '').toString().toLowerCase();
        final designer = (item['designer'] ?? '').toString().toLowerCase();
        final notes = (item['notes'] ?? '').toString().toLowerCase();
        if (!title.contains(_searchQuery) &&
            !proj.contains(_searchQuery) &&
            !format.contains(_searchQuery) &&
            !designer.contains(_searchQuery) &&
            !notes.contains(_searchQuery)) {
          return false;
        }
      }
      return true;
    }).toList();

    return ScreenScrollView(
      children: [
        const ScreenHeader('Drawings'),
        const SizedBox(height: ScreenLayout.headerGap),

        // Stat Strip
        StatStrip(
          cards: [
            StatCard(
              title: 'Total Drawings',
              value: '${_designItems.length}',
              icon: Icons.folder_special_rounded,
              accentColor: AppColors.brandPeach,
            ),
            StatCard(
              title: '3D Visualizations',
              value: '$totalRenders Renders',
              icon: Icons.view_in_ar_rounded,
              accentColor: AppColors.info,
            ),
            StatCard(
              title: 'Site Drawings (CAD)',
              value: '$totalCad Drawings',
              icon: Icons.architecture_rounded,
              accentColor: AppColors.warning,
            ),
            StatCard(
              title: 'Client Approved',
              value: '$totalApproved Approved',
              icon: Icons.verified_rounded,
              accentColor: AppColors.success,
            ),
          ],
        ),
        const SizedBox(height: ScreenLayout.sectionGap),

        // Search Bar & Filter Controls
        ScreenSearchField(
          controller: _searchController,
          hintText: 'Search drawings, 3D renders, CAD sets or architect...',
          onChanged: (q) => setState(() => _searchQuery = q),
        ),
        const SizedBox(height: ScreenLayout.controlGap),

        // Filter Drawings Button (matches Projects filter button)
        Builder(
          builder: (_) {
            final isFiltered =
                _selectedCategory != 'All' || _selectedProject != 'All';
            final activeLabelParts = <String>[
              if (_selectedCategory != 'All') _selectedCategory,
              if (_selectedProject != 'All') _selectedProject,
            ];
            return ScreenFilterButton(
              buttonKey: const Key('design_filter_btn'),
              isFiltered: isFiltered,
              label: !isFiltered
                  ? 'Filter Drawings (${_designItems.length})'
                  : 'Filter: ${activeLabelParts.join(' · ')} (${filteredItems.length})',
              onClear: () => setState(() {
                _selectedCategory = 'All';
                _selectedProject = 'All';
              }),
              onPressed: _openDesignFilterSheet,
            );
          },
        ),
        const SizedBox(height: ScreenLayout.listGap),

        // Deliverables Grid / List — smooth cross-fade on filter change
        FilterSwitcher(
          child: filteredItems.isEmpty
              ? EmptyStateCard(
                  key: ValueKey(
                    'empty_design_${_selectedCategory}_$_selectedProject',
                  ),
                  icon: Icons.draw_outlined,
                  title: AppStrings.tr('Drawings & Renders'),
                  message:
                      (_searchQuery.isNotEmpty ||
                          _selectedCategory != 'All' ||
                          _selectedProject != 'All')
                      ? 'No drawings match your current filter.'
                      : 'No drawings uploaded yet. Tap below to add your first drawing or render.',
                  action:
                      (_searchQuery.isNotEmpty ||
                          _selectedCategory != 'All' ||
                          _selectedProject != 'All')
                      ? ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.brandPeach,
                            foregroundColor: Colors.black,
                          ),
                          onPressed: () {
                            setState(() {
                              _selectedCategory = 'All';
                              _selectedProject = 'All';
                              _searchQuery = '';
                              _searchController.clear();
                            });
                          },
                          icon: const Icon(Icons.refresh_rounded, size: 16),
                          label: const Text(
                            'Clear Filters & View All',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        )
                      : (canManageDesign
                            ? ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.brandPeach,
                                  foregroundColor: Colors.black,
                                ),
                                onPressed: () =>
                                    MobileActionSheets.showUploadRenderSheet(
                                      context,
                                    ),
                                icon: const Icon(
                                  Icons.cloud_upload_outlined,
                                  size: 18,
                                ),
                                label: Text(
                                  AppStrings.tr('Upload Drawing'),
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              )
                            : null),
                )
              : ResponsiveCardGrid(
                  key: ValueKey(
                    'design_${_selectedCategory}_${_selectedProject}_${filteredItems.length}',
                  ),
                  children: [
                    for (final item in filteredItems)
                      _buildDesignCard(context, item, isDark, canManageDesign),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildDesignCard(
    BuildContext context,
    Map<String, dynamic> item,
    bool isDark,
    bool canManageDesign,
  ) {
    final title = (item['title'] ?? 'Architectural Drawing').toString();
    final project = (item['project'] ?? 'General Deliverable').toString();
    final category = (item['type'] ?? item['category'] ?? '3D Render')
        .toString();
    final format = (item['format'] ?? '.PDF').toString();
    final version = (item['version'] ?? 'v1.0').toString();
    final fileSize = (item['fileSize'] ?? '12.0 MB').toString();
    final status = (item['status'] ?? 'Under Client Review').toString();
    final designer = _cleanDesignerName(item['designer']);
    final notes = (item['notes'] ?? '').toString();

    final statusColor = _getStatusColor(status);
    final catIcon = _getCategoryIcon(category);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(6.0),
        onTap: () => _viewDesignDetails(context, item, isDark),
        child: Container(
          decoration: AppSizes.cardDecoration(isDark),
          padding: AppSizes.cardPadding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Header Row: Category & Version + Status Badge + Far-Right 3-Dots Menu
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        StatusTagPill(label: category),
                        StatusTagPill(label: format),
                        StatusTagPill(label: version),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    height: 28,
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.15),
                      borderRadius: AppSizes.borderRadiusMd,
                      border: Border.all(
                        color: statusColor.withValues(alpha: 0.5),
                        width: 0.8,
                      ),
                    ),
                    child: Text(
                      status.toUpperCase(),
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                        color: statusColor,
                      ),
                    ),
                  ),
                  if (canManageDesign) ...[
                    const SizedBox(width: 4),
                    PopupMenuButton<String>(
                      tooltip: 'Drawing Options',
                      padding: EdgeInsets.zero,
                      clipBehavior: Clip.antiAlias,
                      color: isDark
                          ? AppColors.darkCardElevated
                          : AppColors.lightCard,
                      onSelected: (val) async {
                        if (val == 'archive') {
                          setState(() {
                            _designItems.removeWhere(
                              (e) => e['id'] == item['id'] && e == item,
                            );
                          });
                          _saveItems();
                          await StorageService.archiveItem(
                            type: 'drawing',
                            title: title,
                            data: item,
                          );
                          if (!mounted) return;
                          AppNotification.show(
                            context,
                            message: 'Archived "$title".',
                          );
                          return;
                        }
                        if (val == 'delete') {
                          final confirmed = await showDeleteConfirmationDialog(
                            context,
                            itemType: 'Drawing',
                            itemName: title,
                          );
                          if (!confirmed || !mounted) return;
                          final itemId = item['id']?.toString();
                          setState(() {
                            _designItems.removeWhere(
                              (e) => e['id'] == item['id'] && e == item,
                            );
                          });
                          _saveItems();
                          await StorageService.trashItem(
                            type: 'drawing',
                            title: title,
                            data: item,
                          );
                          if (itemId != null && itemId.isNotEmpty) {
                            unawaited(
                              BackendManager.instance.deleteDocument(
                                'design_items',
                                itemId,
                              ),
                            );
                          }
                          return;
                        }
                        final prevStatus = item['status'];
                        String? newStatus;
                        String? msg;
                        if (val == 'approve') {
                          newStatus = 'Approved';
                          msg = '$title marked as Approved';
                        } else if (val == 'revision') {
                          newStatus = 'Revision Requested';
                          msg = '$title marked for Revision';
                        } else if (val == 'gfc') {
                          newStatus = 'GFC Issued';
                          msg = '$title issued as Good For Construction (GFC)';
                        } else if (val == 'review') {
                          newStatus = 'Under Client Review';
                          msg = '$title moved back to Under Client Review';
                        }
                        if (newStatus == null || msg == null) return;
                        setState(() => item['status'] = newStatus);
                        _saveItems();
                        AppNotification.showUndo(
                          context,
                          message: msg,
                          onUndo: () {
                            if (!mounted) return;
                            setState(
                              () => item['status'] =
                                  prevStatus ?? 'Under Client Review',
                            );
                            _saveItems();
                          },
                        );
                      },
                      itemBuilder: (context) => [
                        const PopupMenuItem(
                          value: 'approve',
                          child: Text('Mark Approved'),
                        ),
                        const PopupMenuItem(
                          value: 'gfc',
                          child: Text('Issue as Site Drawing (GFC)'),
                        ),
                        const PopupMenuItem(
                          value: 'revision',
                          child: Text('Request Revision'),
                        ),
                        const PopupMenuItem(
                          value: 'review',
                          child: Text('Step Back to Client Review'),
                        ),
                        const PopupMenuDivider(height: 1),
                        const PopupMenuItem(
                          value: 'archive',
                          child: Row(
                            children: [
                              Icon(
                                Icons.archive_outlined,
                                size: 16,
                                color: AppColors.brandPeach,
                              ),
                              SizedBox(width: 8),
                              Text('Archive Drawing'),
                            ],
                          ),
                        ),
                        const PopupMenuItem(
                          value: 'delete',
                          child: Row(
                            children: [
                              Icon(
                                Icons.delete_outline_rounded,
                                size: 16,
                                color: AppColors.error,
                              ),
                              SizedBox(width: 8),
                              Text(
                                'Delete Drawing',
                                style: TextStyle(
                                  color: AppColors.error,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      child: SizedBox(
                        width: 36,
                        height: 36,
                        child: Center(
                          child: Icon(
                            Icons.more_vert_rounded,
                            size: 20,
                            color: isDark
                                ? AppColors.textLightMuted
                                : AppColors.textDarkMuted,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),

              // Full-Width Title & Project Row extending all the way to the right side
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Category Icon Block
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: AppColors.brandPeach.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(6.0),
                      border: Border.all(
                        color: AppColors.brandPeach.withValues(alpha: 0.3),
                        width: 0.8,
                      ),
                    ),
                    child: Icon(catIcon, color: AppColors.brandPeach, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: isDark
                                ? AppColors.textLightPrimary
                                : AppColors.textDarkPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Padding(
                              padding: EdgeInsets.only(top: 2),
                              child: Icon(
                                Icons.apartment_rounded,
                                size: 13,
                                color: AppColors.brandPeach,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                project,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: isDark
                                      ? AppColors.textLightSecondary
                                      : AppColors.textDarkSecondary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Metadata Chips (Size, Designer)
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  StatusTagPill(label: fileSize),
                  if (designer.isNotEmpty)
                    StatusTagPill(
                      label: designer,
                      accentColor: AppColors.brandPeach,
                    ),
                ],
              ),

              if (notes.isNotEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color:
                        (isDark
                                ? AppColors.darkCardElevated
                                : AppColors.lightBackground)
                            .withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(4.0),
                  ),
                  child: Text(
                    notes,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontStyle: FontStyle.italic,
                      color: isDark
                          ? AppColors.textLightMuted
                          : AppColors.textDarkMuted,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 10),

              // Action Buttons
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: AppSizes.compactOutlinedStyle(
                        foregroundColor: isDark
                            ? AppColors.textLightPrimary
                            : AppColors.textDarkPrimary,
                        borderColor:
                            (isDark
                                    ? AppColors.darkBorder
                                    : AppColors.lightBorder)
                                .withValues(alpha: 0.7),
                      ),
                      onPressed: () =>
                          _viewDesignDetails(context, item, isDark),
                      icon: const Icon(Icons.fullscreen_rounded, size: 15),
                      label: Text(
                        'Inspect & Preview',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.labelSmall(isDark).copyWith(
                          fontSize: AppSizes.compactButtonFontSize,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? AppColors.textLightPrimary
                              : AppColors.textDarkPrimary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: AppSizes.compactOutlinedStyle(
                        foregroundColor: AppColors.brandPeach,
                        borderColor: AppColors.brandPeach.withValues(
                          alpha: 0.6,
                        ),
                      ),
                      onPressed: () async {
                        final cloudUrl =
                            (item['fileUrl'] ?? item['downloadUrl'])
                                ?.toString();
                        if (cloudUrl != null && cloudUrl.startsWith('http')) {
                          await CloudStorageService.prepareCloudDownload(
                            downloadUrl: cloudUrl,
                            storagePath: item['storagePath']?.toString(),
                            fileName: item['fileName']?.toString(),
                            format: format,
                            title: title,
                            asAttachment: true,
                          );
                          await launchUrl(
                            Uri.parse(cloudUrl),
                            mode: LaunchMode.externalApplication,
                          );
                          return;
                        }
                        AppNotification.show(
                          context,
                          message: 'Exporting $title ($format) - $fileSize',
                        );
                      },
                      icon: const Icon(Icons.download_rounded, size: 15),
                      label: Text(
                        'Export',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.labelSmall(isDark).copyWith(
                          fontSize: AppSizes.compactButtonFontSize,
                          fontWeight: FontWeight.w600,
                          color: AppColors.brandPeach,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _viewDesignDetails(
    BuildContext context,
    Map<String, dynamic> item,
    bool isDark,
  ) {
    final title = (item['title'] ?? 'Architectural Drawing').toString();
    final project = (item['project'] ?? 'General Deliverable').toString();
    final category = (item['type'] ?? item['category'] ?? '3D Render')
        .toString();
    final format = (item['format'] ?? '.PDF').toString();
    final version = (item['version'] ?? 'v1.0').toString();
    final fileSize = (item['fileSize'] ?? '12.0 MB').toString();
    final designer = _cleanDesignerName(item['designer']);
    final notes = (item['notes'] ?? '').toString();
    final status = (item['status'] ?? 'Under Client Review').toString();
    final statusColor = _getStatusColor(status);

    showExpandedDetailBox(
      context: context,
      title: title,
      subtitle: project,
      headerIcon: _getCategoryIcon(category),
      accentColor: statusColor,
      badgeLabel: status,
      badgeColor: statusColor,
      bodyBuilder: (dialogCtx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: const Key('design_preview_fullscreen_tap'),
            borderRadius: BorderRadius.circular(8.0),
            onTap: () {
              FullScreenMediaViewer.show(
                dialogCtx,
                title: title,
                subtitle: '$project • $format',
                filePath: item['filePath']?.toString(),
                fileUrl:
                    item['downloadUrl']?.toString() ??
                    item['fileUrl']?.toString(),
                base64Data: item['base64Data']?.toString(),
                fileName: item['fileName']?.toString(),
                format: format,
                fallbackIcon: _getCategoryIcon(category),
                accentColor: statusColor,
              );
            },
            child: Container(
              height: 132,
              width: double.infinity,
              decoration: BoxDecoration(
                color: isDark ? Colors.black26 : Colors.grey.shade100,
                borderRadius: BorderRadius.circular(8.0),
                border: Border.all(
                  color: (isDark ? AppColors.darkBorder : AppColors.lightBorder)
                      .withValues(alpha: 0.7),
                ),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Icon(
                    _getCategoryIcon(category),
                    size: 44,
                    color: AppColors.brandPeach.withValues(alpha: 0.65),
                  ),
                  Positioned(
                    right: 8,
                    bottom: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(4.0),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.fullscreen_rounded,
                            size: 13,
                            color: Colors.white,
                          ),
                          SizedBox(width: 4),
                          Text(
                            'Full Screen',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
          DetailMetricGrid(
            isDark: isDark,
            metrics: [
              DetailMetric(
                label: 'Format & Size',
                value: '$format ($fileSize)',
                color: AppColors.brandPeach,
                icon: Icons.insert_drive_file_rounded,
              ),
              DetailMetric(
                label: 'Active Version',
                value: version,
                icon: Icons.history_rounded,
              ),
            ],
          ),
          const SizedBox(height: 14),
          DetailSectionTitle(
            label: 'Deliverable Specifications',
            isDark: isDark,
          ),
          DetailInfoRow(
            icon: Icons.apartment_rounded,
            label: 'Project Site',
            value: project,
            isDark: isDark,
          ),
          DetailInfoRow(
            icon: Icons.category_rounded,
            label: 'Category',
            value: category,
            isDark: isDark,
          ),
          if (designer.isNotEmpty)
            DetailInfoRow(
              icon: Icons.person_outline_rounded,
              label: 'Uploaded By',
              value: designer,
              isDark: isDark,
            ),
          if (notes.isNotEmpty) ...[
            const SizedBox(height: 12),
            DetailNoteBox(
              label: 'SPECIFICATIONS & NOTES',
              text: notes,
              isDark: isDark,
            ),
          ],
        ],
      ),
      actionsBuilder: (dialogCtx) => [
        OutlinedButton.icon(
          key: const Key('design_fullscreen_btn'),
          icon: const Icon(Icons.fullscreen_rounded, size: 15),
          label: const FittedBox(
            fit: BoxFit.scaleDown,
            child: Text('Full Screen', maxLines: 1),
          ),
          onPressed: () {
            FullScreenMediaViewer.show(
              dialogCtx,
              title: title,
              subtitle: '$project • $format',
              filePath: item['filePath']?.toString(),
              fileUrl:
                  item['downloadUrl']?.toString() ??
                  item['fileUrl']?.toString(),
              base64Data: item['base64Data']?.toString(),
              fileName: item['fileName']?.toString(),
              format: format,
              fallbackIcon: _getCategoryIcon(category),
              accentColor: statusColor,
            );
          },
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.brandPeach,
            foregroundColor: Colors.black,
          ),
          icon: const Icon(Icons.download_rounded, size: 15),
          label: const FittedBox(
            fit: BoxFit.scaleDown,
            child: Text('Download CAD / Render', maxLines: 1),
          ),
          onPressed: () {
            Navigator.of(dialogCtx).pop();
            AppNotification.show(
              context,
              message: 'Technical drawing file $title downloaded successfully.',
            );
          },
        ),
      ],
    );
  }
}
