import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../constants/app_constants.dart';
import '../theme/app_colors.dart';
import '../utils/currency_utils.dart';
import 'backend_manager.dart';

/// Centralized local persistent storage service for Assist Interiors.
/// Backed by SharedPreferences (NSUserDefaults on iOS, Android SharedPreferences on Android,
/// and local key-value storage on desktop / web).
class StorageService {
  static SharedPreferences? _prefs;

  /// Emits whenever remote Firestore snapshot data updates local collections.
  static final ValueNotifier<int> cloudSyncNotifier = ValueNotifier<int>(0);
  static bool _isApplyingRemoteUpdate = false;

  /// True while the active session is suspended by the Proprietor — blocks all
  /// local and cloud mutations immediately.
  static bool isSessionSuspended = false;

  static const String _keyProjects = 'assist_projects_v1';
  static const String _keyTasks = 'assist_tasks_v1';
  static const String _keyVendors = 'assist_vendors_v1';
  static const String _keyInvoices = 'assist_invoices_v1';
  static const String _keyExpenses = 'assist_expenses_v1';
  static const String _keyReceipts = 'assist_receipts_v1';
  static const String _keyLeads = 'assist_leads_v1';
  static const String _keySiteLogs = 'assist_sitelogs_v1';
  static const String _keyMilestones = 'assist_milestones_v1';
  static const String _keyDesignItems = 'assist_design_items_v1';
  static const String _keyMaterialRequests = 'assist_material_requests_v1';
  static const String _keyAmendments = 'assist_amendments_v1';
  static const String _keyLabourRoll = 'assist_labour_roll_v1';
  static const String _keyCustomDropdownPrefix = 'assist_custom_dropdown_v1_';
  static const String _keyCustomDropdownRegistry =
      'assist_custom_dropdown_keys_v1';
  static const String _keyApprovedUsers = 'assist_approved_users_v1';
  static const String _keyPendingUsers = 'assist_pending_users_v1';
  static const String _keyCustomRoles = 'assist_custom_roles_v1';
  static const String _keyCurrentUserId = 'assist_current_user_id_v1';
  static const String _keyOnboardingPrefix = 'assist_onboarding_seen_v1_';
  static const String _keyPhotoRetentionMonths =
      'assist_photo_retention_months_v1';
  static const String _keyCadRetentionMonths = 'assist_cad_retention_months_v1';
  static const String _keyCleanDeliveryWipe = 'assist_clean_delivery_wiped_v3';
  static const String _keyArchivedItems = 'assist_archived_items_v1';
  static const String _keyTrashItems = 'assist_trash_items_v1';

  /// Default backend reservation period for uploaded site photos (6 months).
  static const int defaultPhotoRetentionMonths = 6;
  static const int extendedPhotoRetentionMonths = 12;
  static const List<int> supportedPhotoRetentionMonths = [6, 12];

  /// Default backend reservation period for CAD drawings & 3D renders (12 months).
  static const int defaultCadRetentionMonths = 12;
  static const List<int> supportedCadRetentionMonths = [6, 12];

  /// Initialize persistent storage engine on app boot or in tests.
  static Future<void> init([SharedPreferences? mockPrefs]) async {
    _prefs = mockPrefs ?? await SharedPreferences.getInstance();

    final hasWipedForCleanDelivery =
        _prefs?.getBool(_keyCleanDeliveryWipe) ?? false;
    if (!hasWipedForCleanDelivery) {
      await clearAll();
      await clearUsers();
      await _prefs?.setBool(_keyCleanDeliveryWipe, true);
    }

    // Populate preExistingProjects from stored projects
    final storedProjects = getProjects();
    AppConstants.preExistingProjects.clear();
    if (storedProjects.isNotEmpty) {
      for (final p in storedProjects) {
        final name = p['name'] as String?;
        if (name != null && !AppConstants.preExistingProjects.contains(name)) {
          AppConstants.preExistingProjects.add(name);
        }
      }
    }
  }

  static void _syncCollectionIfLocal(
    String collection,
    List<Map<String, dynamic>> items,
  ) {
    if (!_isApplyingRemoteUpdate) {
      unawaited(BackendManager.instance.syncCollection(collection, items));
    }
  }

  static List<Map<String, dynamic>> _readMapList(
    String key, {
    List<String> colorFields = const ['color'],
  }) {
    final raw = _prefs?.getString(key);
    if (raw == null || raw.isEmpty) return <Map<String, dynamic>>[];
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded.map((item) {
        final map = Map<String, dynamic>.from(item as Map);
        for (final field in colorFields) {
          if (map[field] is int) {
            map[field] = Color(map[field] as int);
          }
        }
        return map;
      }).toList();
    } catch (_) {
      return <Map<String, dynamic>>[];
    }
  }

  static dynamic _sanitizeForJson(dynamic value) {
    if (value is Color) {
      return value.toARGB32();
    }
    if (value is DateTime) {
      return value.toIso8601String();
    }
    if (value is Map) {
      return value.map(
        (k, v) => MapEntry(k.toString(), _sanitizeForJson(v)),
      );
    }
    if (value is List) {
      return value.map(_sanitizeForJson).toList();
    }
    return value;
  }

  static Future<void> _writeMapList(
    String key,
    List<Map<String, dynamic>> items, {
    List<String> colorFields = const ['color'],
    String label = 'items',
  }) async {
    if (isSessionSuspended &&
        !_isApplyingRemoteUpdate &&
        key != _keyApprovedUsers &&
        key != _keyPendingUsers &&
        key != _keyCustomRoles) {
      return;
    }
    try {
      final serializable = items
          .map((item) => _sanitizeForJson(item) as Map<String, dynamic>)
          .toList();
      await _prefs?.setString(key, jsonEncode(serializable));
    } catch (e) {
      debugPrint('Failed to save $label to storage: $e');
    }
  }

  // ==================== PROJECTS ====================

  /// Computes normalized completion progress (0.0..1.0) for [project] from its stages.
  static double computeProjectProgress(Map<String, dynamic> project) {
    final stages = project['stages'];
    if (stages is List && stages.isNotEmpty) {
      final doneCount = stages
          .where((s) => s is Map && s['isDone'] == true)
          .length;
      return (doneCount / stages.length).clamp(0.0, 1.0);
    }
    final raw = project['progress'];
    if (raw is num) {
      return raw > 1.0
          ? (raw / 100.0).clamp(0.0, 1.0)
          : raw.toDouble().clamp(0.0, 1.0);
    }
    return project['status'] == 'Completed' ? 1.0 : 0.0;
  }

  /// Synchronizes `progress` (0.0..1.0) and `status` on [project] from its stages and delay flag.
  static void syncProjectProgressAndStatus(Map<String, dynamic> project) {
    project['progress'] = computeProjectProgress(project);
    final stages = project['stages'];
    if (project['isDelayed'] == true) {
      project['status'] = 'Delayed';
      return;
    }
    final manualStatus = (project['manualStatus'] ?? '').toString().trim();
    if (manualStatus.isNotEmpty) {
      project['status'] = manualStatus;
      return;
    }
    if (stages is List && stages.isNotEmpty) {
      final doneCount = stages
          .where((s) => s is Map && s['isDone'] == true)
          .length;
      if (doneCount == stages.length) {
        project['status'] = 'Completed';
      } else {
        final currStatus = (project['status'] ?? '').toString();
        if (currStatus.isEmpty ||
            currStatus == 'Completed' ||
            currStatus == 'Delayed') {
          project['status'] = 'On Track';
        }
      }
    } else {
      final currStatus = (project['status'] ?? '').toString();
      if (currStatus.isEmpty || currStatus == 'Delayed') {
        project['status'] = 'Design and Planning';
      }
    }
  }

  static List<Map<String, dynamic>> getProjects() {
    final raw = _prefs?.getString(_keyProjects);
    if (raw == null || raw.isEmpty) return <Map<String, dynamic>>[];
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded.map((item) {
        final map = Map<String, dynamic>.from(item as Map);
        if (map['color'] is int) {
          map['color'] = Color(map['color'] as int);
        }
        // Auto-heal legacy or missing swatches using the architectural palette
        final projName = map['name'] as String? ?? '';
        final swatch = AppColors.getProjectSwatch(projName);
        if (map['color'] == null ||
            map['color'] == AppColors.brandPeach ||
            map['color'] == AppColors.info ||
            map['color'] == AppColors.error) {
          map['color'] = swatch['color'];
          map['swatchName'] = swatch['name'];
        } else if (map['swatchName'] == null) {
          map['swatchName'] = swatch['name'];
        }
        if (map['stages'] is List) {
          map['stages'] = (map['stages'] as List)
              .map((s) => Map<String, dynamic>.from(s as Map))
              .toList();
        } else {
          map['stages'] = <Map<String, dynamic>>[];
        }
        if (map['photos'] is List) {
          final activeRetention = getPhotoRetentionMonths();
          map['photos'] = (map['photos'] as List).map((p) {
            final photoMap = p is Map
                ? Map<String, dynamic>.from(p)
                : <String, dynamic>{
                    'title': p.toString(),
                    'timestamp': '',
                    'tag': 'Site',
                  };
            final uploadedIso =
                photoMap['uploadedAt']?.toString() ??
                DateTime.now().toIso8601String();
            final uploadedDate =
                DateTime.tryParse(uploadedIso) ?? DateTime.now();
            final retention = photoMap['retentionMonths'] is int
                ? photoMap['retentionMonths'] as int
                : activeRetention;
            final reservedUntil = uploadedDate.add(
              Duration(days: retention * 30),
            );
            photoMap['uploadedAt'] = uploadedDate.toIso8601String();
            photoMap['retentionMonths'] = retention;
            photoMap['reservedUntil'] = DateFormat('dd MMM yyyy')
                .format(reservedUntil);
            return photoMap;
          }).toList();
        } else {
          map['photos'] = <Map<String, dynamic>>[];
        }
        if (map['designAssets'] is List) {
          map['designAssets'] = (map['designAssets'] as List)
              .map((d) => Map<String, dynamic>.from(d as Map))
              .toList();
        } else {
          map['designAssets'] = <Map<String, dynamic>>[];
        }
        if (map['timelineSpreadsheet'] is Map) {
          map['timelineSpreadsheet'] = Map<String, dynamic>.from(
            map['timelineSpreadsheet'] as Map,
          );
        } else {
          map['timelineSpreadsheet'] = null;
        }
        syncProjectProgressAndStatus(map);
        return map;
      }).toList();
    } catch (_) {
      return <Map<String, dynamic>>[];
    }
  }

  static Future<void> saveProjects(List<Map<String, dynamic>> projects) async {
    if (isSessionSuspended && !_isApplyingRemoteUpdate) return;
    try {
      // Sync names into preExistingProjects
      AppConstants.preExistingProjects.clear();
      for (final p in projects) {
        final name = p['name'] as String?;
        if (name != null && !AppConstants.preExistingProjects.contains(name)) {
          AppConstants.preExistingProjects.add(name);
        }
      }

      final serializable = projects.map((p) {
        syncProjectProgressAndStatus(p);
        final copy = Map<String, dynamic>.from(p);
        if (copy['color'] is Color) {
          copy['color'] = (copy['color'] as Color).toARGB32();
        }
        if (copy['stages'] is List) {
          copy['stages'] = (copy['stages'] as List)
              .map((s) => Map<String, dynamic>.from(s as Map))
              .toList();
        }
        if (copy['photos'] is List) {
          copy['photos'] = (copy['photos'] as List).map((p) {
            if (p is Map) return Map<String, dynamic>.from(p);
            return {'title': p.toString(), 'timestamp': '', 'tag': 'Site'};
          }).toList();
        }
        if (copy['designAssets'] is List) {
          copy['designAssets'] = (copy['designAssets'] as List)
              .map((d) => Map<String, dynamic>.from(d as Map))
              .toList();
        }
        if (copy['timelineSpreadsheet'] is Map) {
          copy['timelineSpreadsheet'] = Map<String, dynamic>.from(
            copy['timelineSpreadsheet'] as Map,
          );
        }
        return copy;
      }).toList();

      await _prefs?.setString(_keyProjects, jsonEncode(serializable));
      _syncCollectionIfLocal('projects', projects);
    } catch (e) {
      debugPrint('Failed to save projects to storage: $e');
    }
  }

  // ==================== TASKS ====================

  static List<Map<String, dynamic>> getTasks() =>
      _readMapList(_keyTasks, colorFields: const ['color', 'statusColor']);

  static Future<void> saveTasks(List<Map<String, dynamic>> tasks) async {
    await _writeMapList(
      _keyTasks,
      tasks,
      colorFields: const ['color', 'statusColor'],
      label: 'tasks',
    );
    _syncCollectionIfLocal('tasks', tasks);
  }

  // ==================== VENDORS ====================

  static List<Map<String, dynamic>> getVendors() => _readMapList(_keyVendors);

  static Future<void> saveVendors(List<Map<String, dynamic>> vendors) async {
    await _writeMapList(_keyVendors, vendors, label: 'vendors');
    _syncCollectionIfLocal('vendors', vendors);
  }

  // ==================== INVOICES ====================

  static List<Map<String, dynamic>> getInvoices() =>
      _readMapList(_keyInvoices, colorFields: const ['statusColor', 'color']);

  static Future<void> saveInvoices(List<Map<String, dynamic>> invoices) async {
    await _writeMapList(
      _keyInvoices,
      invoices,
      colorFields: const ['statusColor', 'color'],
      label: 'invoices',
    );
    _syncCollectionIfLocal('invoices', invoices);
  }

  static Future<Map<String, dynamic>?> updateInvoice(
    String invoiceId,
    Map<String, dynamic> updatedFields,
  ) async {
    final invoices = getInvoices();
    final idx = invoices.indexWhere(
      (i) => i['id'] == invoiceId || i['invoiceNumber'] == invoiceId,
    );
    if (idx != -1) {
      invoices[idx] = {...invoices[idx], ...updatedFields};
      await saveInvoices(invoices);
      return invoices[idx];
    }
    return null;
  }

  static Future<bool> updateInvoiceQrCode(
    String invoiceId, {
    String? qrCodePath,
    String? qrCodeBase64,
    String? upiId,
  }) async {
    final updated = await updateInvoice(invoiceId, {
      'qrCodePath': ?qrCodePath,
      'qrCodeBase64': ?qrCodeBase64,
      'upiId': ?upiId,
    });
    return updated != null;
  }

  static Future<bool> updateInvoiceStatus(
    String invoiceId,
    String status, {
    Color? statusColor,
  }) async {
    final updated = await updateInvoice(invoiceId, {
      'status': status,
      'statusColor': ?statusColor,
    });
    return updated != null;
  }

  // ==================== EXPENSES / VOUCHERS ====================

  static List<Map<String, dynamic>> getExpenses() =>
      _readMapList(_keyExpenses, colorFields: const ['color', 'statusColor']);

  static Future<void> saveExpenses(List<Map<String, dynamic>> expenses) async {
    await _writeMapList(
      _keyExpenses,
      expenses,
      colorFields: const ['color', 'statusColor'],
      label: 'expenses',
    );
    _syncCollectionIfLocal('expenses', expenses);
  }

  // ==================== RECEIPTS ====================

  static List<Map<String, dynamic>> getReceipts() =>
      _readMapList(_keyReceipts, colorFields: const ['color', 'statusColor']);

  static Future<void> saveReceipts(List<Map<String, dynamic>> receipts) async {
    await _writeMapList(
      _keyReceipts,
      receipts,
      colorFields: const ['color', 'statusColor'],
      label: 'receipts',
    );
    _syncCollectionIfLocal('receipts', receipts);
  }

  // ==================== LABOUR ROLL CALL ====================

  static List<Map<String, dynamic>> getLabourRoll() =>
      _readMapList(_keyLabourRoll);

  static Future<void> saveLabourRoll(List<Map<String, dynamic>> entries) async {
    await _writeMapList(_keyLabourRoll, entries, label: 'labour_roll');
    _syncCollectionIfLocal('labour_roll', entries);
  }

  // ==================== LEADS (SALES) ====================

  static List<Map<String, dynamic>> getLeads() => _readMapList(_keyLeads);

  static Future<void> saveLeads(List<Map<String, dynamic>> leads) async {
    await _writeMapList(_keyLeads, leads, label: 'leads');
    _syncCollectionIfLocal('leads', leads);
  }

  static Future<void> updateLead(
    String id,
    Map<String, dynamic> updatedFields,
  ) async {
    final leads = getLeads();
    final idx = leads.indexWhere((l) => l['id'] == id);
    if (idx != -1) {
      leads[idx] = {...leads[idx], ...updatedFields};
      await saveLeads(leads);
    }
  }

  // ==================== SITE LOGS (SUPERVISOR) ====================

  static List<Map<String, dynamic>> getSiteLogs() =>
      _readMapList(_keySiteLogs, colorFields: const []);

  static Future<void> saveSiteLogs(List<Map<String, dynamic>> logs) =>
      _writeMapList(
        _keySiteLogs,
        logs,
        colorFields: const [],
        label: 'site logs',
      );

  // ==================== MILESTONES (PM) ====================

  static List<Map<String, dynamic>> getMilestones() =>
      _readMapList(_keyMilestones, colorFields: const ['color', 'statusColor']);

  static Future<void> saveMilestones(List<Map<String, dynamic>> milestones) =>
      _writeMapList(
        _keyMilestones,
        milestones,
        colorFields: const ['color', 'statusColor'],
        label: 'milestones',
      );

  // ==================== DESIGN ITEMS ====================

  static List<Map<String, dynamic>> getDesignItems() {
    final raw = _prefs?.getString(_keyDesignItems);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as List<dynamic>;
        return decoded.map((item) {
          final map = Map<String, dynamic>.from(item as Map);
          if (map['color'] is int) {
            map['color'] = Color(map['color'] as int);
          } else if (map['color'] is! Color) {
            map['color'] = const Color(0xFF6C5CE7);
          }
          if (map['statusColor'] is int) {
            map['statusColor'] = Color(map['statusColor'] as int);
          } else if (map['statusColor'] is! Color) {
            map['statusColor'] = const Color(0xFF6C5CE7);
          }
          return map;
        }).toList();
      } catch (_) {}
    }

    // Fallback: Aggregate all project-level design deliverables
    final allProjects = getProjects();
    final aggregated = <Map<String, dynamic>>[];
    for (final p in allProjects) {
      final assets = p['designAssets'] as List<dynamic>?;
      if (assets != null) {
        for (final a in assets) {
          if (a is Map) aggregated.add(Map<String, dynamic>.from(a));
        }
      }
    }
    return aggregated;
  }

  static Future<void> saveDesignItems(List<Map<String, dynamic>> items) async {
    await _writeMapList(
      _keyDesignItems,
      items,
      colorFields: const ['color', 'statusColor'],
      label: 'design items',
    );
    _syncCollectionIfLocal('design_items', items);
  }

  // ==================== MATERIAL REQUESTS ====================

  static List<Map<String, dynamic>> getMaterialRequests() =>
      _readMapList(_keyMaterialRequests);

  static Future<void> saveMaterialRequests(
    List<Map<String, dynamic>> requests,
  ) async {
    await _writeMapList(
      _keyMaterialRequests,
      requests,
      label: 'material requests',
    );
    _syncCollectionIfLocal('material_requests', requests);
  }

  // ==================== AMENDMENTS ====================

  static List<Map<String, dynamic>> getAmendments() =>
      _readMapList(_keyAmendments);

  static Future<void> saveAmendments(
    List<Map<String, dynamic>> amendments,
  ) async {
    await _writeMapList(_keyAmendments, amendments, label: 'amendments');
    _syncCollectionIfLocal('amendments', amendments);
  }

  // ==================== USERS & STAFF ACCESS ====================

  static List<Map<String, dynamic>> getApprovedUsers() =>
      _readMapList(_keyApprovedUsers, colorFields: const []);

  static Future<void> saveApprovedUsers(List<Map<String, dynamic>> users) =>
      _writeMapList(
        _keyApprovedUsers,
        users,
        colorFields: const [],
        label: 'approved users',
      );

  static List<Map<String, dynamic>> getPendingUsers() =>
      _readMapList(_keyPendingUsers, colorFields: const []);

  static Future<void> savePendingUsers(List<Map<String, dynamic>> users) =>
      _writeMapList(
        _keyPendingUsers,
        users,
        colorFields: const [],
        label: 'pending users',
      );

  static List<Map<String, dynamic>> getCustomRoles() =>
      _readMapList(_keyCustomRoles, colorFields: const []);

  static Future<void> saveCustomRoles(List<Map<String, dynamic>> roles) async {
    await _writeMapList(
      _keyCustomRoles,
      roles,
      colorFields: const [],
      label: 'custom roles',
    );
    _syncCollectionIfLocal('custom_roles', roles);
  }

  static Future<void> clearUsers() async {
    await _prefs?.remove(_keyApprovedUsers);
    await _prefs?.remove(_keyPendingUsers);
    await _prefs?.remove(_keyCustomRoles);
    await _prefs?.remove(_keyCurrentUserId);
  }

  static String? getCurrentUserId() => _prefs?.getString(_keyCurrentUserId);

  static Future<void> saveCurrentUserId(String? userId) async {
    if (userId == null || userId.isEmpty) {
      await _prefs?.remove(_keyCurrentUserId);
    } else {
      await _prefs?.setString(_keyCurrentUserId, userId);
    }
  }

  // ==================== ACCESSIBILITY & ONBOARDING PREFERENCES ====================

  static bool hasSeenOnboardingTips(String roleName) {
    return _prefs?.getBool('$_keyOnboardingPrefix$roleName') ?? false;
  }

  static Future<void> markOnboardingTipsSeen(String roleName) async {
    await _prefs?.setBool('$_keyOnboardingPrefix$roleName', true);
  }

  // ==================== PERSISTENT CUSTOM DROPDOWN OPTIONS ====================

  static String _normalizeDropdownKey(String key) {
    final cleaned = key.trim().toLowerCase().replaceAll(
      RegExp(r'[^a-z0-9_]+'),
      '_',
    );
    return cleaned.isEmpty ? 'default' : cleaned;
  }

  static List<String> getCustomDropdownOptions(String persistenceKey) {
    final k = _normalizeDropdownKey(persistenceKey);
    final raw = _prefs?.getStringList('$_keyCustomDropdownPrefix$k');
    if (raw == null) return <String>[];
    return List<String>.from(raw);
  }

  static Future<void> saveCustomDropdownOptions(
    String persistenceKey,
    List<String> options,
  ) async {
    final k = _normalizeDropdownKey(persistenceKey);
    final cleaned = <String>[];
    for (final opt in options) {
      final trimmed = opt.trim();
      if (trimmed.isNotEmpty && !cleaned.contains(trimmed)) {
        cleaned.add(trimmed);
      }
    }
    await _prefs?.setStringList('$_keyCustomDropdownPrefix$k', cleaned);
    final registry = List<String>.from(
      _prefs?.getStringList(_keyCustomDropdownRegistry) ?? const <String>[],
    );
    if (!registry.contains(k)) {
      registry.add(k);
      await _prefs?.setStringList(_keyCustomDropdownRegistry, registry);
    }
  }

  static Future<void> addCustomDropdownOption(
    String persistenceKey,
    String option,
  ) async {
    final trimmed = option.trim();
    if (trimmed.isEmpty) return;
    final current = getCustomDropdownOptions(persistenceKey);
    if (!current.contains(trimmed)) {
      current.add(trimmed);
      await saveCustomDropdownOptions(persistenceKey, current);
    }
  }

  static Future<void> removeCustomDropdownOption(
    String persistenceKey,
    String option,
  ) async {
    final current = getCustomDropdownOptions(persistenceKey);
    if (current.remove(option)) {
      await saveCustomDropdownOptions(persistenceKey, current);
    }
  }

  // ==================== CLEAR / RESET ====================

  static Future<void> clearAll() async {
    await _prefs?.remove(_keyProjects);
    await _prefs?.remove(_keyTasks);
    await _prefs?.remove(_keyVendors);
    await _prefs?.remove(_keyInvoices);
    await _prefs?.remove(_keyExpenses);
    await _prefs?.remove(_keyReceipts);
    await _prefs?.remove(_keyLeads);
    await _prefs?.remove(_keySiteLogs);
    await _prefs?.remove(_keyMilestones);
    await _prefs?.remove(_keyDesignItems);
    await _prefs?.remove(_keyMaterialRequests);
    await _prefs?.remove(_keyAmendments);
    await _prefs?.remove(_keyLabourRoll);
    await _prefs?.remove(_keyArchivedItems);
    await _prefs?.remove(_keyTrashItems);
    final customKeys = _prefs?.getStringList(_keyCustomDropdownRegistry) ?? [];
    for (final k in customKeys) {
      await _prefs?.remove('$_keyCustomDropdownPrefix$k');
    }
    await _prefs?.remove(_keyCustomDropdownRegistry);
    AppConstants.preExistingProjects.clear();
  }

  // ==================== BACKEND RETENTION POLICIES ====================

  /// Returns the active backend photo retention period in months (6 by default, or 12).
  static int getPhotoRetentionMonths() {
    final stored = _prefs?.getInt(_keyPhotoRetentionMonths);
    if (stored != null && supportedPhotoRetentionMonths.contains(stored)) {
      return stored;
    }
    return defaultPhotoRetentionMonths;
  }

  /// Updates the backend photo retention period (6 months default or 12 months extended)
  /// and refreshes the reservation window across all stored project photos.
  static Future<void> setPhotoRetentionMonths(int months) async {
    final validMonths = supportedPhotoRetentionMonths.contains(months)
        ? months
        : defaultPhotoRetentionMonths;
    await _prefs?.setInt(_keyPhotoRetentionMonths, validMonths);

    final projects = getProjects();
    if (projects.isNotEmpty) {
      for (final proj in projects) {
        final photos = proj['photos'];
        if (photos is List) {
          for (final ph in photos) {
            if (ph is Map<String, dynamic>) {
              final uploadedIso =
                  ph['uploadedAt']?.toString() ??
                  DateTime.now().toIso8601String();
              final uploadedDate =
                  DateTime.tryParse(uploadedIso) ?? DateTime.now();
              final reservedUntil = uploadedDate.add(
                Duration(days: validMonths * 30),
              );
              ph['retentionMonths'] = validMonths;
              ph['reservedUntil'] = DateFormat('dd MMM yyyy')
                  .format(reservedUntil);
            }
          }
        }
      }
      await saveProjects(projects);
    }
    if (!_isApplyingRemoteUpdate) {
      unawaited(
        BackendManager.instance.syncStudioRetentionSettings(
          photoRetentionMonths: validMonths,
          cadRetentionMonths: getCadRetentionMonths(),
        ),
      );
    }
  }

  /// Returns the active CAD & 3D deliverable retention period in months (12 by default; supports 6, 12, 24).
  static int getCadRetentionMonths() {
    final stored = _prefs?.getInt(_keyCadRetentionMonths);
    if (stored != null && supportedCadRetentionMonths.contains(stored)) {
      return stored;
    }
    return defaultCadRetentionMonths;
  }

  /// Updates the backend CAD & 3D deliverable retention period (6, 12, or 24 months).
  static Future<void> setCadRetentionMonths(int months) async {
    final validMonths = supportedCadRetentionMonths.contains(months)
        ? months
        : defaultCadRetentionMonths;
    await _prefs?.setInt(_keyCadRetentionMonths, validMonths);
    if (!_isApplyingRemoteUpdate) {
      unawaited(
        BackendManager.instance.syncStudioRetentionSettings(
          photoRetentionMonths: getPhotoRetentionMonths(),
          cadRetentionMonths: validMonths,
        ),
      );
    }
  }

  static dynamic _unwrapNestedLists(dynamic value) {
    if (value is Map) {
      if (value.length == 1 &&
          value.containsKey('_nestedList') &&
          value['_nestedList'] is List) {
        return (value['_nestedList'] as List).map(_unwrapNestedLists).toList();
      }
      final map = <String, dynamic>{};
      value.forEach((k, v) {
        map[k.toString()] = _unwrapNestedLists(v);
      });
      return map;
    }
    if (value is List) {
      return value.map(_unwrapNestedLists).toList();
    }
    return value;
  }

  /// Applies an incoming Firestore snapshot for [collection] to local storage
  /// without echoing writes back to Firestore, then notifies all listening views.
  /// Tracks recently trashed/archived project IDs and lowercase names so an
  /// in-flight Firestore snapshot cannot resurrect a project right after removal.
  static final Map<String, DateTime> _recentlyRemovedProjects = {};
  static const Duration _removedProjectGuardTtl = Duration(seconds: 20);

  static void _markProjectRecentlyRemoved(String projId, String projNameLower) {
    final expires = DateTime.now().add(_removedProjectGuardTtl);
    if (projId.isNotEmpty) {
      _recentlyRemovedProjects['id:$projId'] = expires;
    }
    if (projNameLower.isNotEmpty) {
      _recentlyRemovedProjects['name:$projNameLower'] = expires;
    }
  }

  static void _clearProjectRecentlyRemoved(
    String projId,
    String projNameLower,
  ) {
    if (projId.isNotEmpty) _recentlyRemovedProjects.remove('id:$projId');
    if (projNameLower.isNotEmpty) {
      _recentlyRemovedProjects.remove('name:$projNameLower');
    }
  }

  static bool _isProjectRecentlyRemoved(Map<String, dynamic> p) {
    if (_recentlyRemovedProjects.isEmpty) return false;
    final now = DateTime.now();
    _recentlyRemovedProjects.removeWhere((_, exp) => exp.isBefore(now));
    final id = (p['id'] ?? '').toString().trim();
    final nameLower = (p['name'] ?? '').toString().trim().toLowerCase();
    return (id.isNotEmpty && _recentlyRemovedProjects.containsKey('id:$id')) ||
        (nameLower.isNotEmpty &&
            _recentlyRemovedProjects.containsKey('name:$nameLower'));
  }

  static Future<void> applyRemoteCollection(
    String collection,
    List<Map<String, dynamic>> docs,
  ) async {
    _isApplyingRemoteUpdate = true;
    try {
      final hydrated = docs.map((d) {
        final copy = Map<String, dynamic>.from(_unwrapNestedLists(d) as Map);
        if (copy['color'] is int) {
          copy['color'] = Color(copy['color'] as int);
        }
        if (copy['statusColor'] is int) {
          copy['statusColor'] = Color(copy['statusColor'] as int);
        }
        return copy;
      }).toList();

      switch (collection) {
        case 'projects':
          final filtered = hydrated
              .where((p) => !_isProjectRecentlyRemoved(p))
              .toList();
          await saveProjects(filtered);
        case 'tasks':
          await saveTasks(hydrated);
        case 'vendors':
          await saveVendors(hydrated);
        case 'invoices':
          await saveInvoices(hydrated);
        case 'expenses':
          await saveExpenses(hydrated);
        case 'receipts':
          await saveReceipts(hydrated);
        case 'labour_roll':
          await saveLabourRoll(hydrated);
        case 'leads':
          await saveLeads(hydrated);
        case 'design_items':
          await saveDesignItems(hydrated);
        case 'material_requests':
          await saveMaterialRequests(hydrated);
        case 'amendments':
          await saveAmendments(hydrated);
        case 'custom_roles':
          await saveCustomRoles(hydrated);
        case 'archived_items':
          await saveArchivedItems(hydrated);
        case 'trash_items':
          await saveTrashItems(hydrated);
      }
      cloudSyncNotifier.value = cloudSyncNotifier.value + 1;
    } finally {
      _isApplyingRemoteUpdate = false;
    }
  }

  /// Cascades a project rename ([oldName] -> [newName]) across all linked
  /// cross-module collections (`design_items`, `material_requests`, `invoices`,
  /// `receipts`, `expenses`, `amendments`, `tasks`, `labour_roll`, `leads`)
  /// and notifies active screens via [cloudSyncNotifier].
  static Future<void> cascadeProjectRename({
    required String oldName,
    required String newName,
    String? projectId,
    String? originLeadId,
  }) async {
    final trimmedOld = oldName.trim();
    final trimmedNew = newName.trim();
    if (trimmedNew.isEmpty ||
        (trimmedOld.toLowerCase() == trimmedNew.toLowerCase() &&
            trimmedOld == trimmedNew)) {
      return;
    }

    final projId = (projectId ?? '').trim();
    final leadId = (originLeadId ?? '').trim();
    final oldLower = trimmedOld.toLowerCase();

    bool matchesProject(Map<String, dynamic> item) {
      final itemProjId = (item['projectId'] ?? '').toString().trim();
      if (projId.isNotEmpty && itemProjId.isNotEmpty && itemProjId == projId) {
        return true;
      }
      final itemProj = (item['project'] ?? '').toString().trim().toLowerCase();
      return oldLower.isNotEmpty && itemProj == oldLower;
    }

    void updateTitlePrefix(Map<String, dynamic> item) {
      final title = item['title']?.toString() ?? '';
      if (trimmedOld.isNotEmpty && title.startsWith('$trimmedOld - ')) {
        item['title'] =
            '$trimmedNew - ${title.substring(trimmedOld.length + 3)}';
      }
    }

    bool anyChanged = false;

    final designItems = getDesignItems();
    bool designChanged = false;
    for (final d in designItems) {
      if (matchesProject(d)) {
        d['project'] = trimmedNew;
        if (projId.isNotEmpty) d['projectId'] = projId;
        updateTitlePrefix(d);
        designChanged = true;
      }
    }
    if (designChanged) {
      await saveDesignItems(designItems);
      anyChanged = true;
    }

    final materialRequests = getMaterialRequests();
    bool matChanged = false;
    for (final m in materialRequests) {
      if (matchesProject(m)) {
        m['project'] = trimmedNew;
        if (projId.isNotEmpty) m['projectId'] = projId;
        matChanged = true;
      }
    }
    if (matChanged) {
      await saveMaterialRequests(materialRequests);
      anyChanged = true;
    }

    final invoices = getInvoices();
    bool invChanged = false;
    for (final inv in invoices) {
      if (matchesProject(inv)) {
        inv['project'] = trimmedNew;
        if (projId.isNotEmpty) inv['projectId'] = projId;
        updateTitlePrefix(inv);
        invChanged = true;
      }
    }
    if (invChanged) {
      await saveInvoices(invoices);
      anyChanged = true;
    }

    final receipts = getReceipts();
    bool recChanged = false;
    for (final rec in receipts) {
      if (matchesProject(rec)) {
        rec['project'] = trimmedNew;
        if (projId.isNotEmpty) rec['projectId'] = projId;
        recChanged = true;
      }
    }
    if (recChanged) {
      await saveReceipts(receipts);
      anyChanged = true;
    }

    final expenses = getExpenses();
    bool expChanged = false;
    for (final exp in expenses) {
      if (matchesProject(exp)) {
        exp['project'] = trimmedNew;
        if (projId.isNotEmpty) exp['projectId'] = projId;
        expChanged = true;
      }
    }
    if (expChanged) {
      await saveExpenses(expenses);
      anyChanged = true;
    }

    final amendments = getAmendments();
    bool amdChanged = false;
    for (final amd in amendments) {
      if (matchesProject(amd)) {
        amd['project'] = trimmedNew;
        if (projId.isNotEmpty) amd['projectId'] = projId;
        amdChanged = true;
      }
    }
    if (amdChanged) {
      await saveAmendments(amendments);
      anyChanged = true;
    }

    final tasks = getTasks();
    bool taskChanged = false;
    for (final t in tasks) {
      if (matchesProject(t)) {
        t['project'] = trimmedNew;
        if (projId.isNotEmpty) t['projectId'] = projId;
        taskChanged = true;
      }
    }
    if (taskChanged) {
      await saveTasks(tasks);
      anyChanged = true;
    }

    final labour = getLabourRoll();
    bool labourChanged = false;
    for (final l in labour) {
      if (matchesProject(l)) {
        l['project'] = trimmedNew;
        if (projId.isNotEmpty) l['projectId'] = projId;
        labourChanged = true;
      }
    }
    if (labourChanged) {
      await saveLabourRoll(labour);
      anyChanged = true;
    }

    final leads = getLeads();
    bool leadChanged = false;
    for (final l in leads) {
      final lId = (l['id'] ?? '').toString().trim();
      final convProj = (l['convertedToProject'] ?? '')
          .toString()
          .trim()
          .toLowerCase();
      if ((leadId.isNotEmpty && lId == leadId) ||
          (oldLower.isNotEmpty && convProj == oldLower)) {
        l['convertedToProject'] = trimmedNew;
        leadChanged = true;
      }
    }
    if (leadChanged) {
      await saveLeads(leads);
      anyChanged = true;
    }

    final preIdx = AppConstants.preExistingProjects.indexWhere(
      (n) => n.trim().toLowerCase() == oldLower,
    );
    if (preIdx != -1) {
      AppConstants.preExistingProjects[preIdx] = trimmedNew;
    } else if (!AppConstants.preExistingProjects.contains(trimmedNew)) {
      AppConstants.preExistingProjects.insert(0, trimmedNew);
    }

    if (anyChanged) {
      cloudSyncNotifier.value = cloudSyncNotifier.value + 1;
    }
  }

  // =========================================================================
  // ARCHIVE & 30-DAY RECOVERABLE TRASH
  // =========================================================================

  static const int trashRetentionDays = 30;

  static List<Map<String, dynamic>> getArchivedItems() =>
      _readMapList(_keyArchivedItems);

  static Future<void> saveArchivedItems(
    List<Map<String, dynamic>> items,
  ) async {
    await _writeMapList(_keyArchivedItems, items, label: 'archived_items');
    _syncCollectionIfLocal(
      'archived_items',
      items
          .map(
            (e) => {
              ...(_sanitizeForJson(e) as Map<String, dynamic>),
              'id': (e['archiveId'] ?? e['id'] ?? '').toString(),
            },
          )
          .toList(),
    );
  }

  /// Returns recoverable trash entries and automatically purges any entry
  /// whose 30-day retention window (`expiresAt`) has elapsed.
  static List<Map<String, dynamic>> getTrashItems() {
    final raw = _readMapList(_keyTrashItems);
    final now = DateTime.now();
    final valid = <Map<String, dynamic>>[];
    bool purgedAny = false;
    for (final entry in raw) {
      final expStr = entry['expiresAt']?.toString();
      final exp = expStr != null ? DateTime.tryParse(expStr) : null;
      if (exp != null && now.isAfter(exp)) {
        purgedAny = true;
        continue;
      }
      valid.add(entry);
    }
    if (purgedAny) {
      _writeMapList(_keyTrashItems, valid, label: 'trash_items');
    }
    return valid;
  }

  static Future<void> saveTrashItems(List<Map<String, dynamic>> items) async {
    await _writeMapList(_keyTrashItems, items, label: 'trash_items');
    _syncCollectionIfLocal(
      'trash_items',
      items
          .map(
            (e) => {
              ...(_sanitizeForJson(e) as Map<String, dynamic>),
              'id': (e['trashId'] ?? e['id'] ?? '').toString(),
            },
          )
          .toList(),
    );
  }

  static Future<void> archiveItem({
    required String type,
    required String title,
    required Map<String, dynamic> data,
    String? projectId,
    String? projectName,
  }) async {
    final archived = getArchivedItems();
    final nowIso = DateTime.now().toIso8601String();
    archived.insert(0, {
      'archiveId':
          'arc_${DateTime.now().microsecondsSinceEpoch}_${archived.length}',
      'type': type,
      'title': title.trim().isEmpty ? type : title.trim(),
      'projectId': projectId ?? data['projectId']?.toString(),
      'projectName': projectName ?? data['project']?.toString(),
      'archivedAt': nowIso,
      'data': Map<String, dynamic>.from(data),
    });
    await saveArchivedItems(archived);
    cloudSyncNotifier.value = cloudSyncNotifier.value + 1;
  }

  static Future<void> trashItem({
    required String type,
    required String title,
    required Map<String, dynamic> data,
    String? projectId,
    String? projectName,
  }) async {
    final trash = getTrashItems();
    final now = DateTime.now();
    trash.insert(0, {
      'trashId': 'tr_${now.microsecondsSinceEpoch}_${trash.length}',
      'type': type,
      'title': title.trim().isEmpty ? type : title.trim(),
      'projectId': projectId ?? data['projectId']?.toString(),
      'projectName': projectName ?? data['project']?.toString(),
      'deletedAt': now.toIso8601String(),
      'expiresAt': now
          .add(const Duration(days: trashRetentionDays))
          .toIso8601String(),
      'data': Map<String, dynamic>.from(data),
    });
    await saveTrashItems(trash);
    cloudSyncNotifier.value = cloudSyncNotifier.value + 1;
  }

  static bool _matchesProjectRecord(
    Map<String, dynamic> record,
    String projId,
    String projNameLower,
  ) {
    final rProjId = (record['projectId'] ?? '').toString().trim();
    if (projId.isNotEmpty && rProjId == projId) return true;
    final rProj = (record['project'] ?? '').toString().trim().toLowerCase();
    return projNameLower.isNotEmpty && rProj == projNameLower;
  }

  /// Computes live cumulative project expenditure (INR) by summing matching
  /// Expenses and Paid Material Requests (deduplicated via `materialRequestId`).
  static int computeProjectSpent(Map<String, dynamic> project) {
    final projId = (project['id'] ?? '').toString().trim();
    final projNameLower = (project['name'] ?? '').toString().trim().toLowerCase();
    if (projId.isEmpty && projNameLower.isEmpty) {
      return CurrencyUtils.parseAmount(project['spent']);
    }

    int total = 0;
    final seenMatReqIds = <String>{};
    for (final exp in getExpenses()) {
      if (!_matchesProjectRecord(exp, projId, projNameLower)) continue;
      final status = (exp['status'] ?? '').toString().trim().toLowerCase();
      if (status == 'rejected' || status == 'cancelled') continue;
      total += CurrencyUtils.parseAmount(exp['amount']);
      final matId = (exp['materialRequestId'] ?? '').toString().trim();
      if (matId.isNotEmpty) seenMatReqIds.add(matId);
    }

    for (final mr in getMaterialRequests()) {
      if (!_matchesProjectRecord(mr, projId, projNameLower)) continue;
      final mrId = (mr['id'] ?? '').toString().trim();
      if (mrId.isNotEmpty && seenMatReqIds.contains(mrId)) continue;
      final isPaid =
          mr['isPaid'] == true ||
          (mr['status'] ?? '').toString().trim().toLowerCase() == 'paid';
      if (isPaid) {
        total += CurrencyUtils.parseAmount(mr['estimatedCost'] ?? mr['amount']);
      }
    }

    return total > 0 ? total : CurrencyUtils.parseAmount(project['spent']);
  }

  static String formatProjectSpent(Map<String, dynamic> project) =>
      CurrencyUtils.formatInr(computeProjectSpent(project));

  /// Returns live counts of Tasks, Drawings, and Site Photos for [project].
  static ({int openTasks, int totalTasks, int drawings, int photos})
  getProjectActivityCounts(Map<String, dynamic> project) {
    final projId = (project['id'] ?? '').toString().trim();
    final projNameLower = (project['name'] ?? '').toString().trim().toLowerCase();
    int totalTasks = 0;
    int openTasks = 0;
    for (final t in getTasks()) {
      if (!_matchesProjectRecord(t, projId, projNameLower)) continue;
      totalTasks++;
      final status = (t['status'] ?? '').toString().trim().toLowerCase();
      if (t['isDone'] != true &&
          status != 'done' &&
          status != 'completed') {
        openTasks++;
      }
    }

    int drawings = 0;
    for (final d in getDesignItems()) {
      if (_matchesProjectRecord(d, projId, projNameLower)) drawings++;
    }
    if (drawings == 0 && project['designAssets'] is List) {
      drawings = (project['designAssets'] as List).length;
    }

    final photos = project['photos'] is List
        ? (project['photos'] as List).length
        : 0;

    return (
      openTasks: openTasks,
      totalTasks: totalTasks,
      drawings: drawings,
      photos: photos,
    );
  }

  static Future<void> _moveProjectAndChildren(
    Map<String, dynamic> project, {
    required bool toTrash,
  }) async {
    final projId = (project['id'] ?? '').toString().trim();
    final projName = (project['name'] ?? 'Project').toString().trim();
    final projNameLower = projName.toLowerCase();

    final now = DateTime.now();
    final nowIso = now.toIso8601String();
    final expiresIso = now
        .add(const Duration(days: trashRetentionDays))
        .toIso8601String();

    final targetList = toTrash ? getTrashItems() : getArchivedItems();
    int seq = 0;

    void pushEntry(String type, String title, Map<String, dynamic> data) {
      seq++;
      final idKey = toTrash ? 'trashId' : 'archiveId';
      final prefix = toTrash ? 'tr' : 'arc';
      targetList.insert(0, {
        idKey: '${prefix}_${now.microsecondsSinceEpoch}_$seq',
        'type': type,
        'title': title.trim().isEmpty ? type : title.trim(),
        'projectId': projId,
        'projectName': projName,
        if (toTrash) 'deletedAt': nowIso else 'archivedAt': nowIso,
        if (toTrash) 'expiresAt': expiresIso,
        'data': Map<String, dynamic>.from(data),
      });
    }

    // 1. Remove project from active projects (and guard against in-flight snapshots)
    _markProjectRecentlyRemoved(projId, projNameLower);
    final projects = getProjects();
    projects.removeWhere(
      (p) =>
          (projId.isNotEmpty && (p['id'] ?? '').toString().trim() == projId) ||
          (projNameLower.isNotEmpty &&
              (p['name'] ?? '').toString().trim().toLowerCase() ==
                  projNameLower),
    );
    await saveProjects(projects);
    AppConstants.preExistingProjects.removeWhere(
      (n) => n.trim().toLowerCase() == projNameLower,
    );
    unawaited(
      BackendManager.instance.deleteProjectByIdOrName(
        id: projId,
        name: projName,
      ),
    );
    pushEntry('project', projName, project);

    // 2. Cascade across subsequent collections
    Future<void> cascadeCollection({
      required String type,
      required List<Map<String, dynamic>> current,
      required Future<void> Function(List<Map<String, dynamic>>) save,
      required String Function(Map<String, dynamic>) titleOf,
    }) async {
      final kept = <Map<String, dynamic>>[];
      bool changed = false;
      for (final item in current) {
        if (_matchesProjectRecord(item, projId, projNameLower)) {
          pushEntry(type, titleOf(item), item);
          changed = true;
        } else {
          kept.add(item);
        }
      }
      if (changed) {
        await save(kept);
      }
    }

    await cascadeCollection(
      type: 'drawing',
      current: getDesignItems(),
      save: saveDesignItems,
      titleOf: (d) => (d['title'] ?? 'Drawing').toString(),
    );
    await cascadeCollection(
      type: 'material_request',
      current: getMaterialRequests(),
      save: saveMaterialRequests,
      titleOf: (m) => (m['itemName'] ?? m['title'] ?? 'Material Request').toString(),
    );
    await cascadeCollection(
      type: 'task',
      current: getTasks(),
      save: saveTasks,
      titleOf: (t) => (t['title'] ?? 'Task').toString(),
    );
    await cascadeCollection(
      type: 'invoice',
      current: getInvoices(),
      save: saveInvoices,
      titleOf: (i) => (i['title'] ?? i['client'] ?? 'Invoice').toString(),
    );
    await cascadeCollection(
      type: 'receipt',
      current: getReceipts(),
      save: saveReceipts,
      titleOf: (r) => (r['title'] ?? 'Receipt').toString(),
    );
    await cascadeCollection(
      type: 'expense',
      current: getExpenses(),
      save: saveExpenses,
      titleOf: (e) => (e['title'] ?? 'Expense').toString(),
    );
    await cascadeCollection(
      type: 'labour_roll',
      current: getLabourRoll(),
      save: saveLabourRoll,
      titleOf: (l) =>
          (l['workerName'] ?? l['name'] ?? 'Muster Roll Entry').toString(),
    );

    if (toTrash) {
      await saveTrashItems(targetList);
    } else {
      await saveArchivedItems(targetList);
    }
    cloudSyncNotifier.value = cloudSyncNotifier.value + 1;
  }

  /// Archives a project and immediately archives all its linked items across
  /// Drawings, Material Requests, Tasks, Invoices, Receipts, and Expenses.
  static Future<void> archiveProjectCascade(Map<String, dynamic> project) =>
      _moveProjectAndChildren(project, toTrash: false);

  /// Moves a project and all its linked items to 30-day recoverable Trash,
  /// immediately removing them from all active screens.
  static Future<void> trashProjectCascade(Map<String, dynamic> project) =>
      _moveProjectAndChildren(project, toTrash: true);

  static Future<void> _restoreEntryData(
    String type,
    Map<String, dynamic> data,
  ) async {
    switch (type) {
      case 'project':
        final pId = (data['id'] ?? '').toString().trim();
        final pName = (data['name'] ?? '').toString().trim();
        _clearProjectRecentlyRemoved(pId, pName.toLowerCase());
        final list = getProjects();
        list.insert(0, data);
        await saveProjects(list);
        if (pName.isNotEmpty && !AppConstants.preExistingProjects.contains(pName)) {
          AppConstants.preExistingProjects.insert(0, pName);
        }
        break;
      case 'drawing':
        final list = getDesignItems();
        list.insert(0, data);
        await saveDesignItems(list);
        break;
      case 'lead':
        final list = getLeads();
        list.insert(0, data);
        await saveLeads(list);
        break;
      case 'material_request':
        final list = getMaterialRequests();
        list.insert(0, data);
        await saveMaterialRequests(list);
        break;
      case 'task':
        final list = getTasks();
        list.insert(0, data);
        await saveTasks(list);
        break;
      case 'invoice':
        final list = getInvoices();
        list.insert(0, data);
        await saveInvoices(list);
        break;
      case 'receipt':
        final list = getReceipts();
        list.insert(0, data);
        await saveReceipts(list);
        break;
      case 'expense':
        final list = getExpenses();
        list.insert(0, data);
        await saveExpenses(list);
        break;
      case 'labour_roll':
        final list = getLabourRoll();
        list.insert(0, data);
        await saveLabourRoll(list);
        break;
    }
  }

  static Future<void> _restoreFromStore({
    required bool fromTrash,
    required String entryId,
  }) async {
    final idKey = fromTrash ? 'trashId' : 'archiveId';
    final store = fromTrash ? getTrashItems() : getArchivedItems();
    final idx = store.indexWhere((e) => e[idKey] == entryId);
    if (idx == -1) return;

    final target = store[idx];
    final type = (target['type'] ?? '').toString();
    final projId = (target['projectId'] ?? '').toString().trim();
    final projNameLower = (target['projectName'] ?? '')
        .toString()
        .trim()
        .toLowerCase();

    final toRestore = <Map<String, dynamic>>[];
    final remaining = <Map<String, dynamic>>[];

    for (final entry in store) {
      final isSame = entry[idKey] == entryId;
      final isLinkedChild =
          type == 'project' &&
          !isSame &&
          ((projId.isNotEmpty &&
                  (entry['projectId'] ?? '').toString().trim() == projId) ||
              (projNameLower.isNotEmpty &&
                  (entry['projectName'] ?? '')
                          .toString()
                          .trim()
                          .toLowerCase() ==
                      projNameLower));
      if (isSame || isLinkedChild) {
        toRestore.add(entry);
      } else {
        remaining.add(entry);
      }
    }

    for (final entry in toRestore) {
      final rawData = entry['data'];
      if (rawData is Map) {
        await _restoreEntryData(
          (entry['type'] ?? '').toString(),
          Map<String, dynamic>.from(rawData),
        );
      }
    }

    if (fromTrash) {
      await saveTrashItems(remaining);
    } else {
      await saveArchivedItems(remaining);
    }
    cloudSyncNotifier.value = cloudSyncNotifier.value + 1;
  }

  static Future<void> restoreArchivedItem(String archiveId) =>
      _restoreFromStore(fromTrash: false, entryId: archiveId);

  static Future<void> restoreTrashItem(String trashId) =>
      _restoreFromStore(fromTrash: true, entryId: trashId);

  static Future<void> permanentlyDeleteTrashItem(String trashId) async {
    final trash = getTrashItems();
    trash.removeWhere((e) => e['trashId'] == trashId);
    await saveTrashItems(trash);
    cloudSyncNotifier.value = cloudSyncNotifier.value + 1;
  }

  static Future<void> emptyTrash() async {
    await saveTrashItems([]);
    cloudSyncNotifier.value = cloudSyncNotifier.value + 1;
  }
}
