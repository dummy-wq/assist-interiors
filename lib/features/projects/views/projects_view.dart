import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/permissions/app_permissions.dart';
import '../../../core/utils/app_notification.dart';
import '../../../core/utils/currency_utils.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_sizes.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/cloud_network_image.dart';
import '../../../core/widgets/expanded_detail_dialog.dart';
import '../../../core/widgets/stat_card.dart';
import '../../../core/widgets/stat_strip.dart';
import '../../../core/widgets/screen_layout.dart';
import '../../../core/widgets/studio_dialog.dart';
import '../../../core/widgets/instant_press_feedback.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/services/cloud_storage_service.dart';
import '../../../core/services/storage_service.dart';
import '../../../core/services/backend_manager.dart';
import '../../../core/models/project_model.dart';
import '../widgets/snappy_reorderable_stages_list.dart';
import '../sheets/edit_project_sheet.dart';
import '../sheets/take_site_photo_sheet.dart';
import '../dialogs/project_photo_viewer_dialog.dart';
import '../dialogs/design_asset_viewer_dialog.dart';
import '../dialogs/project_timeline_sheet_dialog.dart';
import '../../auth/models/user_model.dart';
import '../../auth/state/auth_provider.dart';
import '../../dashboard/widgets/mobile_action_sheets.dart';

class ProjectsView extends StatefulWidget {
  const ProjectsView({super.key});

  @override
  State<ProjectsView> createState() => _ProjectsViewState();
}

class _ProjectsViewState extends State<ProjectsView> {
  String _selectedStatus = 'All';
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  final Map<int, TextEditingController> _newStageControllers = {};

  final List<Map<String, dynamic>> _projects = <Map<String, dynamic>>[];
  final Set<String> _expandedProjects = <String>{};
  final Map<String, String> _selectedProjectTabs = <String, String>{};

  List<String> _visibleTabsForProject(UserRole role, AppUser? user) {
    late List<String> tabs;
    switch (role) {
      case UserRole.supervisor:
      case UserRole.siteEngineer:
        tabs = ['progress', 'photos', 'files'];
      case UserRole.designer:
        tabs = ['progress', 'files', 'photos'];
      case UserRole.accounts:
        tabs = ['billing', 'progress', 'files'];
      case UserRole.sales:
        tabs = ['progress', 'files', 'photos'];
      case UserRole.projectManager:
        tabs = ['progress', 'photos', 'files'];
      case UserRole.proprietor:
        tabs = ['progress', 'photos', 'files', 'billing'];
    }
    if (!tabs.contains('photos') &&
        AppPermissions.canAddProjectPhotos(role, user: user)) {
      tabs.add('photos');
    }
    if (!tabs.contains('billing') &&
        AppPermissions.canViewFinancials(role, user: user)) {
      tabs.add('billing');
    }
    if (!AppPermissions.canViewFinancials(role, user: user)) {
      tabs.remove('billing');
    }
    return tabs;
  }

  String _projectTabLabel(String tabKey) {
    switch (tabKey) {
      case 'photos':
        return AppStrings.tr('Photos');
      case 'files':
        return AppStrings.tr('Files');
      case 'billing':
        return AppStrings.tr('Billing');
      case 'progress':
      default:
        return AppStrings.tr('Progress');
    }
  }

  IconData _projectTabIcon(String tabKey) {
    switch (tabKey) {
      case 'photos':
        return Icons.photo_camera_outlined;
      case 'files':
        return Icons.folder_copy_outlined;
      case 'billing':
        return Icons.receipt_long_outlined;
      case 'progress':
      default:
        return Icons.checklist_rounded;
    }
  }

  @override
  void initState() {
    super.initState();
    _projects.addAll(StorageService.getProjects());
    _selectedStatus = 'All';
    MobileActionSheets.projectFilterNotifier.value = 'All';
    MobileActionSheets.projectCreatedNotifier.addListener(_onProjectCreated);
    MobileActionSheets.projectUpdatedNotifier.addListener(_onProjectUpdated);
    MobileActionSheets.renderCreatedNotifier.addListener(_onProjectUpdated);
    MobileActionSheets.projectFilterNotifier.addListener(_onFilterChanged);
    MobileActionSheets.invoiceCreatedNotifier.addListener(_onInvoiceChanged);
    MobileActionSheets.invoiceUpdatedNotifier.addListener(_onInvoiceChanged);
    StorageService.cloudSyncNotifier.addListener(_onProjectUpdated);
  }

  @override
  void dispose() {
    StorageService.cloudSyncNotifier.removeListener(_onProjectUpdated);
    MobileActionSheets.projectCreatedNotifier.removeListener(_onProjectCreated);
    MobileActionSheets.projectUpdatedNotifier.removeListener(_onProjectUpdated);
    MobileActionSheets.renderCreatedNotifier.removeListener(_onProjectUpdated);
    MobileActionSheets.projectFilterNotifier.removeListener(_onFilterChanged);
    MobileActionSheets.invoiceCreatedNotifier.removeListener(_onInvoiceChanged);
    MobileActionSheets.invoiceUpdatedNotifier.removeListener(_onInvoiceChanged);
    _searchController.dispose();
    for (final controller in _newStageControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _onInvoiceChanged() {
    if (mounted) setState(() {});
  }

  void _onFilterChanged() {
    if (mounted) {
      setState(() {
        _selectedStatus = MobileActionSheets.projectFilterNotifier.value;
      });
    }
  }

  void _onProjectCreated() {
    final proj = MobileActionSheets.projectCreatedNotifier.value;
    if (proj != null && mounted) {
      if (!_projects.contains(proj)) {
        setState(() {
          _projects.add(proj);
        });
        StorageService.saveProjects(_projects);
        BackendManager.instance.createProject(ProjectModel.fromMap(proj));
      }
    }
  }

  void _onProjectUpdated() {
    if (mounted) {
      setState(() {
        _projects.clear();
        _projects.addAll(StorageService.getProjects());
      });
    }
  }

  TextEditingController _getController(int projectIndex) {
    return _newStageControllers.putIfAbsent(
      projectIndex,
      TextEditingController.new,
    );
  }

  void _persistAndNotifyProject(int projectIndex) {
    if (projectIndex >= 0 && projectIndex < _projects.length) {
      StorageService.syncProjectProgressAndStatus(_projects[projectIndex]);
    }
    StorageService.saveProjects(_projects);
    if (projectIndex >= 0 && projectIndex < _projects.length) {
      final updated = Map<String, dynamic>.from(_projects[projectIndex]);
      MobileActionSheets.projectUpdatedNotifier.value = updated;
      BackendManager.instance.updateProject(ProjectModel.fromMap(updated));
    }
  }

  void _toggleStage(int projectIndex, int stageIndex) {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (!AppPermissions.canToggleOrReorderStages(
      auth.currentRole,
      user: auth.currentUser,
    )) {
      AppNotification.show(
        context,
        message: 'Stage updates restricted: Only Site Supervisors, Designers, and Project Managers can update stages.',
      );
      return;
    }
    setState(() {
      _projects[projectIndex].remove('manualStatus');
      final stages =
          _projects[projectIndex]['stages'] as List<Map<String, dynamic>>;
      stages[stageIndex]['isDone'] = !(stages[stageIndex]['isDone'] as bool);
      StorageService.syncProjectProgressAndStatus(_projects[projectIndex]);
    });
    _persistAndNotifyProject(projectIndex);
  }

  void _reorderStage(int projectIndex, int oldIndex, int newIndex) {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (!AppPermissions.canToggleOrReorderStages(
      auth.currentRole,
      user: auth.currentUser,
    )) {
      AppNotification.show(
        context,
        message: 'Stage reordering restricted: Only operations leads can change stage sequence.',
      );
      return;
    }
    setState(() {
      final stages =
          _projects[projectIndex]['stages'] as List<Map<String, dynamic>>;
      final item = stages.removeAt(oldIndex);
      stages.insert(newIndex, item);
      StorageService.syncProjectProgressAndStatus(_projects[projectIndex]);
    });
    _persistAndNotifyProject(projectIndex);
  }

  void _addNewStage(int projectIndex) {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (!AppPermissions.canToggleOrReorderStages(
      auth.currentRole,
      user: auth.currentUser,
    )) {
      AppNotification.show(
        context,
        message: 'Stage creation restricted: Only operations leads can define new stages.',
      );
      return;
    }
    final controller = _getController(projectIndex);
    final title = controller.text.trim();
    if (title.isEmpty) return;

    setState(() {
      _projects[projectIndex].remove('manualStatus');
      final stages =
          _projects[projectIndex]['stages'] as List<Map<String, dynamic>>;
      stages.add({
        'id': 'stage_${DateTime.now().millisecondsSinceEpoch}',
        'title': title,
        'isDone': false,
      });
      StorageService.syncProjectProgressAndStatus(_projects[projectIndex]);
      controller.clear();
    });
    _persistAndNotifyProject(projectIndex);
  }

  void _removeStage(int projectIndex, int stageIndex) {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (!AppPermissions.canToggleOrReorderStages(
      auth.currentRole,
      user: auth.currentUser,
    )) {
      AppNotification.show(
        context,
        message: 'Stage removal restricted to project management leads.',
      );
      return;
    }
    final projectKey =
        _projects[projectIndex]['id'] ?? _projects[projectIndex]['name'];
    final previousManualStatus = _projects[projectIndex]['manualStatus'];
    Map<String, dynamic>? removedStage;

    setState(() {
      _projects[projectIndex].remove('manualStatus');
      final stages =
          _projects[projectIndex]['stages'] as List<Map<String, dynamic>>;
      if (stageIndex >= 0 && stageIndex < stages.length) {
        removedStage = Map<String, dynamic>.from(stages.removeAt(stageIndex));
      }
      StorageService.syncProjectProgressAndStatus(_projects[projectIndex]);
    });
    _persistAndNotifyProject(projectIndex);

    if (removedStage == null) return;
    final stageToRestore = removedStage!;
    final stageTitle = (stageToRestore['title'] ?? 'Stage').toString();

    AppNotification.showUndo(
      context,
      message: 'Removed stage "$stageTitle".',
      onUndo: () {
        if (!mounted) return;
        final pIdx = _projects.indexWhere(
          (pr) => (pr['id'] ?? pr['name']) == projectKey,
        );
        if (pIdx == -1) return;
        setState(() {
          final stages =
              _projects[pIdx]['stages'] as List<Map<String, dynamic>>;
          final insertIdx = stageIndex.clamp(0, stages.length);
          stages.insert(insertIdx, stageToRestore);
          if (previousManualStatus != null) {
            _projects[pIdx]['manualStatus'] = previousManualStatus;
          }
          StorageService.syncProjectProgressAndStatus(_projects[pIdx]);
        });
        _persistAndNotifyProject(pIdx);
      },
    );
  }

  void _takeSitePhoto(int projectIndex) {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (!AppPermissions.canAddProjectPhotos(
      auth.currentRole,
      user: auth.currentUser,
    )) {
      AppNotification.show(
        context,
        message: 'Photo upload restricted: Only Site Supervisors, Designers, and Project Managers can capture site photos.',
      );
      return;
    }
    TakeSitePhotoSheet.show(
      context,
      project: _projects[projectIndex],
      onPhotoAdded: (photo) {
        setState(() {
          final photosRaw = (_projects[projectIndex]['photos'] as List?) ?? [];
          final list = photosRaw
              .map((p) => Map<String, dynamic>.from(p as Map))
              .toList();
          list.insert(0, photo);
          _projects[projectIndex]['photos'] = list;
        });
        StorageService.saveProjects(_projects);
        AppNotification.show(
          context,
          message:
              'Site inspection photo added to ${_projects[projectIndex]['name']}',
        );
      },
    );
  }

  void _deleteSitePhoto(int projectIndex, int photoIndex) {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (!AppPermissions.canAddProjectPhotos(
      auth.currentRole,
      user: auth.currentUser,
    )) {
      AppNotification.show(
        context,
        message: 'Photo deletion restricted: Only operations leads can remove site photos.',
      );
      return;
    }
    Map<String, dynamic>? removedPhoto;
    Map<String, dynamic>? removedSitePhoto;
    int? removedSitePhotoIndex;
    final projectKey =
        _projects[projectIndex]['id'] ?? _projects[projectIndex]['name'];

    setState(() {
      final photosRaw = (_projects[projectIndex]['photos'] as List?) ?? [];
      final list = photosRaw
          .map((p) => Map<String, dynamic>.from(p as Map))
          .toList();
      if (photoIndex >= 0 && photoIndex < list.length) {
        removedPhoto = list.removeAt(photoIndex);
      }
      _projects[projectIndex]['photos'] = list;

      if (removedPhoto != null &&
          _projects[projectIndex]['sitePhotos'] is List) {
        final removedId = removedPhoto!['id'];
        final removedUrl =
            removedPhoto!['downloadUrl'] ?? removedPhoto!['imageUrl'];
        final siteList = List<Map<String, dynamic>>.from(
          (_projects[projectIndex]['sitePhotos'] as List).whereType<Map>().map(
            Map<String, dynamic>.from,
          ),
        );
        final sIdx = siteList.indexWhere(
          (sp) =>
              (removedId != null && sp['id'] == removedId) ||
              (removedUrl != null &&
                  (sp['downloadUrl'] == removedUrl ||
                      sp['imageUrl'] == removedUrl)),
        );
        if (sIdx != -1) {
          removedSitePhotoIndex = sIdx;
          removedSitePhoto = siteList.removeAt(sIdx);
        }
        _projects[projectIndex]['sitePhotos'] = siteList;
      }
    });

    StorageService.saveProjects(_projects);
    if (removedPhoto == null) return;

    final photoToDelete = removedPhoto!;
    final sitePhotoToRestore = removedSitePhoto;
    final restoreSiteIdx = removedSitePhotoIndex;

    AppNotification.showUndo(
      context,
      message: AppStrings.tr('Photo removed'),
      onUndo: () {
        if (!mounted) return;
        final pIdx = _projects.indexWhere(
          (pr) => (pr['id'] ?? pr['name']) == projectKey,
        );
        if (pIdx == -1) return;
        setState(() {
          final curPhotos = ((_projects[pIdx]['photos'] as List?) ?? [])
              .map((p) => Map<String, dynamic>.from(p as Map))
              .toList();
          final insertIdx = photoIndex.clamp(0, curPhotos.length);
          curPhotos.insert(insertIdx, photoToDelete);
          _projects[pIdx]['photos'] = curPhotos;

          if (sitePhotoToRestore != null &&
              _projects[pIdx]['sitePhotos'] is List) {
            final curSite = (_projects[pIdx]['sitePhotos'] as List)
                .whereType<Map>()
                .map(Map<String, dynamic>.from)
                .toList();
            final sInsert = (restoreSiteIdx ?? curSite.length).clamp(
              0,
              curSite.length,
            );
            curSite.insert(sInsert, sitePhotoToRestore);
            _projects[pIdx]['sitePhotos'] = curSite;
          }
        });
        StorageService.saveProjects(_projects);
      },
      onCommit: () {
        final storagePath = photoToDelete['storagePath']?.toString();
        final downloadUrl =
            (photoToDelete['downloadUrl'] ?? photoToDelete['imageUrl'])
                ?.toString();
        CloudStorageService.deleteFile(
          storagePath: storagePath,
          downloadUrl: downloadUrl,
        );

        if (!kIsWeb) {
          for (final key in const ['localPath', 'imageUrl', 'path']) {
            final p = photoToDelete[key]?.toString().trim() ?? '';
            if (p.isNotEmpty &&
                !p.startsWith('http://') &&
                !p.startsWith('https://') &&
                !p.startsWith('assets/')) {
              try {
                final f = File(p);
                if (f.existsSync()) {
                  f.deleteSync();
                }
              } catch (_) {}
            }
          }
        }
      },
    );
  }

  void _openUploadDesignAsset(int projectIndex, {String? initialType}) {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (!AppPermissions.canManageDesignAssets(
      auth.currentRole,
      user: auth.currentUser,
    )) {
      AppNotification.show(
        context,
        message: 'Upload restricted: Only Designers, Project Managers, and Proprietors can upload CAD drawings or 3D renders.',
      );
      return;
    }
    final projectName =
        _projects[projectIndex]['name'] as String? ?? 'Active Site';
    UploadRenderSheet.show(
      context,
      preselectedProject: projectName,
      initialType: initialType,
      onUploaded: (newAsset) {
        setState(() {
          final assetsRaw =
              (_projects[projectIndex]['designAssets'] as List?) ?? [];
          final list = assetsRaw
              .map((a) => Map<String, dynamic>.from(a as Map))
              .toList();
          if (!list.any((a) => a['id'] == newAsset['id'])) {
            list.insert(0, newAsset);
          }
          _projects[projectIndex]['designAssets'] = list;
        });
        StorageService.saveProjects(_projects);
        AppNotification.show(
          context,
          message:
              'Design deliverable published to ${_projects[projectIndex]['name']}',
        );
      },
    );
  }

  /// Merges embedded `p['designAssets']` with any project-linked files
  /// stored in `StorageService.getDesignItems()` (e.g. synced from Firestore
  /// `design_items` or uploaded via Drawings & Renders).
  List<Map<String, dynamic>> _mergedDesignAssetsForProject(
    Map<String, dynamic> p,
  ) {
    final projId = (p['id'] ?? '').toString().trim();
    final projName = (p['name'] ?? '').toString().trim().toLowerCase();

    final embedded = ((p['designAssets'] as List?) ?? [])
        .whereType<Map>()
        .map(Map<String, dynamic>.from)
        .toList();

    final globalItems = StorageService.getDesignItems().where((item) {
      final itemProjId = (item['projectId'] ?? '').toString().trim();
      final itemProjName = (item['project'] ?? '')
          .toString()
          .trim()
          .toLowerCase();
      if (projId.isNotEmpty && itemProjId.isNotEmpty && itemProjId == projId) {
        return true;
      }
      if (projName.isNotEmpty && itemProjName == projName) {
        return true;
      }
      return false;
    }).toList();

    final byId = <String, Map<String, dynamic>>{};
    final ordered = <Map<String, dynamic>>[];

    void addOrMerge(Map<String, dynamic> item) {
      final id = (item['id'] ?? '').toString();
      if (id.isEmpty) {
        ordered.add(item);
        return;
      }
      final existing = byId[id];
      if (existing == null) {
        final copy = Map<String, dynamic>.from(item);
        byId[id] = copy;
        ordered.add(copy);
      } else {
        for (final k in const ['downloadUrl', 'fileUrl', 'storagePath']) {
          final v = item[k]?.toString() ?? '';
          if (v.isNotEmpty && (existing[k]?.toString() ?? '').isEmpty) {
            existing[k] = v;
          }
        }
      }
    }

    for (final a in embedded) {
      addOrMerge(a);
    }
    for (final g in globalItems) {
      addOrMerge(g);
    }
    return ordered;
  }

  void _deleteDesignAsset(
    int projectIndex,
    int assetIndex, {
    Map<String, dynamic>? asset,
  }) {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (!AppPermissions.canManageDesignAssets(
      auth.currentRole,
      user: auth.currentUser,
    )) {
      AppNotification.show(
        context,
        message: 'Deletion restricted: Only authorized design leads can remove design assets.',
      );
      return;
    }
    Map<String, dynamic>? removedAsset;
    final projectKey =
        _projects[projectIndex]['id'] ?? _projects[projectIndex]['name'];
    final targetId = asset?['id']?.toString();
    setState(() {
      final assetsRaw =
          (_projects[projectIndex]['designAssets'] as List?) ?? [];
      final list = assetsRaw
          .map((a) => Map<String, dynamic>.from(a as Map))
          .toList();
      if (targetId != null && targetId.isNotEmpty) {
        final foundIdx = list.indexWhere(
          (a) => a['id']?.toString() == targetId,
        );
        if (foundIdx != -1) {
          removedAsset = list.removeAt(foundIdx);
        } else {
          removedAsset = Map<String, dynamic>.from(asset!);
        }
      } else if (assetIndex >= 0 && assetIndex < list.length) {
        removedAsset = list.removeAt(assetIndex);
      }
      _projects[projectIndex]['designAssets'] = list;
    });
    StorageService.saveProjects(_projects);
    if (removedAsset == null) return;

    final assetToDelete = removedAsset!;
    final removedId = assetToDelete['id']?.toString();
    if (removedId != null && removedId.isNotEmpty) {
      final designItems = StorageService.getDesignItems();
      final before = designItems.length;
      designItems.removeWhere((d) => d['id']?.toString() == removedId);
      if (designItems.length != before) {
        StorageService.saveDesignItems(designItems);
      }
    }

    AppNotification.showUndo(
      context,
      message: AppStrings.tr('File removed'),
      onUndo: () {
        if (!mounted) return;
        final pIdx = _projects.indexWhere(
          (pr) => (pr['id'] ?? pr['name']) == projectKey,
        );
        if (pIdx == -1) return;
        setState(() {
          final curAssets = ((_projects[pIdx]['designAssets'] as List?) ?? [])
              .map((a) => Map<String, dynamic>.from(a as Map))
              .toList();
          final insertIdx = assetIndex.clamp(0, curAssets.length);
          curAssets.insert(insertIdx, assetToDelete);
          _projects[pIdx]['designAssets'] = curAssets;
        });
        StorageService.saveProjects(_projects);
        final designItems = StorageService.getDesignItems();
        if (!designItems.any((d) => d['id'] == assetToDelete['id'])) {
          designItems.insert(0, assetToDelete);
          StorageService.saveDesignItems(designItems);
        }
      },
      onCommit: () {
        CloudStorageService.deleteFile(
          storagePath: assetToDelete['storagePath']?.toString(),
          downloadUrl:
              (assetToDelete['downloadUrl'] ?? assetToDelete['fileUrl'])
                  ?.toString(),
        );
      },
    );
  }

  void _updateDesignAssetStatus(
    int projectIndex,
    int assetIndex,
    String newStatus, {
    Map<String, dynamic>? asset,
  }) {
    final targetId = asset?['id']?.toString();
    setState(() {
      final assetsRaw =
          (_projects[projectIndex]['designAssets'] as List?) ?? [];
      final list = assetsRaw
          .map((a) => Map<String, dynamic>.from(a as Map))
          .toList();
      if (targetId != null && targetId.isNotEmpty) {
        final foundIdx = list.indexWhere(
          (a) => a['id']?.toString() == targetId,
        );
        if (foundIdx != -1) {
          list[foundIdx]['status'] = newStatus;
        } else if (asset != null) {
          list.insert(0, {...asset, 'status': newStatus});
        }
      } else if (assetIndex >= 0 && assetIndex < list.length) {
        list[assetIndex]['status'] = newStatus;
      }
      _projects[projectIndex]['designAssets'] = list;
    });
    StorageService.saveProjects(_projects);
    if (targetId != null && targetId.isNotEmpty) {
      final designItems = StorageService.getDesignItems();
      final idx = designItems.indexWhere(
        (d) => d['id']?.toString() == targetId,
      );
      if (idx != -1) {
        designItems[idx]['status'] = newStatus;
        StorageService.saveDesignItems(designItems);
      }
    }
  }

  double _calculateProgress(List<Map<String, dynamic>> stages) {
    if (stages.isEmpty) return 0.0;
    final done = stages.where((s) => s['isDone'] == true).length;
    return done / stages.length;
  }

  String _getActiveStageTitle(List<Map<String, dynamic>> stages) {
    if (stages.isEmpty) return 'No execution stages listed';
    final current = stages.firstWhere(
      (s) => s['isDone'] == false,
      orElse: () => {'title': 'All Stages Completed'},
    );
    return current['title'] as String;
  }

  String _getProjectStatus(Map<String, dynamic> project) {
    if (project['isDelayed'] == true) {
      return 'Delayed';
    }
    final manualStatus = (project['manualStatus'] ?? '').toString().trim();
    if (manualStatus.isNotEmpty) {
      return manualStatus == 'Design & Planning'
          ? 'Design and Planning'
          : manualStatus;
    }
    final rawStages = project['stages'];
    final stages = rawStages is List
        ? rawStages.whereType<Map>().map(Map<String, dynamic>.from).toList()
        : <Map<String, dynamic>>[];
    final explicitStatus = (project['status'] ?? '').toString().trim();
    if (stages.isEmpty) {
      if (explicitStatus.isNotEmpty && explicitStatus != 'Delayed') {
        return explicitStatus == 'Design & Planning'
            ? 'Design and Planning'
            : explicitStatus;
      }
      return 'Design and Planning';
    }
    final doneCount = stages.where((s) => s['isDone'] == true).length;
    if (doneCount == stages.length) {
      return 'Completed';
    }
    if (explicitStatus == 'Design and Planning' ||
        explicitStatus == 'Design & Planning') {
      return 'Design and Planning';
    }
    return 'On Track';
  }

  void _setManualProjectStatus(int projectIndex, String newStatus) {
    if (projectIndex < 0 || projectIndex >= _projects.length) return;
    final p = _projects[projectIndex];
    final projectKey = p['id'] ?? p['name'];
    final prevManualStatus = p['manualStatus'];
    final prevStatus = p['status'];
    final prevIsDelayed = p['isDelayed'];
    final normalized = newStatus == 'Design & Planning'
        ? 'Design and Planning'
        : newStatus;
    setState(() {
      p['manualStatus'] = normalized;
      p['status'] = normalized;
      p['isDelayed'] = normalized == 'Delayed';
      StorageService.syncProjectProgressAndStatus(p);
    });
    _persistAndNotifyProject(projectIndex);
    if (mounted) {
      AppNotification.showUndo(
        context,
        message: 'Project status updated to "${_getStatusLabel(normalized)}".',
        backgroundColor: AppColors.success,
        onUndo: () {
          if (!mounted) return;
          final idx = _projects.indexWhere(
            (pr) => (pr['id'] ?? pr['name']) == projectKey,
          );
          if (idx == -1) return;
          setState(() {
            final target = _projects[idx];
            if (prevManualStatus == null) {
              target.remove('manualStatus');
            } else {
              target['manualStatus'] = prevManualStatus;
            }
            if (prevStatus != null) {
              target['status'] = prevStatus;
            }
            target['isDelayed'] = prevIsDelayed == true;
            StorageService.syncProjectProgressAndStatus(target);
          });
          _persistAndNotifyProject(idx);
        },
      );
    }
  }

  void _toggleProjectDelayed(int projectIndex) {
    if (projectIndex < 0 || projectIndex >= _projects.length) return;
    final p = _projects[projectIndex];
    final projectKey = p['id'] ?? p['name'];
    final prevManualStatus = p['manualStatus'];
    final prevStatus = p['status'];
    final prevIsDelayed = p['isDelayed'] == true;
    final nextDelayed = !prevIsDelayed;
    setState(() {
      p.remove('manualStatus');
      p['isDelayed'] = nextDelayed;
      StorageService.syncProjectProgressAndStatus(p);
    });
    _persistAndNotifyProject(projectIndex);
    if (mounted) {
      AppNotification.showUndo(
        context,
        message: nextDelayed
            ? '"${p['name']}" marked as Delayed.'
            : '"${p['name']}" reverted to On Track.',
        backgroundColor: nextDelayed ? AppColors.error : AppColors.success,
        onUndo: () {
          if (!mounted) return;
          final idx = _projects.indexWhere(
            (pr) => (pr['id'] ?? pr['name']) == projectKey,
          );
          if (idx == -1) return;
          setState(() {
            final target = _projects[idx];
            if (prevManualStatus == null) {
              target.remove('manualStatus');
            } else {
              target['manualStatus'] = prevManualStatus;
            }
            if (prevStatus != null) {
              target['status'] = prevStatus;
            }
            target['isDelayed'] = prevIsDelayed;
            StorageService.syncProjectProgressAndStatus(target);
          });
          _persistAndNotifyProject(idx);
        },
      );
    }
  }

  Future<void> _promptCustomProjectStatus(int projectIndex) async {
    if (projectIndex < 0 || projectIndex >= _projects.length) return;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (dialogCtx) {
        return AlertDialog(
          backgroundColor: isDark ? AppColors.darkCard : AppColors.lightCard,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(6.0),
          ),
          title: Text(
            'Custom Project Status',
            style: AppTypography.titleMedium(isDark),
          ),
          content: TextField(
            controller: controller,
            autofocus: true,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              label: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text('Enter Custom Status'),
              ),
              hintText: 'e.g. Snagging & Handover',
              prefixIcon: Icon(Icons.flag_outlined),
            ),
            onSubmitted: (val) => Navigator.of(dialogCtx).pop(val.trim()),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(),
              child: Text(AppStrings.tr('Cancel')),
            ),
            ElevatedButton(
              onPressed: () =>
                  Navigator.of(dialogCtx).pop(controller.text.trim()),
              child: const Text('Apply'),
            ),
          ],
        );
      },
    );
    if (result != null && result.isNotEmpty) {
      _setManualProjectStatus(projectIndex, result);
    }
  }

  Widget _buildProjectStatusDropdown({
    required int rawIndex,
    required String currentStatus,
    required Color statusColor,
    required bool isDark,
    required bool canChangeStatus,
  }) {
    const presetStatuses = <String>[
      'Design and Planning',
      'On Track',
      'Delayed',
      'Completed',
    ];
    final allStatuses = <String>[
      ...presetStatuses,
      if (!presetStatuses.contains(currentStatus)) currentStatus,
    ];

    final badgeChild = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 230),
      child: Container(
        height: AppSizes.inlineActionHeight,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: statusColor.withValues(alpha: 0.12),
          borderRadius: AppSizes.borderRadiusMd,
          border: Border.all(
            color: statusColor.withValues(alpha: 0.45),
            width: AppSizes.borderWidth,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: statusColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                _getStatusLabel(currentStatus),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: AppSizes.inlineActionFontSize,
                  fontWeight: FontWeight.w700,
                  color: statusColor,
                  letterSpacing: 0.2,
                ),
              ),
            ),
            if (canChangeStatus) ...[
              const SizedBox(width: 4),
              Icon(Icons.arrow_drop_down_rounded, size: 18, color: statusColor),
            ],
          ],
        ),
      ),
    );

    if (!canChangeStatus) {
      return badgeChild;
    }

    return Theme(
      data: Theme.of(context).copyWith(
        popupMenuTheme: PopupMenuThemeData(
          color: isDark ? AppColors.darkCardElevated : AppColors.lightCard,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: AppSizes.menuBorderRadius,
            side: BorderSide(
              color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
              width: 1.0,
            ),
          ),
        ),
      ),
      child: PopupMenuButton<String>(
        key: ValueKey('project_status_dropdown_$rawIndex'),
        tooltip: 'Change Project Status',
        padding: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        position: PopupMenuPosition.under,
        onSelected: (selected) {
          if (selected == '__custom__') {
            _promptCustomProjectStatus(rawIndex);
          } else {
            _setManualProjectStatus(rawIndex, selected);
          }
        },
        itemBuilder: (context) => [
          for (final status in allStatuses)
            PopupMenuItem<String>(
              value: status,
              height: 38,
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: _getStatusColor(status),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _getStatusLabel(status),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: status == currentStatus
                            ? FontWeight.w700
                            : FontWeight.w600,
                        color: isDark
                            ? AppColors.textLightPrimary
                            : AppColors.textDarkPrimary,
                      ),
                    ),
                  ),
                  if (status == currentStatus)
                    Icon(
                      Icons.check_rounded,
                      size: 15,
                      color: _getStatusColor(status),
                    ),
                ],
              ),
            ),
          const PopupMenuDivider(height: 1),
          const PopupMenuItem<String>(
            value: '__custom__',
            height: 38,
            child: Row(
              children: [
                Icon(
                  Icons.edit_outlined,
                  size: 14,
                  color: AppColors.brandPeach,
                ),
                SizedBox(width: 8),
                Text(
                  'Custom...',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.brandPeach,
                  ),
                ),
              ],
            ),
          ),
        ],
        child: badgeChild,
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'Completed':
        return const Color(0xFFC7BBAF); // Alabaster White / Warm Neutral
      case 'On Track':
        return const Color(0xFFD4AF87); // Warm Champagne
      case 'Delayed':
        return const Color(0xFFC48B7D); // Clay Rose / Subdued Terrene
      case 'Design and Planning':
      case 'Design & Planning':
        return const Color(0xFF94979E); // Charcoal Flute / Slate
      default:
        return const Color(0xFFD4AF87);
    }
  }

  String _getStatusLabel(String status) {
    switch (status) {
      case 'All':
        return AppStrings.all;
      case 'Completed':
        return AppStrings.statusCompleted;
      case 'On Track':
        return AppStrings.statusOnTrack;
      case 'Delayed':
        return AppStrings.statusDelayed;
      case 'Design and Planning':
      case 'Design & Planning':
        return AppStrings.statusDesignPlanning;
      default:
        return status;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final auth = Provider.of<AuthProvider>(context);
    final currentRole = auth.currentRole;
    final currentUser = auth.currentUser;
    final canCreateProject = AppPermissions.canCreateProject(
      currentRole,
      user: currentUser,
    );
    final canEditProject = AppPermissions.canEditProjectDetails(
      currentRole,
      user: currentUser,
    );
    final canModifyStatus = AppPermissions.canModifyProjectStatus(
      currentRole,
      user: currentUser,
    );
    final canModifyStages = AppPermissions.canToggleOrReorderStages(
      currentRole,
      user: currentUser,
    );
    final canAddPhotos = AppPermissions.canAddProjectPhotos(
      currentRole,
      user: currentUser,
    );
    final canManageDesignAssets = AppPermissions.canManageDesignAssets(
      currentRole,
      user: currentUser,
    );
    final canViewFinancials = AppPermissions.canViewFinancials(
      currentRole,
      user: currentUser,
    );

    final isViewingArchived = _selectedStatus == 'Archived';
    final archivedProjectEntries = isViewingArchived
        ? StorageService.getArchivedItems().where((entry) {
            if (entry['type'] != 'project') return false;
            if (_searchQuery.isEmpty) return true;
            final data = entry['data'] is Map
                ? Map<String, dynamic>.from(entry['data'] as Map)
                : <String, dynamic>{};
            final name = (data['name'] ?? entry['title'] ?? '')
                .toString()
                .toLowerCase();
            final client = (data['clientName'] ?? data['client'] ?? '')
                .toString()
                .toLowerCase();
            final location = (data['location'] ?? '').toString().toLowerCase();
            return name.contains(_searchQuery) ||
                client.contains(_searchQuery) ||
                location.contains(_searchQuery);
          }).toList()
        : <Map<String, dynamic>>[];

    final filteredProjects = isViewingArchived
        ? <Map<String, dynamic>>[]
        : _projects.where((p) {
      if (_selectedStatus != 'All') {
        final status = _getProjectStatus(p);
        if (status.toLowerCase().replaceAll('&', 'and') !=
            _selectedStatus.toLowerCase().replaceAll('&', 'and')) {
          return false;
        }
      }
      if (_searchQuery.isNotEmpty) {
        final name = (p['name'] ?? '').toString().toLowerCase();
        final client = (p['clientName'] ?? p['client'] ?? '')
            .toString()
            .toLowerCase();
        final location = (p['location'] ?? '').toString().toLowerCase();
        final type = (p['type'] ?? '').toString().toLowerCase();
        if (!name.contains(_searchQuery) &&
            !client.contains(_searchQuery) &&
            !location.contains(_searchQuery) &&
            !type.contains(_searchQuery)) {
          return false;
        }
      }
      return true;
    }).toList();

    int totalContractValue = 0;
    double totalProgressSum = 0.0;
    int handoverCount = 0;
    for (final p in _projects) {
      totalContractValue += CurrencyUtils.parseBudget(p['budget']);
      final rawStages = p['stages'];
      final stages = rawStages is List
          ? rawStages.whereType<Map>().map(Map<String, dynamic>.from).toList()
          : <Map<String, dynamic>>[];
      totalProgressSum += stages.isNotEmpty
          ? _calculateProgress(stages)
          : ((p['progress'] as num?)?.toDouble() ?? 0.0);
      final status = _getProjectStatus(p);
      final handoverStr = (p['handover'] ?? '').toString().trim();
      if (status == 'Completed' || handoverStr.isNotEmpty) {
        handoverCount++;
      }
    }
    final contractValueStr = totalContractValue > 0
        ? CurrencyUtils.formatInr(totalContractValue)
        : '₹ 0';
    final avgProgressPct = _projects.isEmpty
        ? 0
        : ((totalProgressSum / _projects.length) * 100).round();

    return ScreenScrollView(
      children: [
        ScreenHeader(AppStrings.projectsPortfolio),
        const SizedBox(height: ScreenLayout.headerGap),

        // High-level Metrics (Compact StatStrip)
        StatStrip(
          cards: [
            StatCard(
              title: AppStrings.activeSites,
              value: '${_projects.length} Sites',
              icon: Icons.apartment_rounded,
              accentColor: AppColors.brandPeach,
            ),
            if (canViewFinancials)
              StatCard(
                title: AppStrings.contractValue,
                value: contractValueStr,
                icon: Icons.account_balance_wallet_outlined,
                accentColor: AppColors.success,
              ),
            StatCard(
              title: AppStrings.averageProgress,
              value: '$avgProgressPct%',
              icon: Icons.donut_large_rounded,
              accentColor: AppColors.brandPeach,
            ),
            StatCard(
              title: AppStrings.handovers,
              value: '$handoverCount Projects',
              icon: Icons.key_rounded,
              accentColor: AppColors.brandOrange,
            ),
          ],
        ),
        if (!canEditProject && !canModifyStages) ...[
          const SizedBox(height: ScreenLayout.noticeGap),
          ReadOnlyNotice(
            'Read-Only Access: Signed in as ${currentRole.title}. Modifying projects and site execution stages requires Project Manager or Proprietor authorization.',
          ),
        ],
        const SizedBox(height: ScreenLayout.sectionGap),

        ScreenSearchField(
          controller: _searchController,
          hintText: 'Search projects by name, client, or site location...',
          onChanged: (q) => setState(() => _searchQuery = q),
        ),
        const SizedBox(height: ScreenLayout.controlGap),

        // Full-Width Filter Projects Button (replaces status pill boxes)
        SizedBox(
          width: double.infinity,
          height: 44,
          child: OutlinedButton(
            key: const Key('action_bar_filter_projects'),
            onPressed: () => MobileActionSheets.showProjectFilterSheet(context),
            style: OutlinedButton.styleFrom(
              backgroundColor: _selectedStatus != 'All'
                  ? AppColors.brandPeach.withValues(alpha: isDark ? 0.16 : 0.12)
                  : (isDark ? AppColors.darkCard : AppColors.lightCard),
              foregroundColor: _selectedStatus != 'All'
                  ? AppColors.brandPeach
                  : (isDark
                        ? AppColors.textLightPrimary
                        : AppColors.textDarkPrimary),
              side: BorderSide(
                color: _selectedStatus != 'All'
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
                  color: _selectedStatus != 'All'
                      ? AppColors.brandPeach
                      : (isDark
                            ? AppColors.textLightSecondary
                            : AppColors.textDarkSecondary),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    _selectedStatus == 'All'
                        ? 'Filter Projects (${_projects.length})'
                        : isViewingArchived
                        ? 'Filter: Archived (${archivedProjectEntries.length})'
                        : 'Filter: ${_getStatusLabel(_selectedStatus)} (${filteredProjects.length})',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (_selectedStatus != 'All') ...[
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () {
                      setState(() => _selectedStatus = 'All');
                      MobileActionSheets.projectFilterNotifier.value = 'All';
                    },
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
        ),
        const SizedBox(height: ScreenLayout.listGap),

        // Projects List or Empty State — animated on filter change
        FilterSwitcher(
          child: isViewingArchived
              ? (archivedProjectEntries.isEmpty
                    ? EmptyStateCard(
                        key: const ValueKey('empty_projects_Archived'),
                        icon: Icons.archive_outlined,
                        title: 'No Archived Projects',
                        message: _searchQuery.isEmpty
                            ? 'Archived projects will appear here so you can review or restore them anytime.'
                            : 'No archived projects found matching "$_searchQuery".',
                        action: OutlinedButton.icon(
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            setState(() {
                              _selectedStatus = 'All';
                              _searchQuery = '';
                              _searchController.clear();
                            });
                            MobileActionSheets.projectFilterNotifier.value =
                                'All';
                          },
                          icon: const Icon(Icons.refresh_rounded, size: 16),
                          label: Text(AppStrings.tr('Show All Projects')),
                        ),
                      )
                    : ListView.separated(
                        key: const ValueKey('projects_Archived'),
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: archivedProjectEntries.length,
                        separatorBuilder: (context, index) =>
                            const SizedBox(height: 14.0),
                        itemBuilder: (context, index) {
                          final entry = archivedProjectEntries[index];
                          final archiveId =
                              (entry['archiveId'] ?? '').toString();
                          final data = entry['data'] is Map
                              ? Map<String, dynamic>.from(entry['data'] as Map)
                              : <String, dynamic>{};
                          final projName =
                              (data['name'] ?? entry['title'] ?? 'Project')
                                  .toString();
                          final client =
                              (data['clientName'] ?? data['client'] ?? '')
                                  .toString();
                          final location = (data['location'] ?? '').toString();
                          final archivedAt = (entry['archivedAt'] ?? '')
                              .toString()
                              .split('T')
                              .first;

                          return Container(
                            padding: const EdgeInsets.all(14),
                            decoration: AppSizes.cardDecoration(isDark),
                            child: Row(
                              children: [
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: AppColors.brandPeach.withValues(
                                      alpha: 0.14,
                                    ),
                                    borderRadius: BorderRadius.circular(
                                      AppSizes.radiusSm,
                                    ),
                                  ),
                                  child: const Icon(
                                    Icons.archive_outlined,
                                    color: AppColors.brandPeach,
                                    size: 20,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        projName,
                                        style: AppTypography.titleMedium(isDark),
                                      ),
                                      if (client.isNotEmpty ||
                                          location.isNotEmpty) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          [
                                            if (client.isNotEmpty) client,
                                            if (location.isNotEmpty) location,
                                          ].join(' • '),
                                          style: AppTypography.bodySmall(isDark),
                                        ),
                                      ],
                                      if (archivedAt.isNotEmpty) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          'Archived on $archivedAt',
                                          style: AppTypography.bodySmall(isDark)
                                              .copyWith(fontSize: 11),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                if (AppPermissions.canModifyProjectStatus(
                                  currentRole,
                                  user: currentUser,
                                )) ...[
                                  const SizedBox(width: 8),
                                  OutlinedButton.icon(
                                    onPressed: () async {
                                      await StorageService.restoreArchivedItem(
                                        archiveId,
                                      );
                                      if (!mounted) return;
                                      setState(() {
                                        _projects
                                          ..clear()
                                          ..addAll(StorageService.getProjects());
                                      });
                                      AppNotification.show(
                                        context,
                                        message:
                                            'Restored "$projName" and linked items.',
                                        backgroundColor: AppColors.success,
                                      );
                                    },
                                    icon: const Icon(
                                      Icons.restore_rounded,
                                      size: 16,
                                    ),
                                    label: Text(AppStrings.tr('Restore')),
                                  ),
                                ],
                              ],
                            ),
                          );
                        },
                      ))
              : filteredProjects.isEmpty
              ? EmptyStateCard(
                  key: ValueKey('empty_projects_$_selectedStatus'),
                  icon: Icons.apartment_outlined,
                  title: AppStrings.noProjectsListed,
                  message: _selectedStatus == 'All' && _searchQuery.isEmpty
                      ? (canCreateProject
                            ? AppStrings.tr(
                                'No projects yet. Tap below to add your first project.',
                              )
                            : 'No projects added yet.')
                      : 'No projects found matching "$_searchQuery"${_selectedStatus != 'All' ? ' with status "$_selectedStatus"' : ''}.',
                  action: (_selectedStatus != 'All' || _searchQuery.isNotEmpty)
                      ? OutlinedButton.icon(
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            setState(() {
                              _selectedStatus = 'All';
                              _searchQuery = '';
                              _searchController.clear();
                            });
                            MobileActionSheets.projectFilterNotifier.value =
                                'All';
                          },
                          icon: const Icon(Icons.refresh_rounded, size: 16),
                          label: Text(AppStrings.tr('Show All Projects')),
                        )
                      : (canCreateProject
                            ? FilledButton.icon(
                                onPressed: () =>
                                    MobileActionSheets.showCreateProjectSheet(
                                      context,
                                    ),
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.brandPeach,
                                  foregroundColor: Colors.black,
                                ),
                                icon: const Icon(
                                  Icons.add_business_rounded,
                                  size: 18,
                                ),
                                label: Text(AppStrings.tr('Add Project')),
                              )
                            : null),
                )
              : ListView.separated(
                  key: ValueKey('projects_$_selectedStatus'),
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: filteredProjects.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 18.0),
                  itemBuilder: (context, index) {
                    final p = filteredProjects[index];
                    final rawIndex = _projects.indexOf(p);
                    final currentStatus = _getProjectStatus(p);
                    final Color statusColor = _getStatusColor(currentStatus);

                    // Project architectural material swatch
                    final projectName = p['name'] as String? ?? '';
                    final swatchInfo = AppColors.getProjectSwatch(projectName);
                    final Color projectAccent =
                        (p['color'] is Color &&
                            p['color'] != AppColors.brandPeach &&
                            p['color'] != AppColors.info &&
                            p['color'] != AppColors.error)
                        ? p['color'] as Color
                        : (p['color'] is int &&
                                  p['color'] !=
                                      AppColors.brandPeach.toARGB32() &&
                                  p['color'] != AppColors.info.toARGB32() &&
                                  p['color'] != AppColors.error.toARGB32()
                              ? Color(p['color'] as int)
                              : swatchInfo['color'] as Color);

                    final stages = p['stages'] as List<Map<String, dynamic>>;
                    final bool isChecklistOpen =
                        (p['isChecklistOpen'] as bool?) ?? false;
                    final bool isDelayed = p['isDelayed'] == true;
                    final String projectKey =
                        p['id']?.toString() ??
                        p['name'] as String? ??
                        '$rawIndex';
                    final bool isExpanded = _expandedProjects.contains(
                      projectKey,
                    );
                    final List<String> visibleTabs = _visibleTabsForProject(
                      currentRole,
                      currentUser,
                    );
                    final String? storedTab = _selectedProjectTabs[projectKey];
                    final String activeTab =
                        (storedTab != null && visibleTabs.contains(storedTab))
                        ? storedTab
                        : visibleTabs.first;
                    final int tabPhotoCount =
                        ((p['photos'] as List?) ?? []).length;
                    final int tabFileCount = _mergedDesignAssetsForProject(p)
                        .length;

                    final double progress = _calculateProgress(stages);
                    final int progressPercent = (progress * 100).round();
                    final int doneCount = stages
                        .where((s) => s['isDone'] == true)
                        .length;
                    final int totalCount = stages.length;
                    final String activeStage = _getActiveStageTitle(stages);

                    return AnimatedSize(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOutCubic,
                      alignment: Alignment.topCenter,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(6.0),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(6.0),
                            onTap: () => _showProjectExpandedBox(
                              context,
                              p,
                              projectAccent,
                              statusColor,
                              currentStatus,
                              isDark,
                            ),
                            child: Container(
                              decoration: BoxDecoration(
                                color: isDark
                                    ? AppColors.darkCard
                                    : AppColors.lightCard,
                                borderRadius: BorderRadius.circular(6.0),
                                border: Border.all(
                                  color: isDark
                                      ? AppColors.darkBorder.withValues(
                                          alpha: 0.7,
                                        )
                                      : AppColors.lightBorder.withValues(
                                          alpha: 0.8,
                                        ),
                                  width: 0.8,
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(
                                      alpha: isDark ? 0.25 : 0.04,
                                    ),
                                    blurRadius: 14,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: Stack(
                                children: [
                                  // Main Card Body
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      24,
                                      22,
                                      20,
                                      22,
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        // Top Row: Material Swatch, Project Title, Expand Arrow & Far-Right 3-Dots Menu
                                        Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.center,
                                          children: [
                                            // Material Swatch Indicator
                                            Container(
                                              width: 12,
                                              height: 12,
                                              margin: const EdgeInsets.only(
                                                right: 10,
                                              ),
                                              decoration: BoxDecoration(
                                                color: projectAccent,
                                                borderRadius:
                                                    BorderRadius.circular(4.0),
                                                boxShadow: [
                                                  BoxShadow(
                                                    color: projectAccent
                                                        .withValues(
                                                          alpha: 0.45,
                                                        ),
                                                    blurRadius: 5,
                                                    offset: const Offset(0, 1),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            Expanded(
                                              child: InkWell(
                                                borderRadius:
                                                    BorderRadius.circular(4),
                                                onTap: () {
                                                  HapticFeedback.selectionClick();
                                                  setState(() {
                                                    if (isExpanded) {
                                                      _expandedProjects.remove(
                                                        projectKey,
                                                      );
                                                    } else {
                                                      _expandedProjects.add(
                                                        projectKey,
                                                      );
                                                    }
                                                  });
                                                },
                                                child: Text(
                                                  p['name'] as String,
                                                  style:
                                                      AppTypography.titleLarge(
                                                        isDark,
                                                      ).copyWith(
                                                        fontWeight:
                                                            FontWeight.w700,
                                                      ),
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            SizedBox(
                                              width: 38,
                                              height: 38,
                                              child: IconButton(
                                                key: ValueKey(
                                                  'expand_arrow_$rawIndex',
                                                ),
                                                tooltip: isExpanded
                                                    ? 'Collapse Project'
                                                    : 'Expand Project',
                                                padding: EdgeInsets.zero,
                                                style: IconButton.styleFrom(
                                                  tapTargetSize:
                                                      MaterialTapTargetSize
                                                          .shrinkWrap,
                                                  padding: EdgeInsets.zero,
                                                ),
                                                constraints:
                                                    const BoxConstraints(
                                                      minWidth: 36,
                                                      minHeight: 36,
                                                    ),
                                                icon: Icon(
                                                  isExpanded
                                                      ? Icons
                                                            .keyboard_arrow_up_rounded
                                                      : Icons
                                                            .keyboard_arrow_down_rounded,
                                                  color: isDark
                                                      ? AppColors
                                                            .textLightSecondary
                                                      : AppColors
                                                            .textDarkSecondary,
                                                  size: 22,
                                                ),
                                                onPressed: () {
                                                  HapticFeedback.selectionClick();
                                                  setState(() {
                                                    if (isExpanded) {
                                                      _expandedProjects.remove(
                                                        projectKey,
                                                      );
                                                    } else {
                                                      _expandedProjects.add(
                                                        projectKey,
                                                      );
                                                    }
                                                  });
                                                },
                                              ),
                                            ),
                                            // Far-right 3-dots Menu for Edit / Mark Delayed
                                            if (canEditProject) ...[
                                              const SizedBox(width: 2),
                                              Theme(
                                                data: Theme.of(context).copyWith(
                                                  popupMenuTheme: PopupMenuThemeData(
                                                    color: isDark
                                                        ? AppColors
                                                              .darkCardElevated
                                                        : AppColors.lightCard,
                                                    surfaceTintColor:
                                                        Colors.transparent,
                                                    shape: RoundedRectangleBorder(
                                                      borderRadius: AppSizes
                                                          .menuBorderRadius,
                                                      side: BorderSide(
                                                        color: isDark
                                                            ? AppColors
                                                                  .darkBorder
                                                            : AppColors
                                                                  .lightBorder,
                                                        width: 1.0,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                                child: PopupMenuButton<String>(
                                                  tooltip: AppStrings.tr(
                                                    'Project Options',
                                                  ),
                                                  padding: EdgeInsets.zero,
                                                  clipBehavior: Clip.antiAlias,
                                                  elevation: 8,
                                                  onSelected: (val) async {
                                                    if (val == 'edit') {
                                                      final previousName =
                                                          (p['name'] ?? '')
                                                              .toString();
                                                      final projId = p['id']
                                                          ?.toString();
                                                      final originLeadId =
                                                          p['originLeadId']
                                                              ?.toString();
                                                      EditProjectSheet.show(
                                                        context,
                                                        project: p,
                                                        onProjectUpdated: (updated) {
                                                          final newName =
                                                              (updated['name'] ??
                                                                      '')
                                                                  .toString();
                                                          setState(() {
                                                            if (rawIndex >= 0 &&
                                                                rawIndex <
                                                                    _projects
                                                                        .length) {
                                                              _projects[rawIndex] =
                                                                  updated;
                                                            }
                                                            if (rawIndex >= 0 &&
                                                                rawIndex <
                                                                    _projects
                                                                        .length) {
                                                              StorageService.syncProjectProgressAndStatus(
                                                                _projects[rawIndex],
                                                              );
                                                            }
                                                          });
                                                          _persistAndNotifyProject(
                                                            rawIndex,
                                                          );
                                                          if (previousName
                                                                  .trim()
                                                                  .isNotEmpty &&
                                                              newName
                                                                  .trim()
                                                                  .isNotEmpty &&
                                                              previousName
                                                                      .trim() !=
                                                                  newName
                                                                      .trim()) {
                                                            if (MobileActionSheets
                                                                    .projectFilterNotifier
                                                                    .value ==
                                                                previousName) {
                                                              MobileActionSheets
                                                                      .projectFilterNotifier
                                                                      .value =
                                                                  newName;
                                                            }
                                                            StorageService.cascadeProjectRename(
                                                              oldName:
                                                                  previousName,
                                                              newName: newName,
                                                              projectId: projId,
                                                              originLeadId:
                                                                  originLeadId,
                                                            );
                                                          }
                                                        },
                                                      );
                                                    } else if (val == 'delay') {
                                                      _toggleProjectDelayed(
                                                        rawIndex,
                                                      );
                                                    } else if (val == 'archive') {
                                                      final projName =
                                                          (p['name'] ??
                                                                  'Project')
                                                              .toString();
                                                      await StorageService.archiveProjectCascade(
                                                        p,
                                                      );
                                                      if (!mounted) return;
                                                      setState(() {
                                                        _projects
                                                          ..clear()
                                                          ..addAll(
                                                            StorageService.getProjects(),
                                                          );
                                                      });
                                                      AppNotification.show(
                                                        context,
                                                        message:
                                                            'Archived "$projName" and linked items.',
                                                      );
                                                    } else if (val == 'delete') {
                                                      final projName =
                                                          (p['name'] ??
                                                                  'Project')
                                                              .toString();
                                                      final confirmed =
                                                          await showDeleteConfirmationDialog(
                                                            context,
                                                            itemType: 'Project',
                                                            itemName: projName,
                                                          );
                                                      if (!confirmed ||
                                                          !mounted) {
                                                        return;
                                                      }
                                                      final projId = p['id']
                                                          ?.toString();
                                                      await StorageService.trashProjectCascade(
                                                        p,
                                                      );
                                                      if (!mounted) return;
                                                      setState(() {
                                                        _projects
                                                          ..clear()
                                                          ..addAll(
                                                            StorageService.getProjects(),
                                                          );
                                                      });
                                                      if (projId != null &&
                                                          projId.isNotEmpty) {
                                                        unawaited(
                                                          BackendManager
                                                              .instance
                                                              .deleteProject(
                                                                projId,
                                                              ),
                                                        );
                                                      }
                                                      AppNotification.show(
                                                        context,
                                                        message:
                                                            '"$projName" moved to Trash (30-day recovery).',
                                                      );
                                                    }
                                                  },
                                                  itemBuilder: (context) => [
                                                    PopupMenuItem<String>(
                                                      value: 'edit',
                                                      height: 40,
                                                      child: Row(
                                                        children: [
                                                          const Icon(
                                                            Icons.edit_outlined,
                                                            size: 16,
                                                            color: AppColors
                                                                .brandPeach,
                                                          ),
                                                          const SizedBox(
                                                            width: 10,
                                                          ),
                                                          Flexible(
                                                            child: Text(
                                                              AppStrings.tr(
                                                                'Edit Project Details',
                                                              ),
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style: TextStyle(
                                                                fontSize: 13,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w600,
                                                                color: isDark
                                                                    ? AppColors
                                                                          .textLightPrimary
                                                                    : AppColors
                                                                          .textDarkPrimary,
                                                              ),
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                    const PopupMenuDivider(
                                                      height: 1,
                                                    ),
                                                    PopupMenuItem<String>(
                                                      value: 'delay',
                                                      height: 40,
                                                      child: Row(
                                                        children: [
                                                          Icon(
                                                            isDelayed
                                                                ? Icons
                                                                      .check_circle_outline_rounded
                                                                : Icons
                                                                      .warning_amber_rounded,
                                                            size: 16,
                                                            color: isDelayed
                                                                ? AppColors
                                                                      .success
                                                                : AppColors
                                                                      .error,
                                                          ),
                                                          const SizedBox(
                                                            width: 10,
                                                          ),
                                                          Flexible(
                                                            child: Text(
                                                              isDelayed
                                                                  ? AppStrings
                                                                        .revertToOnTrack
                                                                  : AppStrings
                                                                        .markAsDelayed,
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style: TextStyle(
                                                                fontSize: 13,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w600,
                                                                color: isDelayed
                                                                    ? AppColors
                                                                          .success
                                                                    : AppColors
                                                                          .error,
                                                              ),
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                    const PopupMenuDivider(
                                                      height: 1,
                                                    ),
                                                    PopupMenuItem<String>(
                                                      value: 'archive',
                                                      height: 40,
                                                      child: Row(
                                                        children: [
                                                          const Icon(
                                                            Icons
                                                                .archive_outlined,
                                                            size: 16,
                                                            color: AppColors
                                                                .brandPeach,
                                                          ),
                                                          const SizedBox(
                                                            width: 10,
                                                          ),
                                                          Flexible(
                                                            child: Text(
                                                              AppStrings.tr(
                                                                'Archive Project',
                                                              ),
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style: TextStyle(
                                                                fontSize: 13,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w600,
                                                                color: isDark
                                                                    ? AppColors
                                                                          .textLightPrimary
                                                                    : AppColors
                                                                          .textDarkPrimary,
                                                              ),
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                    const PopupMenuDivider(
                                                      height: 1,
                                                    ),
                                                    PopupMenuItem<String>(
                                                      value: 'delete',
                                                      height: 40,
                                                      child: Row(
                                                        children: [
                                                          const Icon(
                                                            Icons
                                                                .delete_outline_rounded,
                                                            size: 16,
                                                            color:
                                                                AppColors.error,
                                                          ),
                                                          const SizedBox(
                                                            width: 10,
                                                          ),
                                                          Flexible(
                                                            child: Text(
                                                              AppStrings.tr(
                                                                'Delete Project',
                                                              ),
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style: const TextStyle(
                                                                fontSize: 13,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w600,
                                                                color: AppColors
                                                                    .error,
                                                              ),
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
                                                            ? AppColors
                                                                  .textLightMuted
                                                            : AppColors
                                                                  .textDarkMuted,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                        const SizedBox(height: 10),
                                        _buildProjectStatusDropdown(
                                          rawIndex: rawIndex,
                                          currentStatus: currentStatus,
                                          statusColor: statusColor,
                                          isDark: isDark,
                                          canChangeStatus:
                                              canEditProject || canModifyStages,
                                        ),
                                        SizedBox(height: isExpanded ? 12 : 14),
                                        Wrap(
                                          spacing: 10,
                                          runSpacing: 8,
                                          crossAxisAlignment:
                                              WrapCrossAlignment.center,
                                          children: [
                                            Text(
                                              '${p['location']} • ${p['type']}',
                                              style:
                                                  AppTypography.bodySmall(
                                                    isDark,
                                                  ).copyWith(
                                                    color: isDark
                                                        ? AppColors
                                                              .textLightMuted
                                                        : AppColors
                                                              .textDarkMuted,
                                                  ),
                                            ),
                                            if (!canEditProject &&
                                                !canAddPhotos &&
                                                !canManageDesignAssets)
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 7,
                                                      vertical: 2.5,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color:
                                                      (isDark
                                                              ? Colors.white
                                                              : Colors.black)
                                                          .withValues(
                                                            alpha: 0.05,
                                                          ),
                                                  borderRadius:
                                                      BorderRadius.circular(
                                                        4.0,
                                                      ),
                                                  border: Border.all(
                                                    color: isDark
                                                        ? Colors.white24
                                                        : Colors.black12,
                                                    width: 0.6,
                                                  ),
                                                ),
                                                child: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    Icon(
                                                      Icons
                                                          .lock_outline_rounded,
                                                      size: 11,
                                                      color: isDark
                                                          ? AppColors
                                                                .textLightMuted
                                                          : AppColors
                                                                .textDarkMuted,
                                                    ),
                                                    const SizedBox(width: 4),
                                                    Text(
                                                      'Read-Only',
                                                      style: TextStyle(
                                                        fontSize: 11,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        color: isDark
                                                            ? AppColors
                                                                  .textLightMuted
                                                            : AppColors
                                                                  .textDarkMuted,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            InstantPressFeedback(
                                              child: InkWell(
                                                borderRadius:
                                                    BorderRadius.circular(4.0),
                                                onTap: () {
                                                  HapticFeedback.selectionClick();
                                                  ProjectTimelineSheetDialog.show(
                                                    context,
                                                    project: p,
                                                    projectAccent:
                                                        projectAccent,
                                                    onSheetUpdated: (updated) async {
                                                      final allProjects =
                                                          StorageService.getProjects();
                                                      final pIdx = allProjects
                                                          .indexWhere(
                                                            (proj) =>
                                                                proj['id'] ==
                                                                    p['id'] ||
                                                                proj['name'] ==
                                                                    p['name'],
                                                          );
                                                      if (pIdx != -1) {
                                                        allProjects[pIdx]['timelineSpreadsheet'] =
                                                            p['timelineSpreadsheet'];
                                                        await StorageService.saveProjects(
                                                          allProjects,
                                                        );
                                                      }
                                                      if (mounted) {
                                                        setState(() {});
                                                      }
                                                    },
                                                    onSheetRemoved: () async {
                                                      p['timelineSpreadsheet'] =
                                                          {'removed': true};
                                                      final allProjects =
                                                          StorageService.getProjects();
                                                      final pIdx = allProjects
                                                          .indexWhere(
                                                            (proj) =>
                                                                proj['id'] ==
                                                                    p['id'] ||
                                                                proj['name'] ==
                                                                    p['name'],
                                                          );
                                                      if (pIdx != -1) {
                                                        allProjects[pIdx]['timelineSpreadsheet'] =
                                                            {'removed': true};
                                                        await StorageService.saveProjects(
                                                          allProjects,
                                                        );
                                                      }
                                                      if (mounted) {
                                                        setState(() {});
                                                      }
                                                    },
                                                  );
                                                },
                                                child: Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 10,
                                                        vertical: 5,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color:
                                                        const Color(0xFF107C41)
                                                            .withValues(
                                                              alpha: isDark
                                                                  ? 0.22
                                                                  : 0.12,
                                                            ),
                                                    borderRadius:
                                                        AppSizes.borderRadiusMd,
                                                    border: Border.all(
                                                      color: const Color(
                                                        0xFF107C41,
                                                      ).withValues(alpha: 0.5),
                                                      width: 0.8,
                                                    ),
                                                  ),
                                                  child: const Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Icon(
                                                        Icons
                                                            .table_chart_rounded,
                                                        size: 14,
                                                        color: Color(
                                                          0xFF107C41,
                                                        ),
                                                      ),
                                                      SizedBox(width: 6),
                                                      Flexible(
                                                        child: Text(
                                                          'Excel Timeline Schedule',
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style: TextStyle(
                                                            fontSize: 11.5,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            color: Color(
                                                              0xFF107C41,
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (!isExpanded) ...[
                                          const SizedBox(height: 18),
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Row(
                                                  children: [
                                                    Icon(
                                                      Icons
                                                          .calendar_today_outlined,
                                                      size: 14,
                                                      color: isDark
                                                          ? AppColors
                                                                .textLightMuted
                                                          : AppColors
                                                                .textDarkMuted,
                                                    ),
                                                    const SizedBox(width: 6),
                                                    Flexible(
                                                      child: Text(
                                                        'Handover: ${p['handover']}',
                                                        style: TextStyle(
                                                          fontSize: 12.5,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                          color: isDark
                                                              ? AppColors
                                                                    .textLightMuted
                                                              : AppColors
                                                                    .textDarkMuted,
                                                        ),
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Text(
                                                '$progressPercent% Complete',
                                                style: TextStyle(
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: projectAccent,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 10),
                                          ClipRRect(
                                            borderRadius: BorderRadius.circular(
                                              3.0,
                                            ),
                                            child: TweenAnimationBuilder<double>(
                                              duration: const Duration(
                                                milliseconds: 220,
                                              ),
                                              curve: Curves.easeOutCubic,
                                              tween: Tween<double>(
                                                end: progress.clamp(0.0, 1.0),
                                              ),
                                              builder: (context, val, _) {
                                                return LinearProgressIndicator(
                                                  value: val,
                                                  minHeight: 5.0,
                                                  backgroundColor: isDark
                                                      ? AppColors.darkBorder
                                                      : AppColors.lightBorder,
                                                  valueColor:
                                                      AlwaysStoppedAnimation<
                                                        Color
                                                      >(projectAccent),
                                                );
                                              },
                                            ),
                                          ),
                                          const SizedBox(height: 16),
                                          InkWell(
                                            borderRadius:
                                                AppSizes.borderRadiusMd,
                                            onTap: () {
                                              HapticFeedback.selectionClick();
                                              setState(() {
                                                _expandedProjects.add(
                                                  projectKey,
                                                );
                                              });
                                            },
                                            child: Container(
                                              width: double.infinity,
                                              constraints: const BoxConstraints(
                                                minHeight: AppSizes
                                                    .compactButtonHeight,
                                              ),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    vertical: 10,
                                                    horizontal: 14,
                                                  ),
                                              decoration: BoxDecoration(
                                                color:
                                                    (isDark
                                                            ? Colors.white
                                                            : Colors.black)
                                                        .withValues(
                                                          alpha: 0.04,
                                                        ),
                                                borderRadius:
                                                    AppSizes.borderRadiusMd,
                                                border: Border.all(
                                                  color:
                                                      (isDark
                                                              ? AppColors
                                                                    .darkBorder
                                                              : AppColors
                                                                    .lightBorder)
                                                          .withValues(
                                                            alpha: 0.55,
                                                          ),
                                                  width: 0.8,
                                                ),
                                              ),
                                              child: Row(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                children: [
                                                  Flexible(
                                                    child: Text(
                                                      'Tap to view Progress, Photos & Files',
                                                      style: TextStyle(
                                                        fontSize: 12.5,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        color: isDark
                                                            ? AppColors
                                                                  .textLightSecondary
                                                            : AppColors
                                                                  .textDarkSecondary,
                                                      ),
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      maxLines: 1,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 6),
                                                  Icon(
                                                    Icons
                                                        .arrow_drop_down_rounded,
                                                    size: 20,
                                                    color: projectAccent,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ],
                                        if (isExpanded) ...[
                                          const SizedBox(height: 12),
                                          // Role-filtered Project Sub-Tabs
                                          Container(
                                            width: double.infinity,
                                            padding: const EdgeInsets.all(4),
                                            decoration: BoxDecoration(
                                              color: isDark
                                                  ? AppColors.darkCardElevated
                                                  : AppColors.lightBackground,
                                              borderRadius:
                                                  BorderRadius.circular(6.0),
                                              border: Border.all(
                                                color:
                                                    (isDark
                                                            ? AppColors
                                                                  .darkBorder
                                                            : AppColors
                                                                  .lightBorder)
                                                        .withValues(alpha: 0.7),
                                                width: 0.8,
                                              ),
                                            ),
                                            child: LayoutBuilder(
                                              builder: (context, tabConstraints) {
                                                final bool fitEvenly =
                                                    tabConstraints.maxWidth <
                                                        460 &&
                                                    visibleTabs.length <= 4;
                                                Widget buildTabChip(
                                                  String tabKey,
                                                ) {
                                                  final bool isSelected =
                                                      tabKey == activeTab;
                                                  final String badge =
                                                      tabKey == 'photos'
                                                      ? (tabPhotoCount > 0
                                                            ? ' ($tabPhotoCount)'
                                                            : '')
                                                      : (tabKey == 'files' &&
                                                                tabFileCount > 0
                                                            ? ' ($tabFileCount)'
                                                            : '');
                                                  return Material(
                                                    color: Colors.transparent,
                                                    child: InkWell(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            6.0,
                                                          ),
                                                      onTap: () {
                                                        HapticFeedback.selectionClick();
                                                        setState(() {
                                                          _selectedProjectTabs[projectKey] =
                                                              tabKey;
                                                        });
                                                      },
                                                      child: AnimatedContainer(
                                                        duration:
                                                            const Duration(
                                                              milliseconds: 140,
                                                            ),
                                                        curve: Curves.easeOut,
                                                        constraints:
                                                            const BoxConstraints(
                                                              minHeight: AppSizes
                                                                  .segmentedTabHeight,
                                                            ),
                                                        padding:
                                                            EdgeInsets.symmetric(
                                                              horizontal:
                                                                  fitEvenly
                                                                  ? 6
                                                                  : 14,
                                                              vertical: 9,
                                                            ),
                                                        decoration: BoxDecoration(
                                                          color: isSelected
                                                              ? AppColors
                                                                    .brandPeach
                                                              : Colors
                                                                    .transparent,
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                6.0,
                                                              ),
                                                        ),
                                                        child: FittedBox(
                                                          fit: BoxFit.scaleDown,
                                                          child: Row(
                                                            mainAxisSize:
                                                                MainAxisSize
                                                                    .min,
                                                            mainAxisAlignment:
                                                                MainAxisAlignment
                                                                    .center,
                                                            children: [
                                                              Icon(
                                                                _projectTabIcon(
                                                                  tabKey,
                                                                ),
                                                                size: fitEvenly
                                                                    ? 15
                                                                    : 16,
                                                                color:
                                                                    isSelected
                                                                    ? Colors
                                                                          .black
                                                                    : (isDark
                                                                          ? AppColors.textLightSecondary
                                                                          : AppColors.textDarkSecondary),
                                                              ),
                                                              SizedBox(
                                                                width: fitEvenly
                                                                    ? 5
                                                                    : 6,
                                                              ),
                                                              Text(
                                                                '${_projectTabLabel(tabKey)}$badge',
                                                                style: TextStyle(
                                                                  fontSize:
                                                                      fitEvenly
                                                                      ? 12
                                                                      : 12.5,
                                                                  fontWeight:
                                                                      isSelected
                                                                      ? FontWeight
                                                                            .w800
                                                                      : FontWeight
                                                                            .w600,
                                                                  color:
                                                                      isSelected
                                                                      ? Colors
                                                                            .black
                                                                      : (isDark
                                                                            ? AppColors.textLightPrimary
                                                                            : AppColors.textDarkPrimary),
                                                                ),
                                                              ),
                                                            ],
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  );
                                                }

                                                if (fitEvenly) {
                                                  return Row(
                                                    children: [
                                                      for (
                                                        int tIdx = 0;
                                                        tIdx <
                                                            visibleTabs.length;
                                                        tIdx++
                                                      ) ...[
                                                        if (tIdx > 0)
                                                          const SizedBox(
                                                            width: 3,
                                                          ),
                                                        Expanded(
                                                          child: buildTabChip(
                                                            visibleTabs[tIdx],
                                                          ),
                                                        ),
                                                      ],
                                                    ],
                                                  );
                                                }

                                                return SingleChildScrollView(
                                                  scrollDirection:
                                                      Axis.horizontal,
                                                  child: Row(
                                                    children: visibleTabs
                                                        .map(
                                                          (tabKey) => Padding(
                                                            padding:
                                                                const EdgeInsets.only(
                                                                  right: 4,
                                                                ),
                                                            child: buildTabChip(
                                                              tabKey,
                                                            ),
                                                          ),
                                                        )
                                                        .toList(),
                                                  ),
                                                );
                                              },
                                            ),
                                          ),
                                          AnimatedSwitcher(
                                            duration: const Duration(
                                              milliseconds: 160,
                                            ),
                                            switchInCurve: Curves.easeOutCubic,
                                            switchOutCurve: Curves.easeInCubic,
                                            layoutBuilder:
                                                (
                                                  currentChild,
                                                  previousChildren,
                                                ) => Stack(
                                                  alignment:
                                                      Alignment.topCenter,
                                                  children: [
                                                    ...previousChildren,
                                                    ?currentChild,
                                                  ],
                                                ),
                                            child: Column(
                                              key: ValueKey(
                                                '${projectKey}_$activeTab',
                                              ),
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              children: [
                                                if (activeTab == 'progress' &&
                                                    canModifyStatus) ...[
                                                  const SizedBox(height: 10),
                                                  Align(
                                                    alignment:
                                                        Alignment.centerLeft,
                                                    child: InstantPressFeedback(
                                                      child: OutlinedButton.icon(
                                                        onPressed: () =>
                                                            _toggleProjectDelayed(
                                                              rawIndex,
                                                            ),
                                                        icon: Icon(
                                                          isDelayed
                                                              ? Icons
                                                                    .warning_amber_rounded
                                                              : Icons
                                                                    .schedule_rounded,
                                                          size: 14,
                                                          color: isDelayed
                                                              ? AppColors.error
                                                              : (isDark
                                                                    ? AppColors
                                                                          .textLightMuted
                                                                    : AppColors
                                                                          .textDarkMuted),
                                                        ),
                                                        label: Text(
                                                          isDelayed
                                                              ? AppStrings
                                                                    .revertToOnTrack
                                                              : AppStrings
                                                                    .markAsDelayed,
                                                          style: TextStyle(
                                                            fontSize: AppSizes
                                                                .compactButtonFontSize,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            color: isDelayed
                                                                ? AppColors
                                                                      .error
                                                                : (isDark
                                                                      ? AppColors
                                                                            .textLightPrimary
                                                                      : AppColors
                                                                            .textDarkPrimary),
                                                          ),
                                                        ),
                                                        style: AppSizes.compactOutlinedStyle(
                                                          foregroundColor:
                                                              isDelayed
                                                              ? AppColors.error
                                                              : (isDark
                                                                    ? AppColors
                                                                          .textLightPrimary
                                                                    : AppColors
                                                                          .textDarkPrimary),
                                                          borderColor: isDelayed
                                                              ? AppColors.error
                                                                    .withValues(
                                                                      alpha:
                                                                          0.8,
                                                                    )
                                                              : (isDark
                                                                    ? AppColors
                                                                          .darkBorder
                                                                    : AppColors
                                                                          .lightBorder),
                                                          backgroundColor:
                                                              isDelayed
                                                              ? AppColors.error
                                                                    .withValues(
                                                                      alpha:
                                                                          0.12,
                                                                    )
                                                              : Colors
                                                                    .transparent,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                                const SizedBox(height: 14),

                                                if (activeTab == 'billing') ...[
                                                  // Financial & Team Leads Strip
                                                  Container(
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                          horizontal: 14,
                                                          vertical: 12,
                                                        ),
                                                    decoration: BoxDecoration(
                                                      color: isDark
                                                          ? AppColors
                                                                .darkCardElevated
                                                          : AppColors
                                                                .lightBackground,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            4.0,
                                                          ),
                                                      border: Border.all(
                                                        color:
                                                            (isDark
                                                                    ? AppColors
                                                                          .darkBorder
                                                                    : AppColors
                                                                          .lightBorder)
                                                                .withValues(
                                                                  alpha: 0.6,
                                                                ),
                                                        width: 0.8,
                                                      ),
                                                    ),
                                                    child: Row(
                                                      children: [
                                                        if (canViewFinancials) ...[
                                                          Expanded(
                                                            child: Column(
                                                              crossAxisAlignment:
                                                                  CrossAxisAlignment
                                                                      .start,
                                                              children: [
                                                                Text(
                                                                  AppStrings
                                                                      .financialCommitment,
                                                                  style: TextStyle(
                                                                    fontSize: 11,
                                                                    letterSpacing:
                                                                        0.8,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w700,
                                                                    color: isDark
                                                                        ? AppColors
                                                                              .textLightMuted
                                                                        : AppColors
                                                                              .textDarkMuted,
                                                                  ),
                                                                ),
                                                                const SizedBox(
                                                                  height: 3,
                                                                ),
                                                                Text(
                                                                  '${p['spent']} / ${p['budget']}',
                                                                  style: TextStyle(
                                                                    fontSize: 13,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w700,
                                                                    color: isDark
                                                                        ? AppColors
                                                                              .textLightPrimary
                                                                        : AppColors
                                                                              .textDarkPrimary,
                                                                  ),
                                                                ),
                                                              ],
                                                            ),
                                                          ),
                                                          Container(
                                                            height: 28,
                                                            width: 0.8,
                                                            color: isDark
                                                                ? AppColors
                                                                      .darkBorder
                                                                : AppColors
                                                                      .lightBorder,
                                                          ),
                                                          const SizedBox(
                                                            width: 14,
                                                          ),
                                                        ],
                                                        Expanded(
                                                          child: Column(
                                                            crossAxisAlignment:
                                                                CrossAxisAlignment
                                                                    .start,
                                                            children: [
                                                              Text(
                                                                'PROJECT LEAD & SITE',
                                                                style: TextStyle(
                                                                  fontSize: 11,
                                                                  letterSpacing:
                                                                      0.8,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w700,
                                                                  color: isDark
                                                                      ? AppColors
                                                                            .textLightMuted
                                                                      : AppColors
                                                                            .textDarkMuted,
                                                                ),
                                                              ),
                                                              const SizedBox(
                                                                height: 3,
                                                              ),
                                                              Text(
                                                                '${p['pm']} • ${p['supervisor']}',
                                                                style:
                                                                    AppTypography.bodySmall(
                                                                      isDark,
                                                                    ).copyWith(
                                                                      fontWeight:
                                                                          FontWeight
                                                                              .w600,
                                                                    ),
                                                                overflow:
                                                                    TextOverflow
                                                                        .ellipsis,
                                                              ),
                                                            ],
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                  // Project Billing & Invoices (QR Payment Mapped)
                                                  Builder(
                                                    builder: (context) {
                                                      final projId =
                                                          p['id']?.toString() ??
                                                          '';
                                                      final allInvoices =
                                                          StorageService.getInvoices();
                                                      final mappedInvoices = allInvoices.where((
                                                        inv,
                                                      ) {
                                                        if (projId.isNotEmpty &&
                                                            inv['projectId'] ==
                                                                projId) {
                                                          return true;
                                                        }
                                                        if (inv['project'] !=
                                                                null &&
                                                            inv['project']
                                                                    .toString()
                                                                    .toLowerCase() ==
                                                                projectName
                                                                    .toLowerCase()) {
                                                          return true;
                                                        }
                                                        return false;
                                                      }).toList();

                                                      if (mappedInvoices
                                                          .isEmpty) {
                                                        final canManageBilling =
                                                            AppPermissions.canManageAccounts(
                                                              currentRole,
                                                              user: currentUser,
                                                            );
                                                        return Padding(
                                                          padding:
                                                              const EdgeInsets.only(
                                                                top: 12,
                                                                bottom: 8,
                                                              ),
                                                          child: Container(
                                                            width:
                                                                double.infinity,
                                                            padding:
                                                                const EdgeInsets.symmetric(
                                                                  horizontal:
                                                                      14,
                                                                  vertical: 16,
                                                                ),
                                                            decoration: BoxDecoration(
                                                              color: isDark
                                                                  ? AppColors
                                                                        .darkCardElevated
                                                                  : AppColors
                                                                        .lightBackground,
                                                              borderRadius:
                                                                  BorderRadius.circular(
                                                                    6.0,
                                                                  ),
                                                              border: Border.all(
                                                                color:
                                                                    (isDark
                                                                            ? AppColors.darkBorder
                                                                            : AppColors.lightBorder)
                                                                        .withValues(
                                                                          alpha:
                                                                              0.6,
                                                                        ),
                                                                width: 0.8,
                                                              ),
                                                            ),
                                                            child: Column(
                                                              children: [
                                                                Icon(
                                                                  Icons
                                                                      .receipt_long_outlined,
                                                                  size: 24,
                                                                  color: isDark
                                                                      ? AppColors
                                                                            .textLightMuted
                                                                      : AppColors
                                                                            .textDarkMuted,
                                                                ),
                                                                const SizedBox(
                                                                  height: 8,
                                                                ),
                                                                Text(
                                                                  AppStrings.tr(
                                                                    'No bills or invoices linked yet.',
                                                                  ),
                                                                  textAlign:
                                                                      TextAlign
                                                                          .center,
                                                                  style: TextStyle(
                                                                    fontSize:
                                                                        12.5,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w600,
                                                                    color:
                                                                        isDark
                                                                        ? AppColors
                                                                              .textLightSecondary
                                                                        : AppColors
                                                                              .textDarkSecondary,
                                                                  ),
                                                                ),
                                                                if (canManageBilling) ...[
                                                                  const SizedBox(
                                                                    height: 12,
                                                                  ),
                                                                  FilledButton.icon(
                                                                    onPressed: () =>
                                                                        MobileActionSheets.showCreateInvoiceSheet(
                                                                          context,
                                                                        ),
                                                                    style: AppSizes.compactElevatedStyle(
                                                                      backgroundColor:
                                                                          AppColors
                                                                              .brandPeach,
                                                                      foregroundColor:
                                                                          Colors
                                                                              .black,
                                                                    ),
                                                                    icon: const Icon(
                                                                      Icons
                                                                          .add_rounded,
                                                                      size: 18,
                                                                    ),
                                                                    label: Text(
                                                                      AppStrings.tr(
                                                                        'New Invoice',
                                                                      ),
                                                                    ),
                                                                  ),
                                                                ],
                                                              ],
                                                            ),
                                                          ),
                                                        );
                                                      }

                                                      final latestInv =
                                                          mappedInvoices.first;
                                                      final invStatus =
                                                          latestInv['status']
                                                              as String? ??
                                                          'Pending';
                                                      final isSettled =
                                                          invStatus
                                                                  .toLowerCase() ==
                                                              'settled' ||
                                                          invStatus
                                                                  .toLowerCase() ==
                                                              'paid';
                                                      final statusColor =
                                                          isSettled
                                                          ? AppColors.success
                                                          : AppColors.warning;
                                                      final invAmount =
                                                          latestInv['amount']
                                                              as String? ??
                                                          '';
                                                      final invTitle =
                                                          latestInv['title']
                                                              as String? ??
                                                          'Milestone Billing';

                                                      return Padding(
                                                        padding:
                                                            const EdgeInsets.only(
                                                              bottom: 12,
                                                            ),
                                                        child: Container(
                                                          padding:
                                                              const EdgeInsets.symmetric(
                                                                horizontal: 12,
                                                                vertical: 9,
                                                              ),
                                                          decoration: BoxDecoration(
                                                            color: isDark
                                                                ? AppColors
                                                                      .darkCardElevated
                                                                : AppColors
                                                                      .lightBackground,
                                                            borderRadius:
                                                                BorderRadius.circular(
                                                                  4.0,
                                                                ),
                                                            border: Border.all(
                                                              color:
                                                                  (isDark
                                                                          ? AppColors.darkBorder
                                                                          : AppColors.lightBorder)
                                                                      .withValues(
                                                                        alpha:
                                                                            0.7,
                                                                      ),
                                                              width: 0.8,
                                                            ),
                                                          ),
                                                          child: Row(
                                                            children: [
                                                              const Icon(
                                                                Icons
                                                                    .receipt_long_rounded,
                                                                size: 16,
                                                                color: AppColors
                                                                    .brandPeach,
                                                              ),
                                                              const SizedBox(
                                                                width: 8,
                                                              ),
                                                              Expanded(
                                                                child: Column(
                                                                  crossAxisAlignment:
                                                                      CrossAxisAlignment
                                                                          .start,
                                                                  children: [
                                                                    Text(
                                                                      invTitle,
                                                                      style: const TextStyle(
                                                                        fontSize:
                                                                            12,
                                                                        fontWeight:
                                                                            FontWeight.w700,
                                                                      ),
                                                                      maxLines:
                                                                          1,
                                                                      overflow:
                                                                          TextOverflow
                                                                              .ellipsis,
                                                                    ),
                                                                    const SizedBox(
                                                                      height: 2,
                                                                    ),
                                                                    Text(
                                                                      '$invAmount • Status: $invStatus',
                                                                      style: TextStyle(
                                                                        fontSize: 11,
                                                                        fontWeight:
                                                                            FontWeight.w600,
                                                                        color:
                                                                            statusColor,
                                                                      ),
                                                                    ),
                                                                  ],
                                                                ),
                                                              ),
                                                            ],
                                                          ),
                                                        ),
                                                      );
                                                    },
                                                  ),
                                                ],
                                                // Site Photos & Inspection Gallery
                                                if (activeTab == 'photos')
                                                  Builder(
                                                    builder: (context) {
                                                      final photosRaw =
                                                          (p['photos']
                                                              as List?) ??
                                                          [];
                                                      final photos = photosRaw
                                                          .map(
                                                            (ph) =>
                                                                Map<
                                                                  String,
                                                                  dynamic
                                                                >.from(
                                                                  ph as Map,
                                                                ),
                                                          )
                                                          .toList();

                                                      return Column(
                                                        crossAxisAlignment:
                                                            CrossAxisAlignment
                                                                .start,
                                                        children: [
                                                          SizedBox(
                                                            width:
                                                                double.infinity,
                                                            child: Wrap(
                                                              alignment:
                                                                  WrapAlignment
                                                                      .spaceBetween,
                                                              crossAxisAlignment:
                                                                  WrapCrossAlignment
                                                                      .center,
                                                              spacing: 8,
                                                              runSpacing: 6,
                                                              children: [
                                                                Row(
                                                                  mainAxisSize:
                                                                      MainAxisSize
                                                                          .min,
                                                                  children: [
                                                                    const Icon(
                                                                      Icons
                                                                          .photo_camera_rounded,
                                                                      size: 14,
                                                                      color: AppColors
                                                                          .brandPeach,
                                                                    ),
                                                                    const SizedBox(
                                                                      width: 6,
                                                                    ),
                                                                    Text(
                                                                      'SITE PHOTOS',
                                                                      style: TextStyle(
                                                                        fontSize:
                                                                            11.5,
                                                                        letterSpacing:
                                                                            0.8,
                                                                        fontWeight:
                                                                            FontWeight.w700,
                                                                        color:
                                                                            isDark
                                                                            ? AppColors.textLightMuted
                                                                            : AppColors.textDarkMuted,
                                                                      ),
                                                                    ),
                                                                    const SizedBox(
                                                                      width: 8,
                                                                    ),
                                                                    Container(
                                                                      padding: const EdgeInsets.symmetric(
                                                                        horizontal:
                                                                            6,
                                                                        vertical:
                                                                            1.5,
                                                                      ),
                                                                      decoration: BoxDecoration(
                                                                        color: AppColors.brandPeach.withValues(
                                                                          alpha:
                                                                              isDark
                                                                              ? 0.22
                                                                              : 0.14,
                                                                        ),
                                                                        borderRadius:
                                                                            BorderRadius.circular(
                                                                              4.0,
                                                                            ),
                                                                      ),
                                                                      child: Text(
                                                                        '${photos.length}',
                                                                        style: const TextStyle(
                                                                          fontSize: 11,
                                                                          fontWeight:
                                                                              FontWeight.w700,
                                                                          color:
                                                                              AppColors.brandPeach,
                                                                        ),
                                                                      ),
                                                                    ),
                                                                  ],
                                                                ),
                                                                if (canAddPhotos)
                                                                  InstantPressFeedback(
                                                                    child: FilledButton.icon(
                                                                      onPressed: () =>
                                                                          _takeSitePhoto(
                                                                            rawIndex,
                                                                          ),
                                                                      icon: const Icon(
                                                                        Icons
                                                                            .add_a_photo_outlined,
                                                                        size:
                                                                            16,
                                                                      ),
                                                                      label: Text(
                                                                        AppStrings.tr(
                                                                          'Take Site Photo',
                                                                        ),
                                                                        style: const TextStyle(
                                                                          fontSize:
                                                                              12.5,
                                                                          fontWeight:
                                                                              FontWeight.w700,
                                                                        ),
                                                                      ),
                                                                      style: AppSizes.compactElevatedStyle(
                                                                        backgroundColor:
                                                                            AppColors.brandPeach,
                                                                        foregroundColor:
                                                                            Colors.black,
                                                                        padding: const EdgeInsets.symmetric(
                                                                          horizontal:
                                                                              14,
                                                                        ),
                                                                      ),
                                                                    ),
                                                                  ),
                                                              ],
                                                            ),
                                                          ),
                                                          const SizedBox(
                                                            height: 8,
                                                          ),
                                                          if (photos.isNotEmpty)
                                                            SizedBox(
                                                              height: 76,
                                                              child: ListView.separated(
                                                                scrollDirection:
                                                                    Axis.horizontal,
                                                                itemCount:
                                                                    photos
                                                                        .length,
                                                                separatorBuilder:
                                                                    (
                                                                      context,
                                                                      idx,
                                                                    ) =>
                                                                        const SizedBox(
                                                                          width:
                                                                              8,
                                                                        ),
                                                                itemBuilder: (context, photoIdx) {
                                                                  final photo =
                                                                      photos[photoIdx];
                                                                  final title =
                                                                      (photo['title']
                                                                          as String?) ??
                                                                      'Site Photo';
                                                                  final tag =
                                                                      (photo['tag']
                                                                          as String?) ??
                                                                      'Site';
                                                                  final time =
                                                                      (photo['timestamp']
                                                                          as String?) ??
                                                                      '';

                                                                  return InstantPressFeedback(
                                                                    child: InkWell(
                                                                      borderRadius:
                                                                          BorderRadius.circular(
                                                                            4.0,
                                                                          ),
                                                                      onTap: () {
                                                                        ProjectPhotoViewerDialog.show(
                                                                          context,
                                                                          photo:
                                                                              photo,
                                                                          projectName:
                                                                              projectName,
                                                                          projectAccent:
                                                                              projectAccent,
                                                                          canDelete:
                                                                              canAddPhotos,
                                                                          onDelete: () => _deleteSitePhoto(
                                                                            rawIndex,
                                                                            photoIdx,
                                                                          ),
                                                                        );
                                                                      },
                                                                      child: Container(
                                                                        width:
                                                                            175,
                                                                        padding:
                                                                            const EdgeInsets.all(
                                                                              8,
                                                                            ),
                                                                        decoration: BoxDecoration(
                                                                          color:
                                                                              isDark
                                                                              ? AppColors.darkCardElevated
                                                                              : AppColors.lightBackground,
                                                                          borderRadius: BorderRadius.circular(
                                                                            4.0,
                                                                          ),
                                                                          border: Border.all(
                                                                            color: (isDark ? AppColors.darkBorder : AppColors.lightBorder).withValues(
                                                                              alpha: 0.8,
                                                                            ),
                                                                            width:
                                                                                0.8,
                                                                          ),
                                                                        ),
                                                                        child: Row(
                                                                          children: [
                                                                            Container(
                                                                              width: 36,
                                                                              height: double.infinity,
                                                                              decoration: BoxDecoration(
                                                                                color: projectAccent.withValues(alpha: isDark ? 0.2 : 0.12),
                                                                                borderRadius: BorderRadius.circular(4.0),
                                                                                border: Border.all(color: projectAccent.withValues(alpha: 0.4), width: 0.6),
                                                                              ),
                                                                              child: (photo['imagePath'] != null && !kIsWeb && File(photo['imagePath'] as String).existsSync())
                                                                                  ? ClipRRect(
                                                                                      borderRadius: BorderRadius.circular(4.0),
                                                                                      child: Image.file(File(photo['imagePath'] as String), width: 36, height: double.infinity, fit: BoxFit.cover),
                                                                                    )
                                                                                  : (((photo['downloadUrl'] ?? photo['imageUrl']) != null && ((photo['downloadUrl'] ?? photo['imageUrl']) as String).isNotEmpty))
                                                                                  ? ClipRRect(
                                                                                      borderRadius: BorderRadius.circular(4.0),
                                                                                      child: CloudNetworkImage(
                                                                                        url: (photo['downloadUrl'] ?? photo['imageUrl']) as String,
                                                                                        width: 36,
                                                                                        height: double.infinity,
                                                                                        fit: BoxFit.cover,
                                                                                        errorBuilder: (_, _, _) => Icon(Icons.camera_alt_rounded, size: 16, color: projectAccent),
                                                                                      ),
                                                                                    )
                                                                                  : Icon(Icons.camera_alt_rounded, size: 16, color: projectAccent),
                                                                            ),
                                                                            const SizedBox(
                                                                              width: 8,
                                                                            ),
                                                                            Expanded(
                                                                              child: Column(
                                                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                                                mainAxisAlignment: MainAxisAlignment.center,
                                                                                children: [
                                                                                  Text(
                                                                                    tag.toUpperCase(),
                                                                                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: projectAccent, letterSpacing: 0.4),
                                                                                    maxLines: 1,
                                                                                    overflow: TextOverflow.ellipsis,
                                                                                  ),
                                                                                  const SizedBox(height: 2),
                                                                                  Text(
                                                                                    title,
                                                                                    style: TextStyle(
                                                                                      fontSize: 11,
                                                                                      fontWeight: FontWeight.w600,
                                                                                      color: isDark ? AppColors.textLightPrimary : AppColors.textDarkPrimary,
                                                                                    ),
                                                                                    maxLines: 1,
                                                                                    overflow: TextOverflow.ellipsis,
                                                                                  ),
                                                                                  if (time.isNotEmpty) ...[
                                                                                    const SizedBox(height: 2),
                                                                                    Text(
                                                                                      time,
                                                                                      style: TextStyle(
                                                                                        fontSize: 11,
                                                                                        fontWeight: FontWeight.w600,
                                                                                        color: isDark ? AppColors.textLightMuted : AppColors.textDarkMuted,
                                                                                      ),
                                                                                      maxLines: 1,
                                                                                      overflow: TextOverflow.ellipsis,
                                                                                    ),
                                                                                  ],
                                                                                ],
                                                                              ),
                                                                            ),
                                                                          ],
                                                                        ),
                                                                      ),
                                                                    ),
                                                                  );
                                                                },
                                                              ),
                                                            )
                                                          else
                                                            Container(
                                                              width: double
                                                                  .infinity,
                                                              padding:
                                                                  const EdgeInsets.symmetric(
                                                                    horizontal:
                                                                        12,
                                                                    vertical:
                                                                        10,
                                                                  ),
                                                              decoration: BoxDecoration(
                                                                color: isDark
                                                                    ? AppColors
                                                                          .darkCardElevated
                                                                          .withValues(
                                                                            alpha:
                                                                                0.5,
                                                                          )
                                                                    : AppColors
                                                                          .lightBackground
                                                                          .withValues(
                                                                            alpha:
                                                                                0.5,
                                                                          ),
                                                                borderRadius:
                                                                    BorderRadius.circular(
                                                                      4.0,
                                                                    ),
                                                                border: Border.all(
                                                                  color:
                                                                      (isDark
                                                                              ? AppColors.darkBorder
                                                                              : AppColors.lightBorder)
                                                                          .withValues(
                                                                            alpha:
                                                                                0.5,
                                                                          ),
                                                                  width: 0.8,
                                                                ),
                                                              ),
                                                              child:
                                                                  canAddPhotos
                                                                  ? InkWell(
                                                                      onTap: () =>
                                                                          _takeSitePhoto(
                                                                            rawIndex,
                                                                          ),
                                                                      child: Row(
                                                                        mainAxisAlignment:
                                                                            MainAxisAlignment.center,
                                                                        children: [
                                                                          const Icon(
                                                                            Icons.add_a_photo_outlined,
                                                                            size:
                                                                                14,
                                                                            color:
                                                                                AppColors.brandPeach,
                                                                          ),
                                                                          const SizedBox(
                                                                            width:
                                                                                8,
                                                                          ),
                                                                          Flexible(
                                                                            child: Text(
                                                                              AppStrings.tr(
                                                                                'No photos yet. Tap below to take your first site photo.',
                                                                              ),
                                                                              maxLines: 2,
                                                                              overflow: TextOverflow.ellipsis,
                                                                              style: const TextStyle(
                                                                                fontSize: 12,
                                                                                fontWeight: FontWeight.w600,
                                                                                color: AppColors.brandPeach,
                                                                              ),
                                                                            ),
                                                                          ),
                                                                        ],
                                                                      ),
                                                                    )
                                                                  : Row(
                                                                      children: [
                                                                        Icon(
                                                                          Icons
                                                                              .photo_camera_outlined,
                                                                          size:
                                                                              13,
                                                                          color:
                                                                              isDark
                                                                              ? AppColors.textLightMuted
                                                                              : AppColors.textDarkMuted,
                                                                        ),
                                                                        const SizedBox(
                                                                          width:
                                                                              8,
                                                                        ),
                                                                        Flexible(
                                                                          child: Text(
                                                                            'No site inspection photos recorded yet.',
                                                                            maxLines:
                                                                                2,
                                                                            overflow:
                                                                                TextOverflow.ellipsis,
                                                                            style: TextStyle(
                                                                              fontSize: 11,
                                                                              fontWeight: FontWeight.w500,
                                                                              fontStyle: FontStyle.italic,
                                                                              color: isDark ? AppColors.textLightMuted : AppColors.textDarkMuted,
                                                                            ),
                                                                          ),
                                                                        ),
                                                                      ],
                                                                    ),
                                                            ),
                                                        ],
                                                      );
                                                    },
                                                  ),
                                                // Architectural Design Deliverables (CAD, 3D Renders, BOQ, Mood Boards)
                                                if (activeTab == 'files')
                                                  Builder(
                                                    builder: (context) {
                                                      final assets =
                                                          _mergedDesignAssetsForProject(
                                                            p,
                                                          );

                                                      return Column(
                                                        crossAxisAlignment:
                                                            CrossAxisAlignment
                                                                .start,
                                                        children: [
                                                          SizedBox(
                                                            width:
                                                                double.infinity,
                                                            child: Wrap(
                                                              alignment:
                                                                  WrapAlignment
                                                                      .spaceBetween,
                                                              crossAxisAlignment:
                                                                  WrapCrossAlignment
                                                                      .center,
                                                              spacing: 8,
                                                              runSpacing: 6,
                                                              children: [
                                                                Row(
                                                                  mainAxisSize:
                                                                      MainAxisSize
                                                                          .min,
                                                                  children: [
                                                                    Icon(
                                                                      Icons
                                                                          .architecture_rounded,
                                                                      size: 14,
                                                                      color:
                                                                          projectAccent,
                                                                    ),
                                                                    const SizedBox(
                                                                      width: 6,
                                                                    ),
                                                                    Flexible(
                                                                      child: Column(
                                                                        crossAxisAlignment:
                                                                            CrossAxisAlignment.start,
                                                                        mainAxisSize:
                                                                            MainAxisSize.min,
                                                                        children: [
                                                                          Text(
                                                                            AppStrings.tr(
                                                                              'Drawings & Renders',
                                                                            ).toUpperCase(),
                                                                            maxLines:
                                                                                1,
                                                                            overflow:
                                                                                TextOverflow.ellipsis,
                                                                            style: TextStyle(
                                                                              fontSize: 11.5,
                                                                              letterSpacing: 0.6,
                                                                              fontWeight: FontWeight.w700,
                                                                              color: isDark ? AppColors.textLightMuted : AppColors.textDarkMuted,
                                                                            ),
                                                                          ),
                                                                          Text(
                                                                            AppStrings.tr(
                                                                              'Drawings, 3D views & PDFs',
                                                                            ),
                                                                            maxLines:
                                                                                1,
                                                                            overflow:
                                                                                TextOverflow.ellipsis,
                                                                            style: TextStyle(
                                                                              fontSize: 11,
                                                                              color: isDark ? AppColors.textLightSecondary : AppColors.textDarkSecondary,
                                                                            ),
                                                                          ),
                                                                        ],
                                                                      ),
                                                                    ),
                                                                    const SizedBox(
                                                                      width: 8,
                                                                    ),
                                                                    Container(
                                                                      padding: const EdgeInsets.symmetric(
                                                                        horizontal:
                                                                            6,
                                                                        vertical:
                                                                            1.5,
                                                                      ),
                                                                      decoration: BoxDecoration(
                                                                        color: projectAccent.withValues(
                                                                          alpha:
                                                                              isDark
                                                                              ? 0.22
                                                                              : 0.14,
                                                                        ),
                                                                        borderRadius:
                                                                            BorderRadius.circular(
                                                                              4.0,
                                                                            ),
                                                                      ),
                                                                      child: Text(
                                                                        '${assets.length}',
                                                                        style: TextStyle(
                                                                          fontSize: 11,
                                                                          fontWeight:
                                                                              FontWeight.w700,
                                                                          color:
                                                                              projectAccent,
                                                                        ),
                                                                      ),
                                                                    ),
                                                                  ],
                                                                ),
                                                                if (canManageDesignAssets)
                                                                  Wrap(
                                                                    spacing: 6,
                                                                    runSpacing:
                                                                        6,
                                                                    children: [
                                                                      InstantPressFeedback(
                                                                        child: OutlinedButton.icon(
                                                                          onPressed: () => _openUploadDesignAsset(
                                                                            rawIndex,
                                                                          ),
                                                                          icon: const Icon(
                                                                            Icons.cloud_upload_outlined,
                                                                            size:
                                                                                14,
                                                                            color:
                                                                                AppColors.brandPeach,
                                                                          ),
                                                                          label: Text(
                                                                            AppStrings.tr(
                                                                              'Upload Drawing',
                                                                            ),
                                                                            style: const TextStyle(
                                                                              fontSize: AppSizes.compactButtonFontSize,
                                                                              fontWeight: FontWeight.w700,
                                                                              color: AppColors.brandPeach,
                                                                            ),
                                                                          ),
                                                                          style: AppSizes.compactOutlinedStyle(
                                                                            foregroundColor:
                                                                                AppColors.brandPeach,
                                                                            borderColor: AppColors.brandPeach.withValues(
                                                                              alpha: 0.7,
                                                                            ),
                                                                          ),
                                                                        ),
                                                                      ),
                                                                    ],
                                                                  ),
                                                              ],
                                                            ),
                                                          ),
                                                          const SizedBox(
                                                            height: 8,
                                                          ),
                                                          if (assets.isNotEmpty)
                                                            SizedBox(
                                                              height: 82,
                                                              child: ListView.separated(
                                                                scrollDirection:
                                                                    Axis.horizontal,
                                                                itemCount:
                                                                    assets
                                                                        .length,
                                                                separatorBuilder:
                                                                    (
                                                                      context,
                                                                      idx,
                                                                    ) => const SizedBox(
                                                                      width: 10,
                                                                    ),
                                                                itemBuilder: (context, assetIdx) {
                                                                  final asset =
                                                                      assets[assetIdx];
                                                                  final assetTitle =
                                                                      (asset['title']
                                                                          as String?) ??
                                                                      'Design Asset';
                                                                  final assetType =
                                                                      (asset['type']
                                                                          as String?) ??
                                                                      'CAD Drawing';
                                                                  final assetFormat =
                                                                      (asset['format']
                                                                          as String?) ??
                                                                      '.DWG';
                                                                  final assetVersion =
                                                                      (asset['version']
                                                                          as String?) ??
                                                                      'v1.0';
                                                                  final assetStatus =
                                                                      (asset['status']
                                                                          as String?) ??
                                                                      'Under Client Review';

                                                                  IconData
                                                                  typeIcon = Icons
                                                                      .architecture_rounded;
                                                                  final lowerType =
                                                                      assetType
                                                                          .toLowerCase();
                                                                  if (lowerType
                                                                          .contains(
                                                                            'render',
                                                                          ) ||
                                                                      lowerType
                                                                          .contains(
                                                                            '3d',
                                                                          ) ||
                                                                      lowerType
                                                                          .contains(
                                                                            'max',
                                                                          )) {
                                                                    typeIcon = Icons
                                                                        .view_in_ar_rounded;
                                                                  } else if (lowerType
                                                                          .contains(
                                                                            'boq',
                                                                          ) ||
                                                                      lowerType
                                                                          .contains(
                                                                            'material',
                                                                          ) ||
                                                                      lowerType
                                                                          .contains(
                                                                            'spec',
                                                                          )) {
                                                                    typeIcon = Icons
                                                                        .table_chart_rounded;
                                                                  } else if (lowerType
                                                                          .contains(
                                                                            'mood',
                                                                          ) ||
                                                                      lowerType
                                                                          .contains(
                                                                            'board',
                                                                          )) {
                                                                    typeIcon = Icons
                                                                        .palette_rounded;
                                                                  }

                                                                  Color
                                                                  statusColor =
                                                                      AppColors
                                                                          .brandPeach;
                                                                  if (assetStatus
                                                                      .toLowerCase()
                                                                      .contains(
                                                                        'approv',
                                                                      )) {
                                                                    statusColor =
                                                                        AppColors
                                                                            .success;
                                                                  } else if (assetStatus
                                                                      .toLowerCase()
                                                                      .contains(
                                                                        'revis',
                                                                      )) {
                                                                    statusColor =
                                                                        AppColors
                                                                            .error;
                                                                  }

                                                                  return InstantPressFeedback(
                                                                    child: InkWell(
                                                                      borderRadius:
                                                                          BorderRadius.circular(
                                                                            4.0,
                                                                          ),
                                                                      onTap: () {
                                                                        DesignAssetViewerDialog.show(
                                                                          context,
                                                                          asset:
                                                                              asset,
                                                                          projectName:
                                                                              projectName,
                                                                          projectAccent:
                                                                              projectAccent,
                                                                          canManage:
                                                                              canManageDesignAssets,
                                                                          canDelete:
                                                                              canManageDesignAssets,
                                                                          onDelete: () => _deleteDesignAsset(
                                                                            rawIndex,
                                                                            assetIdx,
                                                                            asset:
                                                                                asset,
                                                                          ),
                                                                          onStatusChanged: (newSt) => _updateDesignAssetStatus(
                                                                            rawIndex,
                                                                            assetIdx,
                                                                            newSt,
                                                                            asset:
                                                                                asset,
                                                                          ),
                                                                        );
                                                                      },
                                                                      child: Container(
                                                                        width:
                                                                            205,
                                                                        padding:
                                                                            const EdgeInsets.all(
                                                                              9,
                                                                            ),
                                                                        decoration: BoxDecoration(
                                                                          color:
                                                                              isDark
                                                                              ? AppColors.darkCardElevated
                                                                              : AppColors.lightBackground,
                                                                          borderRadius: BorderRadius.circular(
                                                                            4.0,
                                                                          ),
                                                                          border: Border.all(
                                                                            color: (isDark ? AppColors.darkBorder : AppColors.lightBorder).withValues(
                                                                              alpha: 0.8,
                                                                            ),
                                                                            width:
                                                                                0.8,
                                                                          ),
                                                                        ),
                                                                        child: Row(
                                                                          children: [
                                                                            Container(
                                                                              width: 38,
                                                                              height: double.infinity,
                                                                              decoration: BoxDecoration(
                                                                                color: projectAccent.withValues(alpha: isDark ? 0.2 : 0.12),
                                                                                borderRadius: BorderRadius.circular(4.0),
                                                                                border: Border.all(color: projectAccent.withValues(alpha: 0.4), width: 0.6),
                                                                              ),
                                                                              child: Center(
                                                                                child: Icon(typeIcon, size: 18, color: projectAccent),
                                                                              ),
                                                                            ),
                                                                            const SizedBox(
                                                                              width: 8,
                                                                            ),
                                                                            Expanded(
                                                                              child: Column(
                                                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                                                mainAxisAlignment: MainAxisAlignment.center,
                                                                                children: [
                                                                                  Row(
                                                                                    children: [
                                                                                      Flexible(
                                                                                        child: Container(
                                                                                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                                                                          decoration: BoxDecoration(
                                                                                            color: projectAccent.withValues(alpha: isDark ? 0.25 : 0.15),
                                                                                            borderRadius: BorderRadius.circular(4.0),
                                                                                          ),
                                                                                          child: Text(
                                                                                            assetFormat,
                                                                                            maxLines: 1,
                                                                                            overflow: TextOverflow.ellipsis,
                                                                                            style: TextStyle(
                                                                                              fontSize: 11,
                                                                                              fontWeight: FontWeight.w800,
                                                                                              color: projectAccent,
                                                                                              letterSpacing: 0.4,
                                                                                            ),
                                                                                          ),
                                                                                        ),
                                                                                      ),
                                                                                      const SizedBox(width: 4),
                                                                                      Text(
                                                                                        assetVersion,
                                                                                        style: TextStyle(
                                                                                          fontSize: 11,
                                                                                          fontWeight: FontWeight.w600,
                                                                                          color: isDark ? AppColors.textLightMuted : AppColors.textDarkMuted,
                                                                                        ),
                                                                                      ),
                                                                                    ],
                                                                                  ),
                                                                                  const SizedBox(height: 2),
                                                                                  Text(
                                                                                    assetTitle,
                                                                                    style: TextStyle(
                                                                                      fontSize: 11,
                                                                                      fontWeight: FontWeight.w600,
                                                                                      color: isDark ? AppColors.textLightPrimary : AppColors.textDarkPrimary,
                                                                                    ),
                                                                                    maxLines: 1,
                                                                                    overflow: TextOverflow.ellipsis,
                                                                                  ),
                                                                                  const SizedBox(height: 2),
                                                                                  Row(
                                                                                    children: [
                                                                                      Container(
                                                                                        width: 5,
                                                                                        height: 5,
                                                                                        decoration: BoxDecoration(color: statusColor, shape: BoxShape.circle),
                                                                                      ),
                                                                                      const SizedBox(width: 4),
                                                                                      Expanded(
                                                                                        child: Text(
                                                                                          assetStatus,
                                                                                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: statusColor),
                                                                                          maxLines: 1,
                                                                                          overflow: TextOverflow.ellipsis,
                                                                                        ),
                                                                                      ),
                                                                                    ],
                                                                                  ),
                                                                                ],
                                                                              ),
                                                                            ),
                                                                          ],
                                                                        ),
                                                                      ),
                                                                    ),
                                                                  );
                                                                },
                                                              ),
                                                            )
                                                          else
                                                            Container(
                                                              width: double
                                                                  .infinity,
                                                              padding:
                                                                  const EdgeInsets.symmetric(
                                                                    vertical:
                                                                        10,
                                                                    horizontal:
                                                                        12,
                                                                  ),
                                                              decoration: BoxDecoration(
                                                                color: isDark
                                                                    ? AppColors
                                                                          .darkCardElevated
                                                                    : AppColors
                                                                          .lightBackground,
                                                                borderRadius:
                                                                    BorderRadius.circular(
                                                                      4.0,
                                                                    ),
                                                                border: Border.all(
                                                                  color:
                                                                      (isDark
                                                                              ? AppColors.darkBorder
                                                                              : AppColors.lightBorder)
                                                                          .withValues(
                                                                            alpha:
                                                                                0.5,
                                                                          ),
                                                                  width: 0.8,
                                                                ),
                                                              ),
                                                              child:
                                                                  canManageDesignAssets
                                                                  ? InkWell(
                                                                      onTap: () =>
                                                                          _openUploadDesignAsset(
                                                                            rawIndex,
                                                                          ),
                                                                      child: Row(
                                                                        mainAxisAlignment:
                                                                            MainAxisAlignment.center,
                                                                        children: [
                                                                          const Icon(
                                                                            Icons.cloud_upload_outlined,
                                                                            size:
                                                                                14,
                                                                            color:
                                                                                AppColors.brandPeach,
                                                                          ),
                                                                          const SizedBox(
                                                                            width:
                                                                                8,
                                                                          ),
                                                                          Flexible(
                                                                            child: Text(
                                                                              AppStrings.tr(
                                                                                'No drawings or 3D renders yet. Tap below to upload one.',
                                                                              ),
                                                                              maxLines: 2,
                                                                              overflow: TextOverflow.ellipsis,
                                                                              style: const TextStyle(
                                                                                fontSize: 12,
                                                                                fontWeight: FontWeight.w600,
                                                                                color: AppColors.brandPeach,
                                                                              ),
                                                                            ),
                                                                          ),
                                                                        ],
                                                                      ),
                                                                    )
                                                                  : Row(
                                                                      children: [
                                                                        Icon(
                                                                          Icons
                                                                              .architecture_rounded,
                                                                          size:
                                                                              13,
                                                                          color:
                                                                              isDark
                                                                              ? AppColors.textLightMuted
                                                                              : AppColors.textDarkMuted,
                                                                        ),
                                                                        const SizedBox(
                                                                          width:
                                                                              8,
                                                                        ),
                                                                        Flexible(
                                                                          child: Text(
                                                                            'No CAD drawings or 3D renders attached yet.',
                                                                            maxLines:
                                                                                2,
                                                                            overflow:
                                                                                TextOverflow.ellipsis,
                                                                            style: TextStyle(
                                                                              fontSize: 11,
                                                                              fontWeight: FontWeight.w500,
                                                                              fontStyle: FontStyle.italic,
                                                                              color: isDark ? AppColors.textLightMuted : AppColors.textDarkMuted,
                                                                            ),
                                                                          ),
                                                                        ),
                                                                      ],
                                                                    ),
                                                            ),
                                                        ],
                                                      );
                                                    },
                                                  ),
                                                if (activeTab ==
                                                    'progress') ...[
                                                  // Adaptive Progress Bar & Counter
                                                  Row(
                                                    mainAxisAlignment:
                                                        MainAxisAlignment
                                                            .spaceBetween,
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .center,
                                                    children: [
                                                      Expanded(
                                                        child: Column(
                                                          crossAxisAlignment:
                                                              CrossAxisAlignment
                                                                  .start,
                                                          children: [
                                                            Wrap(
                                                              crossAxisAlignment:
                                                                  WrapCrossAlignment
                                                                      .center,
                                                              spacing: 8,
                                                              runSpacing: 2,
                                                              children: [
                                                                Text(
                                                                  '$progressPercent% ${AppStrings.complete}',
                                                                  style: TextStyle(
                                                                    fontSize:
                                                                        13,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w700,
                                                                    color:
                                                                        projectAccent,
                                                                    letterSpacing:
                                                                        0.5,
                                                                  ),
                                                                ),
                                                                Text(
                                                                  '($doneCount of $totalCount Stages Done)',
                                                                  style: TextStyle(
                                                                    fontSize:
                                                                        11,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w600,
                                                                    color:
                                                                        isDark
                                                                        ? AppColors
                                                                              .textLightMuted
                                                                        : AppColors
                                                                              .textDarkMuted,
                                                                  ),
                                                                ),
                                                              ],
                                                            ),
                                                            const SizedBox(
                                                              height: 4,
                                                            ),
                                                            Text(
                                                              totalCount == 0
                                                                  ? 'Design & Planning phase — 0 stages added'
                                                                  : doneCount ==
                                                                        totalCount
                                                                  ? 'All milestone stages completed'
                                                                  : 'Current Stage: $activeStage',
                                                              style: AppTypography.bodySmall(isDark).copyWith(
                                                                color:
                                                                    doneCount ==
                                                                            totalCount &&
                                                                        totalCount >
                                                                            0
                                                                    ? AppColors
                                                                          .success
                                                                    : null,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w600,
                                                              ),
                                                              maxLines: 1,
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                      // Update Progress Button (Toggles stage checklist)
                                                      InstantPressFeedback(
                                                        child: OutlinedButton.icon(
                                                          onPressed: () {
                                                            setState(() {
                                                              _projects[rawIndex]['isChecklistOpen'] =
                                                                  !isChecklistOpen;
                                                            });
                                                          },
                                                          icon: Icon(
                                                            isChecklistOpen
                                                                ? Icons
                                                                      .keyboard_arrow_up_rounded
                                                                : Icons
                                                                      .checklist_rtl_rounded,
                                                            size: 16,
                                                            color:
                                                                isChecklistOpen
                                                                ? AppColors
                                                                      .brandPeach
                                                                : (isDark
                                                                      ? AppColors
                                                                            .textLightPrimary
                                                                      : AppColors
                                                                            .textDarkPrimary),
                                                          ),
                                                          label: Text(
                                                            isChecklistOpen
                                                                ? AppStrings
                                                                      .hideStages
                                                                : AppStrings
                                                                      .updateProgress,
                                                            style: TextStyle(
                                                              fontSize: 12,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w700,
                                                              color:
                                                                  isChecklistOpen
                                                                  ? AppColors
                                                                        .brandPeach
                                                                  : (isDark
                                                                        ? AppColors
                                                                              .textLightPrimary
                                                                        : AppColors
                                                                              .textDarkPrimary),
                                                            ),
                                                          ),
                                                          style: AppSizes.compactOutlinedStyle(
                                                            foregroundColor:
                                                                isChecklistOpen
                                                                ? AppColors
                                                                      .brandPeach
                                                                : (isDark
                                                                      ? AppColors
                                                                            .textLightPrimary
                                                                      : AppColors
                                                                            .textDarkPrimary),
                                                            borderColor:
                                                                isChecklistOpen
                                                                ? AppColors
                                                                      .brandPeach
                                                                : (isDark
                                                                      ? AppColors
                                                                            .darkBorder
                                                                      : AppColors
                                                                            .lightBorder),
                                                            padding:
                                                                const EdgeInsets.symmetric(
                                                                  horizontal:
                                                                      12,
                                                                ),
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                  const SizedBox(height: 10),

                                                  // Adaptive Linear Progress Indicator
                                                  ClipRRect(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          4.0,
                                                        ),
                                                    child: TweenAnimationBuilder<double>(
                                                      duration: const Duration(
                                                        milliseconds: 220,
                                                      ),
                                                      curve:
                                                          Curves.easeOutCubic,
                                                      tween: Tween<double>(
                                                        begin: 0.0,
                                                        end: progress,
                                                      ),
                                                      builder: (context, val, _) {
                                                        return LinearProgressIndicator(
                                                          value: val,
                                                          minHeight: 6,
                                                          backgroundColor:
                                                              isDark
                                                              ? AppColors
                                                                    .darkBorder
                                                              : AppColors
                                                                    .lightBorder,
                                                          valueColor:
                                                              AlwaysStoppedAnimation<
                                                                Color
                                                              >(projectAccent),
                                                        );
                                                      },
                                                    ),
                                                  ),

                                                  // Expandable Stage Checklist with 3-Line Reorder Handles
                                                  if (isChecklistOpen) ...[
                                                    const SizedBox(height: 18),
                                                    Container(
                                                      padding:
                                                          const EdgeInsets.all(
                                                            16,
                                                          ),
                                                      decoration: BoxDecoration(
                                                        color: isDark
                                                            ? AppColors
                                                                  .darkCardElevated
                                                            : AppColors
                                                                  .lightBackground,
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              4.0,
                                                            ),
                                                        border: Border.all(
                                                          color:
                                                              (isDark
                                                                      ? AppColors
                                                                            .darkBorder
                                                                      : AppColors
                                                                            .lightBorder)
                                                                  .withValues(
                                                                    alpha: 0.8,
                                                                  ),
                                                          width: 0.8,
                                                        ),
                                                      ),
                                                      child: Column(
                                                        crossAxisAlignment:
                                                            CrossAxisAlignment
                                                                .start,
                                                        children: [
                                                          Wrap(
                                                            alignment:
                                                                WrapAlignment
                                                                    .spaceBetween,
                                                            crossAxisAlignment:
                                                                WrapCrossAlignment
                                                                    .center,
                                                            spacing: 8,
                                                            runSpacing: 4,
                                                            children: [
                                                              const Text(
                                                                'PROJECT EXECUTION STAGES',
                                                                style: TextStyle(
                                                                  fontSize: 11,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w700,
                                                                  letterSpacing:
                                                                      1.0,
                                                                  color: AppColors
                                                                      .brandPeach,
                                                                ),
                                                              ),
                                                              if (stages
                                                                  .isNotEmpty)
                                                                Row(
                                                                  mainAxisSize:
                                                                      MainAxisSize
                                                                          .min,
                                                                  children: [
                                                                    Icon(
                                                                      Icons
                                                                          .reorder_rounded,
                                                                      size: 13,
                                                                      color:
                                                                          isDark
                                                                          ? AppColors.textLightMuted
                                                                          : AppColors.textDarkMuted,
                                                                    ),
                                                                    const SizedBox(
                                                                      width: 4,
                                                                    ),
                                                                    Text(
                                                                      'Drag 3-lines to reorder',
                                                                      style: TextStyle(
                                                                        fontSize: 11,
                                                                        fontWeight:
                                                                            FontWeight.w600,
                                                                        color:
                                                                            isDark
                                                                            ? AppColors.textLightMuted
                                                                            : AppColors.textDarkMuted,
                                                                      ),
                                                                    ),
                                                                  ],
                                                                ),
                                                            ],
                                                          ),
                                                          const SizedBox(
                                                            height: 12,
                                                          ),

                                                          // Reorderable List of Stages or Empty State
                                                          if (stages.isEmpty)
                                                            Padding(
                                                              padding:
                                                                  const EdgeInsets.symmetric(
                                                                    vertical:
                                                                        12,
                                                                  ),
                                                              child: Center(
                                                                child: Text(
                                                                  'No execution stages listed yet.\nAdd custom stages below to begin tracking execution progress.',
                                                                  textAlign:
                                                                      TextAlign
                                                                          .center,
                                                                  style:
                                                                      AppTypography.bodySmall(
                                                                        isDark,
                                                                      ).copyWith(
                                                                        color:
                                                                            isDark
                                                                            ? AppColors.textLightMuted
                                                                            : AppColors.textDarkMuted,
                                                                        height:
                                                                            1.4,
                                                                      ),
                                                                ),
                                                              ),
                                                            )
                                                          else
                                                            SnappyReorderableStagesList(
                                                              stages: stages,
                                                              color:
                                                                  projectAccent,
                                                              isDark: isDark,
                                                              isReadOnly:
                                                                  !canModifyStages,
                                                              onToggleStage:
                                                                  (
                                                                    stageIdx,
                                                                  ) => _toggleStage(
                                                                    rawIndex,
                                                                    stageIdx,
                                                                  ),
                                                              onRemoveStage:
                                                                  (
                                                                    stageIdx,
                                                                  ) => _removeStage(
                                                                    rawIndex,
                                                                    stageIdx,
                                                                  ),
                                                              onReorderStage:
                                                                  (
                                                                    oldIdx,
                                                                    newIdx,
                                                                  ) => _reorderStage(
                                                                    rawIndex,
                                                                    oldIdx,
                                                                    newIdx,
                                                                  ),
                                                            ),
                                                          const SizedBox(
                                                            height: 14,
                                                          ),

                                                          if (canModifyStages)
                                                            // Inline "+ Add Stage" Input Field
                                                            Row(
                                                              children: [
                                                                Expanded(
                                                                  child: SizedBox(
                                                                    height: AppSizes
                                                                        .controlBoxHeight,
                                                                    child: TextField(
                                                                      controller:
                                                                          _getController(
                                                                            rawIndex,
                                                                          ),
                                                                      keyboardType:
                                                                          TextInputType
                                                                              .text,
                                                                      textCapitalization:
                                                                          TextCapitalization
                                                                              .sentences,
                                                                      style: const TextStyle(
                                                                        fontSize:
                                                                            13,
                                                                      ),
                                                                      decoration: InputDecoration(
                                                                        hintText: '+ Add custom milestone stage...',
                                                                        hintStyle: TextStyle(
                                                                          fontSize:
                                                                              12.5,
                                                                          color:
                                                                              isDark
                                                                              ? AppColors.textLightMuted
                                                                              : AppColors.textDarkMuted,
                                                                        ),
                                                                        contentPadding: const EdgeInsets.symmetric(
                                                                          horizontal:
                                                                              12,
                                                                          vertical:
                                                                              11,
                                                                        ),
                                                                        border: OutlineInputBorder(
                                                                          borderRadius:
                                                                              AppSizes.borderRadiusMd,
                                                                          borderSide: BorderSide(
                                                                            color:
                                                                                isDark
                                                                                ? AppColors.darkBorder
                                                                                : AppColors.lightBorder,
                                                                            width:
                                                                                0.8,
                                                                          ),
                                                                        ),
                                                                      ),
                                                                      onSubmitted:
                                                                          (
                                                                            _,
                                                                          ) => _addNewStage(
                                                                            rawIndex,
                                                                          ),
                                                                    ),
                                                                  ),
                                                                ),
                                                                const SizedBox(
                                                                  width: 8,
                                                                ),
                                                                InstantPressFeedback(
                                                                  child: SizedBox(
                                                                    height: AppSizes
                                                                        .controlBoxHeight,
                                                                    child: ElevatedButton.icon(
                                                                      style: ElevatedButton.styleFrom(
                                                                        backgroundColor:
                                                                            projectAccent,
                                                                        foregroundColor:
                                                                            Colors.black,
                                                                        minimumSize: const Size(
                                                                          88,
                                                                          AppSizes
                                                                              .controlBoxHeight,
                                                                        ),
                                                                        padding: const EdgeInsets.symmetric(
                                                                          horizontal:
                                                                              16,
                                                                        ),
                                                                        shape: const RoundedRectangleBorder(
                                                                          borderRadius:
                                                                              AppSizes.borderRadiusMd,
                                                                        ),
                                                                      ),
                                                                      onPressed: () =>
                                                                          _addNewStage(
                                                                            rawIndex,
                                                                          ),
                                                                      icon: const Icon(
                                                                        Icons
                                                                            .add_rounded,
                                                                        size:
                                                                            17,
                                                                      ),
                                                                      label: Text(
                                                                        AppStrings
                                                                            .addStage,
                                                                        style: TextStyle(
                                                                          fontSize:
                                                                              13,
                                                                          fontWeight:
                                                                              FontWeight.w700,
                                                                        ),
                                                                      ),
                                                                    ),
                                                                  ),
                                                                ),
                                                              ],
                                                            ),
                                                          if (!canModifyStages)
                                                            Padding(
                                                              padding:
                                                                  const EdgeInsets.symmetric(
                                                                    vertical: 4,
                                                                  ),
                                                              child: Row(
                                                                children: [
                                                                  Icon(
                                                                    Icons
                                                                        .lock_clock_outlined,
                                                                    size: 13,
                                                                    color:
                                                                        isDark
                                                                        ? AppColors
                                                                              .textLightMuted
                                                                        : AppColors
                                                                              .textDarkMuted,
                                                                  ),
                                                                  const SizedBox(
                                                                    width: 6,
                                                                  ),
                                                                  Expanded(
                                                                    child: Text(
                                                                      'Milestone stages managed by Site Supervisors, Designers & PMs.',
                                                                      style: TextStyle(
                                                                        fontSize:
                                                                            11,
                                                                        fontStyle:
                                                                            FontStyle.italic,
                                                                        color:
                                                                            isDark
                                                                            ? AppColors.textLightMuted
                                                                            : AppColors.textDarkMuted,
                                                                      ),
                                                                    ),
                                                                  ),
                                                                ],
                                                              ),
                                                            ),
                                                        ],
                                                      ),
                                                    ),
                                                  ],

                                                  const SizedBox(height: 12),
                                                  // Bottom info bar: Handover Target
                                                  SizedBox(
                                                    width: double.infinity,
                                                    child: Wrap(
                                                      alignment: WrapAlignment
                                                          .spaceBetween,
                                                      crossAxisAlignment:
                                                          WrapCrossAlignment
                                                              .center,
                                                      spacing: 8,
                                                      runSpacing: 4,
                                                      children: [
                                                        Text(
                                                          'Handover: ${p['handover']}',
                                                          style:
                                                              AppTypography.bodySmall(
                                                                isDark,
                                                              ),
                                                        ),
                                                        Text(
                                                          totalCount == 0
                                                              ? '0 execution stages'
                                                              : '${totalCount - doneCount} stages remaining',
                                                          style:
                                                              AppTypography.bodySmall(
                                                                isDark,
                                                              ).copyWith(
                                                                color:
                                                                    projectAccent,
                                                              ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ],
                                              ],
                                            ),
                                          ),
                                          const SizedBox(height: 10),
                                          InkWell(
                                            borderRadius:
                                                AppSizes.borderRadiusMd,
                                            onTap: () {
                                              HapticFeedback.selectionClick();
                                              setState(() {
                                                _expandedProjects.remove(
                                                  projectKey,
                                                );
                                              });
                                            },
                                            child: Container(
                                              width: double.infinity,
                                              constraints: const BoxConstraints(
                                                minHeight: 40,
                                              ),
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    vertical: 9,
                                                    horizontal: 12,
                                                  ),
                                              decoration: BoxDecoration(
                                                color:
                                                    (isDark
                                                            ? Colors.white
                                                            : Colors.black)
                                                        .withValues(
                                                          alpha: 0.04,
                                                        ),
                                                borderRadius:
                                                    AppSizes.borderRadiusMd,
                                                border: Border.all(
                                                  color:
                                                      (isDark
                                                              ? AppColors
                                                                    .darkBorder
                                                              : AppColors
                                                                    .lightBorder)
                                                          .withValues(
                                                            alpha: 0.55,
                                                          ),
                                                  width: 0.8,
                                                ),
                                              ),
                                              child: Row(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                children: [
                                                  Flexible(
                                                    child: Text(
                                                      'Collapse Project Details',
                                                      style: TextStyle(
                                                        fontSize: 12.5,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        color: isDark
                                                            ? AppColors
                                                                  .textLightSecondary
                                                            : AppColors
                                                                  .textDarkSecondary,
                                                      ),
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      maxLines: 1,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 6),
                                                  Icon(
                                                    Icons.arrow_drop_up_rounded,
                                                    size: 20,
                                                    color: isDark
                                                        ? AppColors
                                                              .textLightSecondary
                                                        : AppColors
                                                              .textDarkSecondary,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  // Left signature typology accent bar (5px)
                                  Positioned(
                                    left: 0,
                                    top: 0,
                                    bottom: 0,
                                    width: 5.0,
                                    child: Container(color: projectAccent),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  void _showProjectExpandedBox(
    BuildContext context,
    Map<String, dynamic> p,
    Color projectAccent,
    Color statusColor,
    String currentStatus,
    bool isDark,
  ) {
    final projName = p['name'] as String? ?? 'Turnkey Project';
    final client = p['client'] as String? ?? 'Client';
    final location = p['location'] as String? ?? 'Site Location';
    final budget = p['budget'] as String? ?? '₹ 0';
    final spent = p['spent'] as String? ?? '₹ 0';
    final pm = p['pm'] as String? ?? 'Project Lead';
    final supervisor = p['supervisor'] as String? ?? 'Site Supervisor';
    final handover = p['handover'] as String? ?? 'TBD';
    final stages = (p['stages'] as List<dynamic>?) ?? [];
    final doneCount = stages.where((s) => s['isDone'] == true).length;
    final auth = Provider.of<AuthProvider?>(context, listen: false);
    final canViewFinancials = auth == null
        ? true
        : AppPermissions.canViewFinancials(
            auth.currentRole,
            user: auth.currentUser,
          );
    final progress = stages.isEmpty ? 0.0 : doneCount / stages.length;

    final projectInvoices = StorageService.getInvoices().where((inv) {
      if (inv['projectId'] != null && inv['projectId'] == p['id']) return true;
      if (inv['project'] != null && inv['project'] == projName) return true;
      return false;
    }).toList();

    showExpandedDetailBox(
      context: context,
      title: projName,
      subtitle: '$client • $location',
      headerIcon: Icons.apartment_rounded,
      accentColor: projectAccent,
      badgeLabel: currentStatus,
      badgeColor: statusColor,
      bodyBuilder: (dialogCtx) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DetailMetricGrid(
            isDark: isDark,
            metrics: [
              if (canViewFinancials) ...[
                DetailMetric(
                  label: 'Project Budget',
                  value: budget,
                  color: projectAccent,
                  icon: Icons.account_balance_wallet_rounded,
                ),
                DetailMetric(
                  label: 'Amount Spent',
                  value: spent,
                  icon: Icons.payments_outlined,
                ),
              ],
              DetailMetric(
                label: 'Completion',
                value:
                    '${(progress * 100).round()}% ($doneCount/${stages.length})',
                color: statusColor,
                icon: Icons.pie_chart_rounded,
              ),
              DetailMetric(
                label: 'Target Handover',
                value: handover,
                icon: Icons.event_available_rounded,
              ),
            ],
          ),
          const SizedBox(height: 16),
          DetailSectionTitle(label: 'Site & Team Assignment', isDark: isDark),
          DetailInfoRow(
            icon: Icons.engineering_rounded,
            label: 'Project Lead',
            value: pm,
            isDark: isDark,
          ),
          DetailInfoRow(
            icon: Icons.supervisor_account_rounded,
            label: 'Site Supervisor',
            value: supervisor,
            isDark: isDark,
          ),
          DetailInfoRow(
            icon: Icons.receipt_long_rounded,
            label: 'Mapped Invoices',
            value: '${projectInvoices.length} Invoice(s)',
            isDark: isDark,
          ),
          if (stages.isNotEmpty) ...[
            const SizedBox(height: 14),
            DetailSectionTitle(label: 'Execution Stages', isDark: isDark),
            ...stages.take(8).map((s) {
              final isDone = s['isDone'] == true;
              final title =
                  s['title'] as String? ?? (s['name'] as String? ?? 'Stage');
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(
                  children: [
                    Icon(
                      isDone
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      size: 15,
                      color: isDone ? AppColors.success : AppColors.brandPeach,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        title,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: isDone
                              ? FontWeight.w600
                              : FontWeight.w600,
                          decoration: isDone
                              ? TextDecoration.lineThrough
                              : null,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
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
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.brandPeach,
            foregroundColor: Colors.black,
          ),
          icon: const Icon(Icons.unfold_more_rounded, size: 15),
          label: const FittedBox(
            fit: BoxFit.scaleDown,
            child: Text('Open Full Controls', maxLines: 1),
          ),
          onPressed: () {
            Navigator.of(dialogCtx).pop();
            final projectKey =
                p['id']?.toString() ?? p['name'] as String? ?? '';
            setState(() => _expandedProjects.add(projectKey));
          },
        ),
      ],
    );
  }
}
