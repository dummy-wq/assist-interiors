import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/permissions/app_permissions.dart';
import '../../../core/services/backend_manager.dart';
import '../../../core/services/storage_service.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/security_hash.dart';
import '../../../firebase_options.dart';
import '../models/custom_role_model.dart';
import '../models/user_model.dart';

class AuthProvider extends ChangeNotifier {
  static const int minPasswordLength = 6;
  static const int maxFailedLoginAttempts = 5;
  static const Duration loginLockoutDuration = Duration(seconds: 30);

  static final RegExp _emailRegex = RegExp(
    r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
  );

  AppUser? _currentUser;
  ThemeMode _themeMode = ThemeMode.dark;
  AppFontTheme _fontTheme = AppFontTheme.plusJakartaSans;
  int _photoRetentionMonths = StorageService.defaultPhotoRetentionMonths;
  int _cadRetentionMonths = StorageService.defaultCadRetentionMonths;
  String? _lastAuthError;

  int _failedLoginAttempts = 0;
  DateTime? _lockoutUntil;
  StreamSubscription<User?>? _firebaseAuthSub;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _selfUserDocSub;
  String? _watchedSelfUid;

  /// Emits whenever a new staff sign-up request arrives so active Proprietor
  /// sessions display an immediate alert.
  final ValueNotifier<AppUser?> newSignupNotificationNotifier =
      ValueNotifier<AppUser?>(null);

  final List<AppUser> _approvedUsers = [];
  final List<AppUser> _pendingUsers = [];
  final List<CustomRoleDefinition> _customRoles = [];

  AppUser? get currentUser => _currentUser;
  bool get isAuthenticated =>
      _currentUser != null &&
      _currentUser!.status == UserAccountStatus.approved;
  bool get isSuspendedSession =>
      _currentUser != null &&
      _currentUser!.status == UserAccountStatus.suspended;
  UserRole get currentRole => _currentUser?.role ?? UserRole.supervisor;
  String get userName => _currentUser?.fullName ?? 'Guest';
  String? get lastAuthError => _lastAuthError;
  ThemeMode get themeMode => _themeMode;
  bool get isDarkMode => _themeMode == ThemeMode.dark;
  bool _suppressOnboardingTips = false;
  bool get shouldShowOnboardingTips => !_suppressOnboardingTips;
  int get photoRetentionMonths => _photoRetentionMonths;
  int get cadRetentionMonths => _cadRetentionMonths;
  List<AppUser> get pendingUsers => List.unmodifiable(_pendingUsers);
  List<AppUser> get approvedUsers => List.unmodifiable(_approvedUsers);
  List<CustomRoleDefinition> get customRoles => List.unmodifiable(_customRoles);

  /// True when at least one approved Master Proprietor account exists.
  bool get hasProprietorAccount => _approvedUsers.any(
    (u) =>
        u.status == UserAccountStatus.approved &&
        u.role == UserRole.proprietor &&
        !u.hasCustomAccess,
  );

  /// True on a fresh studio installation before the Proprietor account is created.
  bool get needsProprietorSetup => !hasProprietorAccount;

  bool get isLockedOut =>
      _lockoutUntil != null && DateTime.now().isBefore(_lockoutUntil!);

  int get lockoutRemainingSeconds {
    if (!isLockedOut) return 0;
    return _lockoutUntil!.difference(DateTime.now()).inSeconds + 1;
  }

  /// True strictly when the active authenticated session belongs to the Master Proprietor.
  bool get canManageTeam =>
      isAuthenticated &&
      AppPermissions.canManageTeam(currentRole, user: _currentUser);

  /// Permission check respecting custom per-user / custom-role permissions.
  bool can(AppPermissionKey key) =>
      isAuthenticated &&
      AppPermissions.hasPermission(currentRole, key, user: _currentUser);

  /// Strictly true ONLY for Master Proprietor, Accounts team, or custom roles
  /// explicitly granted Accounts/Financial permissions by Master Proprietor.
  bool get canViewFinancials =>
      isAuthenticated &&
      AppPermissions.canViewFinancials(currentRole, user: _currentUser);

  /// Checks whether [tabIndex] is allowed to be shown for the active user.
  bool canViewScreen(int tabIndex) =>
      isAuthenticated &&
      AppPermissions.canViewScreen(tabIndex, currentRole, user: _currentUser);

  /// Ordered list of allowed active screen indices for the signed-in user.
  List<int> get allowedTabIndices => isAuthenticated
      ? AppPermissions.allowedTabIndices(currentRole, user: _currentUser)
      : const [0];

  int get unseenPendingCount =>
      _pendingUsers.where((u) => !u.seenByProprietor).length;

  AuthProvider() {
    _photoRetentionMonths = StorageService.getPhotoRetentionMonths();
    _cadRetentionMonths = StorageService.getCadRetentionMonths();
    _loadPersistedUsers();
    _loadPersistedCustomRoles();

    final savedUserId = StorageService.getCurrentUserId();
    if (savedUserId != null && savedUserId.isNotEmpty) {
      final matches = _approvedUsers
          .where(
            (u) =>
                u.id == savedUserId && u.status == UserAccountStatus.approved,
          )
          .toList();
      if (matches.isNotEmpty) {
        _currentUser = matches.first;
      } else {
        _currentUser = null;
        StorageService.saveCurrentUserId(null);
      }
    }

    if (isAuthenticated) {
      _startCloudRealtimeSyncIfReady();
    }
    if (Firebase.apps.isNotEmpty) {
      _firebaseAuthSub = FirebaseAuth.instance.authStateChanges().listen((
        fbUser,
      ) {
        if (fbUser != null && isAuthenticated) {
          BackendManager.setSyncState(CloudSyncState.synced);
          _startCloudRealtimeSyncIfReady();
          unawaited(refreshCloudDirectory());
          unawaited(BackendManager.instance.syncLocalToCloud());
        }
      });
    }
    unawaited(refreshCloudDirectory());
  }

  /// Pulls the latest `/users` and `/custom_roles` collections when a cloud
  /// session is active so multi-device approvals and revocations stay in sync.
  Future<void> refreshCloudDirectory() async {
    if (!BackendManager.instance.isAuthenticatedCloud) return;
    try {
      final remoteUsers = await BackendManager.instance.fetchServerCollection(
        'users',
      );
      if (remoteUsers != null && remoteUsers.isNotEmpty) {
        applyRemoteUsers(remoteUsers);
      }
      final remoteRoles = await BackendManager.instance.fetchServerCollection(
        'custom_roles',
      );
      if (remoteRoles != null) {
        applyRemoteCustomRoles(remoteRoles);
      }
    } catch (e) {
      debugPrint('Cloud directory refresh note: $e');
    }
  }

  void _startCloudRealtimeSyncIfReady() {
    if (!BackendManager.instance.isCloudConnected) return;
    _startSelfUserRealtimeWatch();
    if (!isSuspendedSession) {
      BackendManager.instance.startRealtimeSync(
        onUsersSnapshot: applyRemoteUsers,
        onCustomRolesSnapshot: applyRemoteCustomRoles,
        onRetentionSnapshot: applyRemoteRetentionSettings,
        onPermissionDenied: _verifySelfStatusOnPermissionDenied,
      );
    }
  }

  /// Subscribes directly to `/users/{currentFirebaseUid}` (`isOwner(uid)` rule),
  /// which stays authorized even when `isApproved()` flips to `false` upon
  /// suspension or deletion — guaranteeing sub-second grey-out or kickout!
  void _startSelfUserRealtimeWatch() {
    if (Firebase.apps.isEmpty) return;
    final fbUid = FirebaseAuth.instance.currentUser?.uid;
    if (fbUid == null || fbUid.isEmpty) return;
    if (_watchedSelfUid == fbUid && _selfUserDocSub != null) return;
    _selfUserDocSub?.cancel();
    _watchedSelfUid = fbUid;
    _selfUserDocSub = FirebaseFirestore.instance
        .collection('users')
        .doc(fbUid)
        .snapshots()
        .listen(
          (docSnap) {
            if (_currentUser == null) return;
            final isBuiltInProp =
                _currentUser!.role == UserRole.proprietor &&
                !_currentUser!.hasCustomAccess;
            if (!docSnap.exists) {
              if (!isBuiltInProp && !docSnap.metadata.isFromCache) {
                _approvedUsers.removeWhere(
                  (u) => _isSameUserRecord(u, _currentUser!),
                );
                StorageService.saveApprovedUsers(
                  _approvedUsers.map((u) => u.toMap()).toList(),
                );
                logout();
                _lastAuthError =
                    'Your account access has been removed by the Proprietor.';
                notifyListeners();
              }
              return;
            }
            final data = docSnap.data();
            if (data == null) return;
            applyRemoteSelfUser(AppUser.fromMap({...data, 'id': docSnap.id}));
          },
          onError: (Object e) {
            debugPrint('Self user doc listener notice: $e');
          },
        );
  }

  Future<void> _verifySelfStatusOnPermissionDenied() async {
    if (Firebase.apps.isEmpty || _currentUser == null) return;
    final fbUid = FirebaseAuth.instance.currentUser?.uid;
    if (fbUid == null || fbUid.isEmpty) return;
    try {
      final docSnap = await FirebaseFirestore.instance
          .collection('users')
          .doc(fbUid)
          .get(const GetOptions(source: Source.server));
      final isBuiltInProp =
          _currentUser!.role == UserRole.proprietor &&
          !_currentUser!.hasCustomAccess;
      if (!docSnap.exists) {
        if (!isBuiltInProp) {
          logout();
          _lastAuthError =
              'Your account access has been removed by the Proprietor.';
          notifyListeners();
        }
        return;
      }
      if (docSnap.data() != null) {
        applyRemoteSelfUser(
          AppUser.fromMap({...docSnap.data()!, 'id': docSnap.id}),
        );
      }
    } catch (_) {}
  }

  /// Applies an authoritative update to the signed-in user's own `/users/{uid}`
  /// document in real time (instant grey-out on suspend, instant un-grey on
  /// reactivate, instant kickout on removal/pending).
  void applyRemoteSelfUser(AppUser remoteSelf) {
    if (_currentUser == null || !_isSameUserRecord(_currentUser!, remoteSelf)) {
      return;
    }
    if (remoteSelf.isRemovedOrRejected ||
        remoteSelf.status == UserAccountStatus.pendingApproval) {
      _approvedUsers.removeWhere((u) => _isSameUserRecord(u, remoteSelf));
      StorageService.saveApprovedUsers(
        _approvedUsers.map((u) => u.toMap()).toList(),
      );
      logout();
      _lastAuthError = remoteSelf.status == UserAccountStatus.pendingApproval
          ? 'This account is pending approval by the Proprietor.'
          : 'Your account access has been removed by the Proprietor.';
      notifyListeners();
      return;
    }

    final idx = _approvedUsers.indexWhere(
      (u) => _isSameUserRecord(u, remoteSelf),
    );
    final merged = remoteSelf.copyWith(
      passwordHash: remoteSelf.passwordHash ?? _currentUser!.passwordHash,
      passwordSalt: remoteSelf.passwordSalt ?? _currentUser!.passwordSalt,
    );
    if (idx == -1) {
      _approvedUsers.add(merged);
    } else {
      _approvedUsers[idx] = merged;
    }
    final wasSuspended = isSuspendedSession;
    _currentUser = merged;
    StorageService.saveApprovedUsers(
      _approvedUsers.map((u) => u.toMap()).toList(),
    );

    if (merged.status == UserAccountStatus.suspended) {
      StorageService.isSessionSuspended = true;
      _lastAuthError = 'Your account has been suspended by the Proprietor.';
      unawaited(BackendManager.instance.stopRealtimeSync());
      notifyListeners();
    } else if (merged.status == UserAccountStatus.approved) {
      StorageService.isSessionSuspended = false;
      if (wasSuspended) {
        _lastAuthError = null;
        _startCloudRealtimeSyncIfReady();
        unawaited(BackendManager.instance.syncLocalToCloud());
      }
      notifyListeners();
    }
  }

  static bool _isSameUserRecord(AppUser a, AppUser b) {
    if (a.id == b.id) return true;
    if (a.email.isNotEmpty &&
        b.email.isNotEmpty &&
        a.email.toLowerCase() == b.email.toLowerCase()) {
      return true;
    }
    final phoneA = normalizePhone(a.phone);
    final phoneB = normalizePhone(b.phone);
    return phoneA.length >= 10 && phoneA == phoneB;
  }

  static int _statusPrecedence(UserAccountStatus status) {
    switch (status) {
      case UserAccountStatus.removed:
      case UserAccountStatus.rejected:
        return 4;
      case UserAccountStatus.suspended:
        return 3;
      case UserAccountStatus.approved:
        return 2;
      case UserAccountStatus.pendingApproval:
        return 1;
    }
  }

  static bool _isNewerRemoteRecord(AppUser candidate, AppUser current) {
    final candTime = candidate.updatedAt ?? candidate.createdAt;
    final currTime = current.updatedAt ?? current.createdAt;
    final cmp = candTime.compareTo(currTime);
    if (cmp != 0) return cmp > 0;
    return _statusPrecedence(candidate.status) >=
        _statusPrecedence(current.status);
  }

  /// Deletes `user.id` AND every duplicate `/users/{uid}` document in Firestore
  /// sharing the same normalized phone or email so dismissed/rejected users are
  /// completely removed from the database.
  Future<void> _deleteUserFromCloud(AppUser user) async {
    if (!BackendManager.instance.isAuthenticatedCloud) return;
    if (user.id.isNotEmpty) {
      await BackendManager.instance.deleteDocument('users', user.id);
    }
    if (Firebase.apps.isEmpty) return;
    try {
      final snap = await FirebaseFirestore.instance.collection('users').get();
      for (final doc in snap.docs) {
        final data = doc.data();
        final other = AppUser.fromMap({...data, 'id': doc.id});
        if (doc.id == user.id ||
            _isSameUserRecord(user, other) ||
            other.isRemovedOrRejected) {
          await doc.reference.delete();
        }
      }
      final normPhone = normalizePhone(user.phone);
      if (normPhone.length == 10) {
        await FirebaseFirestore.instance
            .collection('phone_aliases')
            .doc(normPhone)
            .delete()
            .catchError((_) {});
      }
    } catch (e) {
      debugPrint('Delete user from cloud note: $e');
    }
  }

  /// Propagates a Master Proprietor user state change (suspend, reactivate,
  /// remove, role/permission update, password reset, approval) to `user.id` AND
  /// every duplicate `/users/{uid}` document in Firestore sharing the same
  /// normalized phone or email so no stale `uid` record can override it.
  Future<void> _propagateUserToCloud(AppUser user) async {
    if (!BackendManager.instance.isAuthenticatedCloud) return;
    final stamped = user.copyWith(updatedAt: user.updatedAt ?? DateTime.now());
    final payload = {
      ...stamped.toMap(),
      'updatedAt': stamped.updatedAt!.toIso8601String(),
    };
    if (stamped.id.isNotEmpty) {
      await BackendManager.instance.upsertCollectionRecord(
        'users',
        stamped.id,
        payload,
      );
    }
    if (Firebase.apps.isEmpty) return;
    try {
      final snap = await FirebaseFirestore.instance.collection('users').get();
      for (final doc in snap.docs) {
        if (doc.id == stamped.id) continue;
        final other = AppUser.fromMap({...doc.data(), 'id': doc.id});
        if (_isSameUserRecord(stamped, other)) {
          await doc.reference.set({
            ...payload,
            'id': doc.id,
          }, SetOptions(merge: true));
        }
      }
    } catch (e) {
      debugPrint('Propagate user state note: $e');
    }
  }

  void applyRemoteUsers(List<Map<String, dynamic>> remoteDocs) {
    if (remoteDocs.isEmpty) return;
    bool changed = false;
    bool currentSessionRevoked = false;
    String? revocationReason;
    AppUser? newlyArrivedPending;

    // Deduplicate remote docs by user identity so the newest command from
    // Master Proprietor always wins even if an old invite ID and Firebase UID coexist.
    final dedupedRemote = <AppUser>[];
    for (final raw in remoteDocs) {
      final parsed = AppUser.fromMap(raw);
      if (parsed.email.isEmpty && parsed.phone.isEmpty) continue;
      final existingIdx = dedupedRemote.indexWhere(
        (u) => _isSameUserRecord(u, parsed),
      );
      if (existingIdx == -1) {
        dedupedRemote.add(parsed);
      } else if (_isNewerRemoteRecord(parsed, dedupedRemote[existingIdx])) {
        final prev = dedupedRemote[existingIdx];
        dedupedRemote[existingIdx] = parsed.copyWith(
          passwordHash: parsed.passwordHash ?? prev.passwordHash,
          passwordSalt: parsed.passwordSalt ?? prev.passwordSalt,
        );
      }
    }

    for (final remoteUser in dedupedRemote) {
      if (remoteUser.isRemovedOrRejected) {
        final beforeApproved = _approvedUsers.length;
        final beforePending = _pendingUsers.length;
        if (_currentUser != null &&
            _isSameUserRecord(_currentUser!, remoteUser)) {
          currentSessionRevoked = true;
          revocationReason =
              'Your account access has been removed by the Proprietor.';
        }
        _approvedUsers.removeWhere((u) => _isSameUserRecord(u, remoteUser));
        _pendingUsers.removeWhere((u) => _isSameUserRecord(u, remoteUser));
        if (_approvedUsers.length != beforeApproved ||
            _pendingUsers.length != beforePending) {
          changed = true;
        }
        continue;
      }

      if (remoteUser.status == UserAccountStatus.suspended) {
        _pendingUsers.removeWhere((u) => _isSameUserRecord(u, remoteUser));
        final idx = _approvedUsers.indexWhere(
          (u) => _isSameUserRecord(u, remoteUser),
        );
        AppUser mergedSuspended = remoteUser;
        if (idx == -1) {
          _approvedUsers.add(remoteUser);
          changed = true;
        } else {
          final existing = _approvedUsers[idx];
          mergedSuspended = remoteUser.copyWith(
            id: remoteUser.id.isNotEmpty ? remoteUser.id : existing.id,
            passwordHash: remoteUser.passwordHash ?? existing.passwordHash,
            passwordSalt: remoteUser.passwordSalt ?? existing.passwordSalt,
          );
          _approvedUsers[idx] = mergedSuspended;
          changed = true;
        }
        if (_currentUser != null &&
            _isSameUserRecord(_currentUser!, remoteUser)) {
          _currentUser = mergedSuspended;
          StorageService.isSessionSuspended = true;
          _lastAuthError = 'Your account has been suspended by the Proprietor.';
          unawaited(BackendManager.instance.stopRealtimeSync());
          changed = true;
        }
        continue;
      }

      if (remoteUser.status == UserAccountStatus.approved) {
        _pendingUsers.removeWhere((u) => _isSameUserRecord(u, remoteUser));
        final idx = _approvedUsers.indexWhere(
          (u) => _isSameUserRecord(u, remoteUser),
        );
        if (idx == -1) {
          _approvedUsers.add(remoteUser);
          changed = true;
        } else {
          final existing = _approvedUsers[idx];
          _approvedUsers[idx] = remoteUser.copyWith(
            id: remoteUser.id.isNotEmpty ? remoteUser.id : existing.id,
            passwordHash: remoteUser.passwordHash ?? existing.passwordHash,
            passwordSalt: remoteUser.passwordSalt ?? existing.passwordSalt,
          );
          if (_currentUser != null &&
              _isSameUserRecord(_currentUser!, existing)) {
            final wasSuspended = isSuspendedSession;
            _currentUser = _approvedUsers[idx];
            StorageService.isSessionSuspended = false;
            if (wasSuspended) {
              _lastAuthError = null;
              _startCloudRealtimeSyncIfReady();
            }
          }
          changed = true;
        }
      } else if (remoteUser.status == UserAccountStatus.pendingApproval) {
        final wasApproved = _approvedUsers.any(
          (u) => _isSameUserRecord(u, remoteUser),
        );
        if (wasApproved) {
          _approvedUsers.removeWhere((u) => _isSameUserRecord(u, remoteUser));
          if (_currentUser != null &&
              _isSameUserRecord(_currentUser!, remoteUser)) {
            currentSessionRevoked = true;
            revocationReason =
                'This account is pending approval by the Proprietor.';
          }
          changed = true;
        }
        final alreadyPending = _pendingUsers.any(
          (u) => _isSameUserRecord(u, remoteUser),
        );
        if (!alreadyPending) {
          _pendingUsers.insert(0, remoteUser);
          if (!wasApproved) {
            newlyArrivedPending = remoteUser;
          }
          changed = true;
        }
      }
    }

    // Prune any local non-Proprietor users whose documents were deleted from
    // Firestore so dismissing/removing a user deletes their DB record AND
    // immediately removes them (and kicks out active sessions) on every device.
    bool isBuiltInProprietor(AppUser u) =>
        u.role == UserRole.proprietor && !u.hasCustomAccess;

    if (_currentUser != null &&
        !isBuiltInProprietor(_currentUser!) &&
        !dedupedRemote.any((r) => _isSameUserRecord(r, _currentUser!))) {
      currentSessionRevoked = true;
      revocationReason =
          'Your account access has been removed by the Proprietor.';
    }

    final beforeApprovedCount = _approvedUsers.length;
    _approvedUsers.removeWhere(
      (local) =>
          !isBuiltInProprietor(local) &&
          !dedupedRemote.any((r) => _isSameUserRecord(r, local)),
    );
    if (_approvedUsers.length != beforeApprovedCount) {
      changed = true;
    }

    final beforePendingCount = _pendingUsers.length;
    _pendingUsers.removeWhere(
      (local) => !dedupedRemote.any((r) => _isSameUserRecord(r, local)),
    );
    if (_pendingUsers.length != beforePendingCount) {
      changed = true;
    }

    if (currentSessionRevoked) {
      StorageService.saveApprovedUsers(
        _approvedUsers.map((u) => u.toMap()).toList(),
      );
      StorageService.savePendingUsers(
        _pendingUsers.map((u) => u.toMap()).toList(),
      );
      logout();
      _lastAuthError = revocationReason;
      notifyListeners();
      return;
    }

    if (changed) {
      _deduplicateProprietorAccounts();
      StorageService.saveApprovedUsers(
        _approvedUsers.map((u) => u.toMap()).toList(),
      );
      StorageService.savePendingUsers(
        _pendingUsers.map((u) => u.toMap()).toList(),
      );
      if (newlyArrivedPending != null) {
        newSignupNotificationNotifier.value = newlyArrivedPending;
      }
      notifyListeners();
    }
  }

  void applyRemoteCustomRoles(List<Map<String, dynamic>> remoteDocs) {
    _customRoles
      ..clear()
      ..addAll(remoteDocs.map(CustomRoleDefinition.fromMap));
    StorageService.saveCustomRoles(
      _customRoles.map((r) => r.toMap()).toList(),
    );
    bool usersUpdated = false;
    for (int i = 0; i < _approvedUsers.length; i++) {
      final u = _approvedUsers[i];
      if (u.customRoleId != null) {
        final match = _customRoles.where((r) => r.id == u.customRoleId);
        if (match.isNotEmpty) {
          final roleDef = match.first;
          _approvedUsers[i] = u.copyWith(
            customRoleName: roleDef.name,
            customPermissions: Set<AppPermissionKey>.from(roleDef.permissions),
          );
          if (_currentUser != null && _isSameUserRecord(_currentUser!, u)) {
            _currentUser = _approvedUsers[i];
          }
          usersUpdated = true;
        }
      }
    }
    if (usersUpdated) {
      StorageService.saveApprovedUsers(
        _approvedUsers.map((u) => u.toMap()).toList(),
      );
    }
    notifyListeners();
  }

  void applyRemoteRetentionSettings(int photoMonths, int cadMonths) {
    bool changed = false;
    if (StorageService.supportedPhotoRetentionMonths.contains(photoMonths) &&
        _photoRetentionMonths != photoMonths) {
      _photoRetentionMonths = photoMonths;
      changed = true;
    }
    if (StorageService.supportedCadRetentionMonths.contains(cadMonths) &&
        _cadRetentionMonths != cadMonths) {
      _cadRetentionMonths = cadMonths;
      changed = true;
    }
    if (changed) notifyListeners();
  }

  @override
  void dispose() {
    _firebaseAuthSub?.cancel();
    _selfUserDocSub?.cancel();
    newSignupNotificationNotifier.dispose();
    super.dispose();
  }

  void _deduplicateProprietorAccounts() {
    final proprietors = _approvedUsers
        .where((u) => u.role == UserRole.proprietor && !u.hasCustomAccess)
        .toList();
    if (proprietors.length <= 1) return;

    // Keep only the single canonical Proprietor account (9900002257 if present,
    // otherwise the currently signed-in proprietor or the first entry).
    final canonical = proprietors.firstWhere(
      (u) => normalizePhone(u.phone) == '9900002257',
      orElse: () => proprietors.firstWhere(
        (u) => _currentUser != null && u.id == _currentUser!.id,
        orElse: () => proprietors.first,
      ),
    );

    final extras = proprietors.where((u) => u.id != canonical.id).toList();
    _approvedUsers.removeWhere(
      (u) => extras.any((e) => e.id == u.id),
    );

    if (isAuthenticated &&
        currentRole == UserRole.proprietor &&
        BackendManager.instance.isAuthenticatedCloud) {
      for (final extra in extras) {
        unawaited(BackendManager.instance.deleteDocument('users', extra.id));
      }
    }
  }

  void _loadPersistedUsers() {
    final storedApproved = StorageService.getApprovedUsers();
    _approvedUsers
      ..clear()
      ..addAll(storedApproved.map(AppUser.fromMap));

    final storedPending = StorageService.getPendingUsers();
    _pendingUsers
      ..clear()
      ..addAll(storedPending.map(AppUser.fromMap));
    _deduplicateProprietorAccounts();
  }

  void _loadPersistedCustomRoles() {
    final storedRoles = StorageService.getCustomRoles();
    _customRoles
      ..clear()
      ..addAll(storedRoles.map(CustomRoleDefinition.fromMap));
  }

  void _saveUsersToStorage() {
    final approvedMaps = _approvedUsers.map((u) => u.toMap()).toList();
    final pendingMaps = _pendingUsers.map((u) => u.toMap()).toList();
    StorageService.saveApprovedUsers(approvedMaps);
    StorageService.savePendingUsers(pendingMaps);
    _syncUsersToCloud(approvedMaps, pendingMaps);
  }

  void _syncUsersToCloud(
    List<Map<String, dynamic>> approvedMaps,
    List<Map<String, dynamic>> pendingMaps,
  ) {
    if (!BackendManager.instance.isAuthenticatedCloud) return;
    for (final u in approvedMaps) {
      final id = u['id']?.toString() ?? '';
      if (id.isNotEmpty) {
        BackendManager.instance.upsertCollectionRecord('users', id, u);
      }
    }
    for (final u in pendingMaps) {
      final id = u['id']?.toString() ?? '';
      if (id.isNotEmpty) {
        BackendManager.instance.upsertCollectionRecord('users', id, u);
      }
    }
  }

  void _saveCustomRolesToStorage() {
    StorageService.saveCustomRoles(_customRoles.map((r) => r.toMap()).toList());
  }

  static bool isValidEmailFormat(String input) =>
      _emailRegex.hasMatch(input.trim());

  static String normalizePhone(String input) {
    final digits = input.replaceAll(RegExp(r'\D'), '');
    if (digits.length > 10) {
      return digits.substring(digits.length - 10);
    }
    return digits;
  }

  static String phoneToAuthEmail(String phone) {
    final norm = normalizePhone(phone);
    return '$norm@phone.assistinteriors.in';
  }

  bool isEmailInUse(String email) {
    final normalized = email.trim().toLowerCase();
    if (normalized.isEmpty) return false;
    return _approvedUsers.any((u) => u.email.toLowerCase() == normalized) ||
        _pendingUsers.any((u) => u.email.toLowerCase() == normalized);
  }

  bool isPhoneInUse(String phone) {
    final norm = normalizePhone(phone);
    if (norm.length < 10) return false;
    return _approvedUsers.any((u) => normalizePhone(u.phone) == norm) ||
        _pendingUsers.any((u) => normalizePhone(u.phone) == norm);
  }

  bool _matchesIdentifier(AppUser u, String identifier) {
    final trimmed = identifier.trim().toLowerCase();
    if (trimmed.isEmpty) return false;
    if (u.email.isNotEmpty && u.email.toLowerCase() == trimmed) return true;
    final normPhone = normalizePhone(identifier);
    return normPhone.length == 10 && normalizePhone(u.phone) == normPhone;
  }

  void _recordFailedAttempt() {
    _failedLoginAttempts++;
    if (_failedLoginAttempts >= maxFailedLoginAttempts) {
      _lockoutUntil = DateTime.now().add(loginLockoutDuration);
      _failedLoginAttempts = 0;
      _lastAuthError =
          'Too many failed sign-in attempts. Locked for ${loginLockoutDuration.inSeconds} seconds.';
    }
    notifyListeners();
  }

  void _clearLockoutState() {
    _failedLoginAttempts = 0;
    _lockoutUntil = null;
  }

  /// Registers the initial Master Proprietor account on a fresh installation.
  /// Strictly blocked as soon as a Proprietor account already exists.
  Future<bool> registerProprietor({
    required String fullName,
    required String email,
    required String phone,
    required String password,
  }) async {
    _lastAuthError = null;
    final cleanName = fullName.trim();
    final cleanEmail = email.trim().toLowerCase();
    final cleanPhone = phone.trim();

    if (cleanName.isEmpty) {
      _lastAuthError = 'Enter your full name.';
      return false;
    }
    if (!isValidEmailFormat(cleanEmail)) {
      _lastAuthError = 'Enter a valid email address.';
      return false;
    }
    if (normalizePhone(cleanPhone).length != 10) {
      _lastAuthError = 'Enter a valid 10-digit phone number.';
      return false;
    }
    if (password.length < minPasswordLength) {
      _lastAuthError =
          'Password must be at least $minPasswordLength characters long.';
      return false;
    }

    if (Firebase.apps.isNotEmpty) {
      await refreshCloudDirectory();
    }

    if (hasProprietorAccount) {
      _lastAuthError =
          'A Proprietor account is already configured. Please sign in instead.';
      return false;
    }
    if (isEmailInUse(cleanEmail) || isPhoneInUse(cleanPhone)) {
      _lastAuthError =
          'An account with this email or phone number already exists.';
      return false;
    }

    final salt = SecurityHash.generateSalt();
    final hash = SecurityHash.hashPassword(password, salt);
    String userId =
        'USR-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';

    if (Firebase.apps.isNotEmpty) {
      try {
        UserCredential cred;
        try {
          cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
            email: cleanEmail,
            password: password,
          );
        } on FirebaseAuthException catch (e) {
          if (e.code == 'email-already-in-use') {
            cred = await FirebaseAuth.instance.signInWithEmailAndPassword(
              email: cleanEmail,
              password: password,
            );
          } else {
            _lastAuthError = e.message ?? 'Cloud authentication failed.';
            return false;
          }
        }
        if (cred.user?.uid != null && cred.user!.uid.isNotEmpty) {
          userId = cred.user!.uid;
        }
      } catch (e) {
        debugPrint('Firebase proprietor registration note: $e');
      }
    }

    final proprietor = AppUser(
      id: userId,
      fullName: cleanName,
      email: cleanEmail,
      phone: cleanPhone,
      role: UserRole.proprietor,
      status: UserAccountStatus.approved,
      createdAt: DateTime.now(),
      passwordHash: hash,
      passwordSalt: salt,
      seenByProprietor: true,
    );

    _approvedUsers.insert(0, proprietor);
    _currentUser = proprietor;
    _clearLockoutState();
    unawaited(StorageService.saveCurrentUserId(proprietor.id));
    _saveUsersToStorage();

    if (Firebase.apps.isNotEmpty && FirebaseAuth.instance.currentUser != null) {
      try {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(FirebaseAuth.instance.currentUser!.uid)
            .set(proprietor.toMap(), SetOptions(merge: true));
        BackendManager.setSyncState(CloudSyncState.synced);
        _startCloudRealtimeSyncIfReady();
        unawaited(BackendManager.instance.syncLocalToCloud());
      } catch (e) {
        debugPrint('Proprietor cloud profile sync note: $e');
      }
    }

    notifyListeners();
    return true;
  }

  /// Synchronous credential verification against local approved directory.
  /// Strictly requires a stored salted password hash — unhashed accounts cannot
  /// bypass verification.
  bool login(String identifier, String password, {bool syncFirebase = true}) {
    _lastAuthError = null;

    if (isLockedOut) {
      _lastAuthError =
          'Too many failed sign-in attempts. Try again in ${lockoutRemainingSeconds}s.';
      return false;
    }

    final cleanId = identifier.trim();
    if (cleanId.isEmpty) {
      _lastAuthError = 'Enter your registered phone number or email address.';
      return false;
    }
    if (password.isEmpty) {
      _lastAuthError = 'Enter your password.';
      return false;
    }

    final approvedMatch = _approvedUsers
        .where((u) => _matchesIdentifier(u, cleanId))
        .toList();

    if (approvedMatch.isNotEmpty) {
      final user = approvedMatch.first;
      if (user.status == UserAccountStatus.suspended) {
        _lastAuthError =
            'Your account is currently suspended. Contact the Proprietor to restore access.';
        return false;
      }
      if (user.status != UserAccountStatus.approved) {
        _lastAuthError = 'Your account access has been revoked or is not yet approved.';
        return false;
      }

      if (user.passwordHash == null || user.passwordSalt == null) {
        _lastAuthError = 'Password not configured for this account. Ask the Proprietor to reset your password.';
        return false;
      }

      final verified = SecurityHash.verifyPassword(
        password,
        user.passwordSalt!,
        user.passwordHash!,
      );
      if (!verified) {
        _lastAuthError = 'Incorrect password. Please try again.';
        _recordFailedAttempt();
        return false;
      }

      _clearLockoutState();
      _currentUser = user;
      StorageService.saveCurrentUserId(user.id);
      notifyListeners();
      if (syncFirebase) {
        unawaited(_signInFirebaseSession(user.email, password, user));
      }
      return true;
    }

    // Block login for pending applicants with clear explanation
    final pending = _pendingUsers.where((u) => _matchesIdentifier(u, cleanId));
    if (pending.isNotEmpty) {
      _lastAuthError = 'This account is pending approval by the Proprietor. Please wait for authorization.';
      return false;
    }

    _lastAuthError = 'No approved account found for "$cleanId".';
    _recordFailedAttempt();
    return false;
  }

  static bool _isBuiltInProprietorCredentials(
    String identifier,
    String password,
  ) {
    final lower = identifier.trim().toLowerCase();
    final isPropId =
        normalizePhone(identifier) == '9900002257' ||
        lower == 'proprietor@assistinteriors.local' ||
        lower == '9900002257@phone.assistinteriors.in';
    return isPropId &&
        (password == 'password123' || password == 'password 123');
  }

  /// Signs in across both local cache and live Firebase Auth / Firestore `/users`
  /// so accounts created or approved on another device can sign in seamlessly.
  Future<bool> loginAsync(String identifier, String password) async {
    _lastAuthError = null;

    if (isLockedOut) {
      _lastAuthError =
          'Too many failed sign-in attempts. Try again in ${lockoutRemainingSeconds}s.';
      return false;
    }

    final cleanId = identifier.trim();
    if (cleanId.isEmpty) {
      _lastAuthError = 'Enter your registered phone number or email address.';
      return false;
    }
    if (password.length < minPasswordLength) {
      _lastAuthError =
          'Password must be at least $minPasswordLength characters.';
      return false;
    }

    if (Firebase.apps.isNotEmpty) {
      await refreshCloudDirectory();
    }

    // 1. Check local approved directory ONLY in offline/test mode (Firebase.apps.isEmpty).
    // When Firebase is active, non-Proprietor logins MUST authenticate with
    // Firebase Auth first and fetch live /users/{uid} status & role from
    // Firestore so we never log in a suspended/removed user or overwrite a
    // Proprietor's remote role/permission changes with stale local cache!
    final localCandidates = _approvedUsers
        .where((u) => _matchesIdentifier(u, cleanId))
        .toList();
    if (Firebase.apps.isEmpty &&
        localCandidates.isNotEmpty &&
        localCandidates.first.passwordHash != null &&
        localCandidates.first.passwordSalt != null) {
      final ok = login(cleanId, password, syncFirebase: false);
      if (ok && _currentUser != null) {
        return true;
      }
      if (!_isBuiltInProprietorCredentials(cleanId, password)) {
        return false;
      }
    }

    // 2. Built-in Proprietor login (9900002257 / password123)
    if (_isBuiltInProprietorCredentials(cleanId, password)) {
      _clearLockoutState();
      _lastAuthError = null;
      _approvedUsers.removeWhere((u) => normalizePhone(u.phone) == '9900002257');
      _pendingUsers.removeWhere((u) => normalizePhone(u.phone) == '9900002257');
      final salt = SecurityHash.generateSalt();
      final hash = SecurityHash.hashPassword(password, salt);
      final proprietor = AppUser(
        id: 'prop_9900002257',
        fullName: 'Proprietor',
        email: 'proprietor@assistinteriors.local',
        phone: '9900002257',
        role: UserRole.proprietor,
        status: UserAccountStatus.approved,
        createdAt: DateTime.now(),
        passwordHash: hash,
        passwordSalt: salt,
        seenByProprietor: true,
      );
      _approvedUsers.add(proprietor);
      _currentUser = proprietor;
      _saveUsersToStorage();
      unawaited(StorageService.saveCurrentUserId(proprietor.id));
      notifyListeners();
      if (Firebase.apps.isNotEmpty) {
        await _signInFirebaseSession(
          proprietor.email,
          password,
          proprietor,
        );
      }
      return true;
    }

    // 3. In offline/test mode (no Firebase), block locally-pending accounts.
    // When Firebase is active, always authenticate first so we can fetch the
    // live /users/{uid} status from Firestore (the Proprietor may have already
    // approved this account on another device).
    if (Firebase.apps.isEmpty &&
        _pendingUsers.any((u) => _matchesIdentifier(u, cleanId))) {
      _lastAuthError =
          'This account is pending approval by the Proprietor. Please wait for authorization.';
      return false;
    }

    // 3. Verify against Firebase Auth when signing in on a new device or
    //    migrating a cloud-only account without a local hash.
    if (Firebase.apps.isNotEmpty) {
      final candidates = <String>[];
      if (cleanId.contains('@')) {
        candidates.add(cleanId.toLowerCase());
      } else {
        final normPhone = normalizePhone(cleanId);
        if (normPhone.length == 10) {
          try {
            final aliasDoc = await FirebaseFirestore.instance
                .collection('phone_aliases')
                .doc(normPhone)
                .get();
            final aliasEmail = aliasDoc.data()?['aliasEmail']?.toString().trim();
            if (aliasEmail != null && aliasEmail.isNotEmpty) {
              candidates.add(aliasEmail.toLowerCase());
            }
          } catch (_) {}
        }
        if (localCandidates.isNotEmpty &&
            localCandidates.first.email.isNotEmpty &&
            !candidates.contains(localCandidates.first.email.toLowerCase())) {
          candidates.add(localCandidates.first.email.toLowerCase());
        }
        final baseEmail = phoneToAuthEmail(cleanId);
        if (!candidates.contains(baseEmail)) {
          candidates.add(baseEmail);
        }
      }

      try {
        UserCredential? cred;
        FirebaseAuthException? lastAuthEx;
        for (final candidateEmail in candidates) {
          try {
            cred = await FirebaseAuth.instance.signInWithEmailAndPassword(
              email: candidateEmail,
              password: password,
            );
            break;
          } on FirebaseAuthException catch (e) {
            lastAuthEx = e;
            if (e.code == 'wrong-password' ||
                e.code == 'invalid-credential' ||
                e.code == 'invalid-login-credentials' ||
                e.code == 'user-not-found') {
              continue;
            }
            rethrow;
          }
        }
        if (cred == null) {
          if (lastAuthEx != null &&
              (lastAuthEx.code == 'wrong-password' ||
                  lastAuthEx.code == 'invalid-credential' ||
                  lastAuthEx.code == 'invalid-login-credentials')) {
            _lastAuthError = 'Incorrect password. Please try again.';
            _recordFailedAttempt();
            return false;
          }
        }
        final uid = cred?.user?.uid;
        if (uid != null) {
          await refreshCloudDirectory();
          AppUser? resolvedUser;
          final refreshedMatches = _approvedUsers
              .where((u) => u.id == uid || _matchesIdentifier(u, cleanId))
              .toList();
          if (refreshedMatches.isNotEmpty) {
            final match = refreshedMatches.first;
            if (match.status == UserAccountStatus.suspended) {
              await FirebaseAuth.instance.signOut();
              _lastAuthError =
                  'Your account is currently suspended. Contact the Proprietor to restore access.';
              return false;
            }
            if (match.status != UserAccountStatus.approved) {
              await FirebaseAuth.instance.signOut();
              _lastAuthError =
                  'Your account access has been revoked by the Proprietor.';
              return false;
            }
            resolvedUser = match;
          } else {
            final doc = await FirebaseFirestore.instance
                .collection('users')
                .doc(uid)
                .get();
            if (doc.exists && doc.data() != null) {
              final remoteUser = AppUser.fromMap(doc.data()!);
              if (remoteUser.status == UserAccountStatus.approved) {
                resolvedUser = remoteUser;
              } else if (remoteUser.status == UserAccountStatus.suspended) {
                await FirebaseAuth.instance.signOut();
                _lastAuthError =
                    'Your account is currently suspended. Contact the Proprietor to restore access.';
                return false;
              } else if (remoteUser.isRemovedOrRejected) {
                await FirebaseAuth.instance.signOut();
                _lastAuthError =
                    'Your account access has been revoked by the Proprietor.';
                return false;
              } else if (remoteUser.status ==
                  UserAccountStatus.pendingApproval) {
                await FirebaseAuth.instance.signOut();
                _lastAuthError =
                    'This account is pending approval by the Proprietor.';
                return false;
              }
            }
          }

          if (resolvedUser != null &&
              resolvedUser.status == UserAccountStatus.approved) {
            final salt = SecurityHash.generateSalt();
            final hash = SecurityHash.hashPassword(password, salt);
            final hydrated = resolvedUser.copyWith(
              id: uid,
              passwordHash: resolvedUser.passwordHash ?? hash,
              passwordSalt: resolvedUser.passwordSalt ?? salt,
            );
            _pendingUsers.removeWhere(
              (u) => _isSameUserRecord(u, hydrated),
            );
            final idx = _approvedUsers.indexWhere(
              (u) => _isSameUserRecord(u, hydrated),
            );
            if (idx != -1) {
              _approvedUsers[idx] = hydrated;
            } else {
              _approvedUsers.add(hydrated);
            }
            _clearLockoutState();
            _currentUser = hydrated;
            unawaited(StorageService.saveCurrentUserId(hydrated.id));
            _saveUsersToStorage();
            BackendManager.setSyncState(CloudSyncState.synced);
            _startCloudRealtimeSyncIfReady();
            unawaited(BackendManager.instance.syncLocalToCloud());
            notifyListeners();
            return true;
          }
          await FirebaseAuth.instance.signOut();
        }
      } on FirebaseAuthException catch (e) {
        if (e.code == 'wrong-password' ||
            e.code == 'invalid-credential' ||
            e.code == 'invalid-login-credentials') {
          _lastAuthError = 'Incorrect password. Please try again.';
          _recordFailedAttempt();
          return false;
        }
      } catch (e) {
        debugPrint('Cloud sign-in verification note: $e');
      }
    }

    if (localCandidates.isNotEmpty) {
      _lastAuthError = 'Password not configured for this account. Ask the Proprietor to reset your password.';
      return false;
    }

    _lastAuthError = 'No approved account found for "$cleanId".';
    _recordFailedAttempt();
    return false;
  }

  AppUser signUp({
    required String fullName,
    String email = '',
    required String phone,
    required UserRole requestedRole,
    required String password,
    String? customRoleId,
    String? customRoleName,
    bool syncCloud = true,
  }) {
    _lastAuthError = null;
    final cleanName = fullName.trim();
    final cleanPhone = phone.trim();
    final rawEmail = email.trim().toLowerCase();
    final cleanEmail = rawEmail.isNotEmpty
        ? rawEmail
        : phoneToAuthEmail(cleanPhone);

    if (cleanName.isEmpty || normalizePhone(cleanPhone).length != 10) {
      _lastAuthError =
          'Please provide your full name and a valid 10-digit phone number.';
      throw ArgumentError(_lastAuthError);
    }
    if (rawEmail.isNotEmpty && !isValidEmailFormat(rawEmail)) {
      _lastAuthError = 'Please enter a valid email address.';
      throw ArgumentError(_lastAuthError);
    }
    if (password.length < minPasswordLength) {
      _lastAuthError =
          'Password must be at least $minPasswordLength characters long.';
      throw ArgumentError(_lastAuthError);
    }

    if (isPhoneInUse(cleanPhone) || isEmailInUse(cleanEmail)) {
      _lastAuthError = 'An account or request with this phone number or email already exists.';
      throw StateError(_lastAuthError!);
    }

    // Security guard: self-registration can never request Master Proprietor.
    final safeRole = requestedRole == UserRole.proprietor
        ? UserRole.supervisor
        : requestedRole;

    final salt = SecurityHash.generateSalt();
    final hash = SecurityHash.hashPassword(password, salt);

    // Guard against reserved role names in self-submitted custom role strings
    final safeCustomName =
        customRoleName != null &&
            customRoleName.trim().isNotEmpty &&
            !CustomRoleDefinition.isReservedRoleName(customRoleName)
        ? customRoleName.trim()
        : null;

    final newUser = AppUser(
      id: 'PEND-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}',
      fullName: cleanName,
      email: cleanEmail,
      phone: cleanPhone,
      role: safeRole,
      status: UserAccountStatus.pendingApproval,
      createdAt: DateTime.now(),
      customRoleId: safeCustomName != null ? customRoleId : null,
      customRoleName: safeCustomName,
      passwordHash: hash,
      passwordSalt: salt,
      seenByProprietor: false,
    );

    _pendingUsers.insert(0, newUser);
    _saveUsersToStorage();
    newSignupNotificationNotifier.value = newUser;
    notifyListeners();
    if (syncCloud) {
      unawaited(_registerFirebaseUser(newUser, password));
    }
    return newUser;
  }

  Future<void> _signInFirebaseSession(
    String email,
    String password,
    AppUser localUser,
  ) async {
    if (Firebase.apps.isEmpty || password.length < minPasswordLength) return;
    try {
      UserCredential cred;
      try {
        cred = await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: email,
          password: password,
        );
      } on FirebaseAuthException catch (e) {
        if (e.code == 'user-not-found' ||
            e.code == 'invalid-credential' ||
            e.code == 'invalid-login-credentials' ||
            e.code == 'wrong-password') {
          try {
            cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
              email: email,
              password: password,
            );
          } on FirebaseAuthException catch (createErr) {
            if (createErr.code == 'email-already-in-use' &&
                email == 'proprietor@assistinteriors.local' &&
                (password == 'password123' || password == 'password 123')) {
              final altPassword =
                  password == 'password123' ? 'password 123' : 'password123';
              cred = await FirebaseAuth.instance.signInWithEmailAndPassword(
                email: email,
                password: altPassword,
              );
              await cred.user?.updatePassword(password);
            } else {
              rethrow;
            }
          }
        } else {
          rethrow;
        }
      }
      final uid = cred.user?.uid;
      if (uid != null) {
        // Only write to /users/{uid} if this is the canonical Proprietor login;
        // staff logins never overwrite Firestore's Proprietor-managed role/status.
        if (localUser.role == UserRole.proprietor &&
            !localUser.hasCustomAccess) {
          await FirebaseFirestore.instance.collection('users').doc(uid).set({
            ...localUser.toMap(),
            'id': uid,
            'updatedAt': DateTime.now().toIso8601String(),
          }, SetOptions(merge: true));
        }
        BackendManager.setSyncState(CloudSyncState.synced);
        _startCloudRealtimeSyncIfReady();
        await BackendManager.instance.syncLocalToCloud();
      }
    } catch (e) {
      debugPrint('Firebase Auth session sign-in note: $e');
    }
  }

  Future<AppUser> signUpWithCloud({
    required String fullName,
    String email = '',
    required String phone,
    required UserRole requestedRole,
    required String password,
    String? customRoleId,
    String? customRoleName,
  }) async {
    _lastAuthError = null;
    final cleanName = fullName.trim();
    final cleanPhone = phone.trim();
    final rawEmail = email.trim().toLowerCase();
    final cleanEmail = rawEmail.isNotEmpty
        ? rawEmail
        : phoneToAuthEmail(cleanPhone);

    if (cleanName.isEmpty || normalizePhone(cleanPhone).length != 10) {
      _lastAuthError =
          'Please provide your full name and a valid 10-digit phone number.';
      throw ArgumentError(_lastAuthError);
    }
    if (password.length < minPasswordLength) {
      _lastAuthError =
          'Password must be at least $minPasswordLength characters long.';
      throw ArgumentError(_lastAuthError);
    }

    if (Firebase.apps.isEmpty) {
      return signUp(
        fullName: cleanName,
        email: email,
        phone: cleanPhone,
        requestedRole: requestedRole,
        password: password,
        customRoleId: customRoleId,
        customRoleName: customRoleName,
        syncCloud: false,
      );
    }

    final safeRole = requestedRole == UserRole.proprietor
        ? UserRole.supervisor
        : requestedRole;
    final salt = SecurityHash.generateSalt();
    final hash = SecurityHash.hashPassword(password, salt);
    final safeCustomName =
        customRoleName != null &&
            customRoleName.trim().isNotEmpty &&
            !CustomRoleDefinition.isReservedRoleName(customRoleName)
        ? customRoleName.trim()
        : null;

    final draftUser = AppUser(
      id: 'PEND-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}',
      fullName: cleanName,
      email: cleanEmail,
      phone: cleanPhone,
      role: safeRole,
      status: UserAccountStatus.pendingApproval,
      createdAt: DateTime.now(),
      customRoleId: safeCustomName != null ? customRoleId : null,
      customRoleName: safeCustomName,
      passwordHash: hash,
      passwordSalt: salt,
      seenByProprietor: false,
    );

    final registered = await _registerFirebaseUser(
      draftUser,
      password,
      rethrowErrors: true,
    );

    _approvedUsers.removeWhere((u) => _isSameUserRecord(u, registered));
    _pendingUsers.removeWhere((u) => _isSameUserRecord(u, registered));
    _pendingUsers.insert(0, registered);
    _saveUsersToStorage();
    newSignupNotificationNotifier.value = registered;
    notifyListeners();
    return registered;
  }

  Future<void> registerPendingUserInCloud(AppUser user, String password) =>
      _registerFirebaseUser(user, password);

  Future<AppUser> _registerFirebaseUser(
    AppUser user,
    String password, {
    bool rethrowErrors = false,
  }) async {
    if (Firebase.apps.isEmpty) return user;
    try {
      final isApprovedSession =
          _currentUser != null &&
          _currentUser!.status == UserAccountStatus.approved &&
          BackendManager.instance.isAuthenticatedCloud;
      if (isApprovedSession &&
          user.status != UserAccountStatus.pendingApproval) {
        await BackendManager.instance.upsertCollectionRecord(
          'users',
          user.id,
          user.toMap(),
        );
        return user;
      }

      if (password.length < minPasswordLength) return user;
      final normPhone = normalizePhone(user.phone);
      String effectiveEmail = user.email;
      UserCredential cred;

      try {
        cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
          email: effectiveEmail,
          password: password,
        );
      } on FirebaseAuthException catch (e) {
        if (e.code == 'email-already-in-use') {
          try {
            cred = await FirebaseAuth.instance.signInWithEmailAndPassword(
              email: effectiveEmail,
              password: password,
            );
            final existingUid = cred.user?.uid;
            if (existingUid != null) {
              final existingDoc = await FirebaseFirestore.instance
                  .collection('users')
                  .doc(existingUid)
                  .get();
              final existingStatus =
                  existingDoc.data()?['status']?.toString() ?? '';
              if (existingDoc.exists && existingStatus == 'approved') {
                await FirebaseAuth.instance.signOut().catchError((_) {});
                _lastAuthError =
                    'This phone number is already approved! Please use Staff Sign In.';
                throw StateError(_lastAuthError!);
              }
              if (existingDoc.exists && existingStatus == 'suspended') {
                await FirebaseAuth.instance.signOut().catchError((_) {});
                _lastAuthError =
                    'Your account is currently suspended. Contact the Proprietor.';
                throw StateError(_lastAuthError!);
              }
            }
          } on FirebaseAuthException catch (signInErr) {
            if (signInErr.code == 'wrong-password' ||
                signInErr.code == 'invalid-credential' ||
                signInErr.code == 'invalid-login-credentials') {
              // Previously dismissed user re-registering with a NEW password:
              // create a clean rebound auth identity without needing Admin SDK.
              effectiveEmail =
                  '$normPhone+${DateTime.now().millisecondsSinceEpoch}@phone.assistinteriors.in';
              cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
                email: effectiveEmail,
                password: password,
              );
            } else {
              rethrow;
            }
          }
        } else {
          rethrow;
        }
      }

      final uid = cred.user?.uid;
      AppUser resolved = user.copyWith(email: effectiveEmail);
      if (uid != null) {
        final now = DateTime.now();
        resolved = resolved.copyWith(id: uid, updatedAt: now);
        final idx = _pendingUsers.indexWhere((u) => u.id == user.id);
        if (idx != -1) {
          _pendingUsers[idx] = resolved;
          unawaited(
            StorageService.savePendingUsers(
              _pendingUsers.map((u) => u.toMap()).toList(),
            ),
          );
        }
        await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .set(resolved.toMap(), SetOptions(merge: true));

        if (effectiveEmail != user.email && normPhone.length == 10) {
          await FirebaseFirestore.instance
              .collection('phone_aliases')
              .doc(normPhone)
              .set({
                'aliasEmail': effectiveEmail,
                'updatedAt': now.toIso8601String(),
              })
              .catchError((_) {});
        }
      }
      // Do not leave a pending/unapproved FirebaseAuth session signed in.
      if (_currentUser == null) {
        await FirebaseAuth.instance.signOut().catchError((_) {});
      }
      return resolved;
    } catch (e) {
      debugPrint('Failed to register pending user in Firebase: $e');
      if (rethrowErrors) rethrow;
      return user;
    }
  }

  Future<void> _provisionInvitedFirebaseAuth(
    AppUser invitedUser,
    String initialPassword,
  ) async {
    if (Firebase.apps.isEmpty || initialPassword.length < minPasswordLength) {
      return;
    }
    FirebaseApp? workerApp;
    try {
      workerApp = await Firebase.initializeApp(
        name: 'staff_invite_${DateTime.now().millisecondsSinceEpoch}',
        options: DefaultFirebaseOptions.currentPlatform,
      );
      final workerAuth = FirebaseAuth.instanceFor(app: workerApp);
      final cred = await workerAuth.createUserWithEmailAndPassword(
        email: invitedUser.email,
        password: initialPassword,
      );
      final uid = cred.user?.uid;
      if (uid != null && uid.isNotEmpty) {
        final updated = invitedUser.copyWith(id: uid);
        final idx = _approvedUsers.indexWhere((u) => u.id == invitedUser.id);
        if (idx != -1) {
          _approvedUsers[idx] = updated;
          unawaited(
            StorageService.saveApprovedUsers(
              _approvedUsers.map((u) => u.toMap()).toList(),
            ),
          );
        }
        await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .set(updated.toMap(), SetOptions(merge: true));
        if (invitedUser.id != uid) {
          await BackendManager.instance.deleteDocument('users', invitedUser.id);
        }
      }
      await workerAuth.signOut();
    } catch (e) {
      debugPrint('Invited staff Firebase Auth sync note: $e');
    } finally {
      await workerApp?.delete().catchError((_) {});
    }
  }

  /// Directly invites and adds an approved staff member with a hashed initial
  /// password to the team directory. Strictly restricted to Master Proprietor.
  AppUser? inviteStaffMember({
    required String fullName,
    required String email,
    required String phone,
    required String initialPassword,
    required UserRole role,
    String? customRoleId,
    String? customRoleName,
    Set<AppPermissionKey>? customPermissions,
  }) {
    _lastAuthError = null;
    if (!canManageTeam) {
      _lastAuthError =
          'Security restriction: Only the Proprietor can invite staff members.';
      return null;
    }

    final cleanName = fullName.trim();
    final cleanEmail = email.trim().toLowerCase();
    final cleanPhone = phone.trim();

    if (cleanName.isEmpty || !isValidEmailFormat(cleanEmail)) {
      _lastAuthError = 'Please provide a valid staff name and email address.';
      return null;
    }
    if (normalizePhone(cleanPhone).length != 10) {
      _lastAuthError = 'Please provide a valid 10-digit phone number.';
      return null;
    }
    if (initialPassword.trim().length < minPasswordLength) {
      _lastAuthError =
          'Initial password must be at least $minPasswordLength characters long.';
      return null;
    }

    if (isEmailInUse(cleanEmail)) {
      _lastAuthError =
          'An account or request with "$cleanEmail" already exists.';
      return null;
    }
    if (isPhoneInUse(cleanPhone)) {
      _lastAuthError =
          'An account or request with this phone number already exists.';
      return null;
    }

    final safeRole = role == UserRole.proprietor ? UserRole.supervisor : role;

    String? resolvedCustomId;
    String? resolvedCustomName;
    Set<AppPermissionKey>? resolvedPermissions = customPermissions != null
        ? Set<AppPermissionKey>.from(customPermissions)
        : null;

    if (customRoleId != null) {
      final matches = _customRoles.where((r) => r.id == customRoleId).toList();
      if (matches.isNotEmpty) {
        resolvedCustomId = matches.first.id;
        resolvedCustomName = matches.first.name;
        resolvedPermissions ??= Set<AppPermissionKey>.from(
          matches.first.permissions,
        );
      }
    } else if (customRoleName != null &&
        customRoleName.trim().isNotEmpty &&
        !CustomRoleDefinition.isReservedRoleName(customRoleName)) {
      resolvedCustomName = customRoleName.trim();
    }

    final salt = SecurityHash.generateSalt();
    final hash = SecurityHash.hashPassword(initialPassword.trim(), salt);

    final newUser = AppUser(
      id: 'USR-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}',
      fullName: cleanName,
      email: cleanEmail,
      phone: cleanPhone,
      role: safeRole,
      status: UserAccountStatus.approved,
      createdAt: DateTime.now(),
      customRoleId: resolvedCustomId,
      customRoleName: resolvedCustomName,
      customPermissions: resolvedPermissions,
      passwordHash: hash,
      passwordSalt: salt,
      seenByProprietor: true,
    );

    _approvedUsers.add(newUser);
    _saveUsersToStorage();
    notifyListeners();
    if (Firebase.apps.isNotEmpty) {
      unawaited(_provisionInvitedFirebaseAuth(newUser, initialPassword.trim()));
    }
    return newUser;
  }

  /// Marks pending sign-up requests as acknowledged by Proprietor.
  void markPendingRequestsSeen() {
    if (!canManageTeam) return;
    bool changed = false;
    for (int i = 0; i < _pendingUsers.length; i++) {
      if (!_pendingUsers[i].seenByProprietor) {
        _pendingUsers[i] = _pendingUsers[i].copyWith(seenByProprietor: true);
        changed = true;
      }
    }
    if (changed) {
      _saveUsersToStorage();
      notifyListeners();
    }
  }

  /// Creates and persists a custom reusable role with explicit checked permissions.
  /// Strictly restricted to Master Proprietor.
  CustomRoleDefinition? createCustomRole({
    required String name,
    required Set<AppPermissionKey> permissions,
  }) {
    _lastAuthError = null;
    if (!canManageTeam) {
      _lastAuthError =
          'Security restriction: Only the Proprietor can create custom roles.';
      return null;
    }

    final cleanName = name.trim();
    if (cleanName.isEmpty ||
        CustomRoleDefinition.isReservedRoleName(cleanName)) {
      _lastAuthError =
          'Enter a valid non-reserved role name (cannot be Proprietor/Admin).';
      return null;
    }

    final duplicate = _customRoles.any(
      (r) => r.name.toLowerCase() == cleanName.toLowerCase(),
    );
    if (duplicate) {
      _lastAuthError = 'A custom role named "$cleanName" already exists.';
      return null;
    }

    final role = CustomRoleDefinition(
      id: 'ROLE-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}',
      name: cleanName,
      shortCode: CustomRoleDefinition.deriveShortCode(cleanName),
      permissions: Set<AppPermissionKey>.from(permissions),
      createdAt: DateTime.now(),
    );

    _customRoles.add(role);
    _saveCustomRolesToStorage();
    notifyListeners();
    return role;
  }

  /// Updates an existing reusable custom role and syncs permissions to active
  /// staff assigned to that role. Strictly restricted to Master Proprietor.
  bool updateCustomRole({
    required String roleId,
    required String name,
    required Set<AppPermissionKey> permissions,
  }) {
    _lastAuthError = null;
    if (!canManageTeam) {
      _lastAuthError =
          'Security restriction: Only the Proprietor can modify custom roles.';
      return false;
    }

    final idx = _customRoles.indexWhere((r) => r.id == roleId);
    if (idx == -1) return false;

    final cleanName = name.trim();
    if (cleanName.isEmpty ||
        CustomRoleDefinition.isReservedRoleName(cleanName)) {
      _lastAuthError = 'Enter a valid non-reserved role name.';
      return false;
    }

    final duplicate = _customRoles.any(
      (r) => r.id != roleId && r.name.toLowerCase() == cleanName.toLowerCase(),
    );
    if (duplicate) {
      _lastAuthError = 'A custom role named "$cleanName" already exists.';
      return false;
    }

    final updatedRole = _customRoles[idx].copyWith(
      name: cleanName,
      shortCode: CustomRoleDefinition.deriveShortCode(cleanName),
      permissions: Set<AppPermissionKey>.from(permissions),
    );
    _customRoles[idx] = updatedRole;

    final now = DateTime.now();
    for (int i = 0; i < _approvedUsers.length; i++) {
      final u = _approvedUsers[i];
      if (u.customRoleId == roleId) {
        _approvedUsers[i] = u.copyWith(
          customRoleName: updatedRole.name,
          customPermissions: Set<AppPermissionKey>.from(
            updatedRole.permissions,
          ),
          updatedAt: now,
        );
        if (_currentUser?.id == u.id) {
          _currentUser = _approvedUsers[i];
        }
        unawaited(_propagateUserToCloud(_approvedUsers[i]));
      }
    }

    _saveCustomRolesToStorage();
    _saveUsersToStorage();
    notifyListeners();
    return true;
  }

  /// Deletes a saved custom role definition. Existing users keep their snapshot
  /// permissions unless reassigned. Strictly restricted to Master Proprietor.
  bool deleteCustomRole(String roleId) {
    if (!canManageTeam) return false;
    final removed = _customRoles.where((r) => r.id == roleId).isNotEmpty;
    if (!removed) return false;
    _customRoles.removeWhere((r) => r.id == roleId);
    _saveCustomRolesToStorage();
    notifyListeners();
    return true;
  }

  /// Restores a previously deleted custom role definition (Undo support).
  bool restoreCustomRole(CustomRoleDefinition role, {int? index}) {
    if (!canManageTeam) return false;
    if (_customRoles.any((r) => r.id == role.id)) return false;
    final insertIdx = (index ?? _customRoles.length).clamp(
      0,
      _customRoles.length,
    );
    _customRoles.insert(insertIdx, role);
    _saveCustomRolesToStorage();
    notifyListeners();
    return true;
  }

  /// Approves a pending team request with either a built-in role OR a named custom
  /// role and explicit checkbox permissions. Strictly restricted to Proprietor.
  bool approveUser(
    String userId, [
    UserRole? overrideRole,
    String? customRoleId,
    String? customRoleName,
    Set<AppPermissionKey>? customPermissions,
    bool saveAsReusableRole = false,
  ]) {
    _lastAuthError = null;
    if (!canManageTeam) {
      _lastAuthError =
          'Security restriction: Only the Proprietor can approve staff access.';
      return false;
    }

    final index = _pendingUsers.indexWhere((u) => u.id == userId);
    if (index == -1) return false;

    final pending = _pendingUsers[index];
    final targetBaseRole =
        (overrideRole == UserRole.proprietor ||
            (overrideRole == null && pending.role == UserRole.proprietor))
        ? UserRole.supervisor
        : (overrideRole ?? pending.role);

    String? resolvedCustomId = customRoleId;
    final String? resolvedCustomName = customRoleName?.trim();
    final Set<AppPermissionKey>? resolvedPerms = customPermissions != null
        ? Set<AppPermissionKey>.from(customPermissions)
        : null;

    if (resolvedCustomName != null && resolvedCustomName.isNotEmpty) {
      if (CustomRoleDefinition.isReservedRoleName(resolvedCustomName)) {
        _lastAuthError =
            'Custom role name cannot use a reserved executive title.';
        return false;
      }
      if (saveAsReusableRole && resolvedPerms != null) {
        final existing = _customRoles.where(
          (r) => r.name.toLowerCase() == resolvedCustomName.toLowerCase(),
        );
        if (existing.isNotEmpty) {
          updateCustomRole(
            roleId: existing.first.id,
            name: resolvedCustomName,
            permissions: resolvedPerms,
          );
          resolvedCustomId = existing.first.id;
        } else {
          final created = createCustomRole(
            name: resolvedCustomName,
            permissions: resolvedPerms,
          );
          resolvedCustomId = created?.id;
        }
      }
    }

    _pendingUsers.removeAt(index);
    final bool applyCustom =
        (resolvedCustomName != null && resolvedCustomName.isNotEmpty) ||
        resolvedPerms != null;

    final approved = pending.copyWith(
      status: UserAccountStatus.approved,
      role: targetBaseRole,
      customRoleId: applyCustom ? resolvedCustomId : null,
      customRoleName: applyCustom ? resolvedCustomName : null,
      customPermissions: applyCustom ? (resolvedPerms ?? const {}) : null,
      clearCustomRole: !applyCustom,
      seenByProprietor: true,
      updatedAt: DateTime.now(),
    );

    _approvedUsers.add(approved);
    _saveUsersToStorage();
    unawaited(_propagateUserToCloud(approved));
    notifyListeners();
    return true;
  }

  /// Reverts a recently approved non-Proprietor staff member back to Pending
  /// Requests (Undo support if Proprietor accidentally tapped Approve Access).
  bool revertApprovedToPending(
    String userId, {
    AppUser? originalPendingSnapshot,
    int? index,
  }) {
    _lastAuthError = null;
    if (!canManageTeam) return false;

    final idx = _approvedUsers.indexWhere((u) => u.id == userId);
    if (idx == -1) return false;
    final target = _approvedUsers[idx];
    if (target.role == UserRole.proprietor && !target.hasCustomAccess) {
      return false;
    }

    _approvedUsers.removeAt(idx);
    final restored = (originalPendingSnapshot ?? target).copyWith(
      status: UserAccountStatus.pendingApproval,
      seenByProprietor: true,
      updatedAt: DateTime.now(),
    );
    final insertIdx = (index ?? 0).clamp(0, _pendingUsers.length);
    _pendingUsers.insert(insertIdx, restored);
    _saveUsersToStorage();
    unawaited(_propagateUserToCloud(restored));
    notifyListeners();
    return true;
  }

  /// Updates the role or custom permissions of an existing approved team member.
  /// Strictly restricted to Master Proprietor; cannot modify Master Owner.
  bool updateApprovedUserAccess({
    required String userId,
    UserRole? presetRole,
    String? customRoleId,
    String? customRoleName,
    Set<AppPermissionKey>? customPermissions,
    bool saveAsReusableRole = false,
  }) {
    _lastAuthError = null;
    if (!canManageTeam) {
      _lastAuthError = 'Security restriction: Only the Proprietor can update staff permissions.';
      return false;
    }

    final idx = _approvedUsers.indexWhere((u) => u.id == userId);
    if (idx == -1) return false;
    final target = _approvedUsers[idx];

    if (target.role == UserRole.proprietor && !target.hasCustomAccess) {
      return false;
    }

    String? resolvedCustomId = customRoleId;
    final String? resolvedCustomName = customRoleName?.trim();
    final Set<AppPermissionKey>? resolvedPerms = customPermissions != null
        ? Set<AppPermissionKey>.from(customPermissions)
        : null;

    final bool applyCustom =
        (resolvedCustomName != null && resolvedCustomName.isNotEmpty) ||
        resolvedPerms != null;

    if (applyCustom &&
        resolvedCustomName != null &&
        resolvedCustomName.isNotEmpty) {
      if (CustomRoleDefinition.isReservedRoleName(resolvedCustomName)) {
        _lastAuthError =
            'Custom role name cannot use a reserved executive title.';
        return false;
      }
      if (saveAsReusableRole && resolvedPerms != null) {
        final existing = _customRoles.where(
          (r) => r.name.toLowerCase() == resolvedCustomName.toLowerCase(),
        );
        if (existing.isNotEmpty) {
          updateCustomRole(
            roleId: existing.first.id,
            name: resolvedCustomName,
            permissions: resolvedPerms,
          );
          resolvedCustomId = existing.first.id;
        } else {
          final created = createCustomRole(
            name: resolvedCustomName,
            permissions: resolvedPerms,
          );
          resolvedCustomId = created?.id;
        }
      }
    }

    final safePreset = (presetRole == UserRole.proprietor || presetRole == null)
        ? (target.role == UserRole.proprietor
              ? UserRole.supervisor
              : target.role)
        : presetRole;

    final now = DateTime.now();
    final updated = applyCustom
        ? target.copyWith(
            role: UserRole.supervisor,
            customRoleId: resolvedCustomId,
            customRoleName: resolvedCustomName,
            customPermissions: resolvedPerms ?? const {},
            updatedAt: now,
          )
        : target.copyWith(
            role: safePreset,
            clearCustomRole: true,
            updatedAt: now,
          );

    _approvedUsers[idx] = updated;
    if (_currentUser?.id == userId) {
      _currentUser = updated;
    }
    _saveUsersToStorage();
    unawaited(_propagateUserToCloud(updated));
    notifyListeners();
    return true;
  }

  /// Places an approved team member on temporary suspension so they cannot
  /// sign in or use the app until reactivated by the Master Proprietor.
  bool suspendStaff(String userId) {
    _lastAuthError = null;
    if (!canManageTeam) {
      _lastAuthError =
          'Security restriction: Only the Proprietor can suspend staff.';
      return false;
    }
    final idx = _approvedUsers.indexWhere((u) => u.id == userId);
    if (idx == -1) return false;
    final target = _approvedUsers[idx];
    if (target.role == UserRole.proprietor && !target.hasCustomAccess) {
      return false;
    }
    final suspended = target.copyWith(
      status: UserAccountStatus.suspended,
      updatedAt: DateTime.now(),
    );
    _approvedUsers[idx] = suspended;
    _saveUsersToStorage();
    unawaited(_propagateUserToCloud(suspended));
    notifyListeners();
    return true;
  }

  /// Reactivates a suspended team member so they can sign in and access their
  /// assigned modules again.
  bool reactivateStaff(String userId) {
    _lastAuthError = null;
    if (!canManageTeam) {
      _lastAuthError =
          'Security restriction: Only the Proprietor can reactivate staff.';
      return false;
    }
    final idx = _approvedUsers.indexWhere((u) => u.id == userId);
    if (idx == -1) return false;
    final target = _approvedUsers[idx];
    final reactivated = target.copyWith(
      status: UserAccountStatus.approved,
      updatedAt: DateTime.now(),
    );
    _approvedUsers[idx] = reactivated;
    _saveUsersToStorage();
    unawaited(_propagateUserToCloud(reactivated));
    notifyListeners();
    return true;
  }

  void rejectUser(String userId, {bool deleteFromCloud = true}) {
    if (!canManageTeam) return;
    final idx = _pendingUsers.indexWhere((u) => u.id == userId);
    final target = idx != -1 ? _pendingUsers[idx] : null;
    _pendingUsers.removeWhere((u) => u.id == userId);
    _saveUsersToStorage();
    if (deleteFromCloud) {
      if (target != null) {
        unawaited(_deleteUserFromCloud(target));
      } else {
        BackendManager.instance.deleteDocument('users', userId);
      }
    }
    notifyListeners();
  }

  /// Restores a previously dismissed pending user registration (Undo support).
  void restorePendingUser(AppUser user, {int? index}) {
    if (!canManageTeam) return;
    if (_pendingUsers.any((u) => u.id == user.id)) return;
    final restored = user.copyWith(
      status: UserAccountStatus.pendingApproval,
      updatedAt: DateTime.now(),
    );
    final insertIdx = (index ?? _pendingUsers.length).clamp(
      0,
      _pendingUsers.length,
    );
    _pendingUsers.insert(insertIdx, restored);
    _saveUsersToStorage();
    unawaited(_propagateUserToCloud(restored));
    notifyListeners();
  }

  void dismissStaff(String userId, {bool deleteFromCloud = true}) {
    if (!canManageTeam) return;
    final index = _approvedUsers.indexWhere((u) => u.id == userId);
    if (index != -1) {
      final user = _approvedUsers[index];
      if (user.role == UserRole.proprietor && !user.hasCustomAccess) return;

      _approvedUsers.removeAt(index);
      _saveUsersToStorage();
      if (deleteFromCloud) {
        unawaited(_deleteUserFromCloud(user));
      }

      if (_currentUser?.id == userId) {
        _currentUser = null;
        StorageService.saveCurrentUserId(null);
      }
      notifyListeners();
    }
  }

  /// Restores a previously dismissed staff member (Undo support).
  void restoreApprovedStaff(AppUser user, {int? index}) {
    if (!canManageTeam) return;
    if (_approvedUsers.any((u) => u.id == user.id)) return;
    final restored = user.copyWith(
      status: UserAccountStatus.approved,
      updatedAt: DateTime.now(),
    );
    final insertIdx = (index ?? _approvedUsers.length).clamp(
      0,
      _approvedUsers.length,
    );
    _approvedUsers.insert(insertIdx, restored);
    _saveUsersToStorage();
    unawaited(_propagateUserToCloud(restored));
    notifyListeners();
  }

  /// Keeps the cloud 'removed' tombstone in place after an Undo window expires
  /// so offline devices also prune and revoke the removed user upon reconnecting.
  void commitUserCloudDeletion(String userId) {
    if (!canManageTeam) return;
    BackendManager.instance.deleteDocument('users', userId);
  }

  /// Allows any signed-in user to securely change their own password after
  /// verifying their current password.
  Future<bool> changeOwnPassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    _lastAuthError = null;
    if (!isAuthenticated || _currentUser == null) {
      _lastAuthError = 'You must be signed in to change your password.';
      return false;
    }

    final user = _currentUser!;
    if (user.passwordHash == null || user.passwordSalt == null) {
      _lastAuthError = 'No local password configured. Ask the Proprietor to reset your password.';
      return false;
    }

    if (!SecurityHash.verifyPassword(
      currentPassword,
      user.passwordSalt!,
      user.passwordHash!,
    )) {
      _lastAuthError = 'Current password is incorrect.';
      return false;
    }

    final cleanNew = newPassword.trim();
    if (cleanNew.length < minPasswordLength) {
      _lastAuthError =
          'New password must be at least $minPasswordLength characters long.';
      return false;
    }
    if (cleanNew == currentPassword) {
      _lastAuthError =
          'New password must be different from your current password.';
      return false;
    }

    final salt = SecurityHash.generateSalt();
    final hash = SecurityHash.hashPassword(cleanNew, salt);
    final updated = user.copyWith(passwordHash: hash, passwordSalt: salt);

    final idx = _approvedUsers.indexWhere((u) => u.id == user.id);
    if (idx != -1) {
      _approvedUsers[idx] = updated;
    }
    _currentUser = updated;
    _saveUsersToStorage();

    if (Firebase.apps.isNotEmpty && FirebaseAuth.instance.currentUser != null) {
      try {
        await FirebaseAuth.instance.currentUser!.updatePassword(cleanNew);
      } catch (e) {
        debugPrint('Firebase updatePassword note: $e');
      }
    }

    notifyListeners();
    return true;
  }

  /// Allows the Master Proprietor to set a new temporary or permanent password
  /// for an approved staff member (resolving forgotten passwords without email links).
  bool resetStaffPassword({
    required String userId,
    required String newPassword,
  }) {
    _lastAuthError = null;
    if (!canManageTeam) {
      _lastAuthError = 'Security restriction: Only the Proprietor can reset staff passwords.';
      return false;
    }
    final cleanPassword = newPassword.trim();
    if (cleanPassword.length < minPasswordLength) {
      _lastAuthError =
          'Password must be at least $minPasswordLength characters long.';
      return false;
    }
    final idx = _approvedUsers.indexWhere((u) => u.id == userId);
    if (idx == -1) {
      _lastAuthError = 'Staff member not found.';
      return false;
    }
    final salt = SecurityHash.generateSalt();
    final hash = SecurityHash.hashPassword(cleanPassword, salt);
    final updated = _approvedUsers[idx].copyWith(
      passwordHash: hash,
      passwordSalt: salt,
      updatedAt: DateTime.now(),
    );
    _approvedUsers[idx] = updated;
    if (_currentUser?.id == userId) {
      _currentUser = updated;
    }
    _saveUsersToStorage();
    unawaited(_propagateUserToCloud(updated));
    unawaited(_provisionResetPasswordFirebaseAuth(updated, cleanPassword));
    notifyListeners();
    return true;
  }

  /// Provisions a fresh Firebase Auth identity + `/phone_aliases/{phone}` entry
  /// via an isolated secondary FirebaseApp whenever the Proprietor resets a
  /// staff member's password, so the new password works immediately across all
  /// phones and browsers without Admin SDK or affecting the Proprietor's session.
  Future<void> _provisionResetPasswordFirebaseAuth(
    AppUser targetUser,
    String newPassword,
  ) async {
    if (Firebase.apps.isEmpty || newPassword.length < minPasswordLength) return;
    final normPhone = normalizePhone(targetUser.phone);
    if (normPhone.length != 10) return;
    FirebaseApp? workerApp;
    try {
      workerApp = await Firebase.initializeApp(
        name: 'pwd_reset_${DateTime.now().millisecondsSinceEpoch}',
        options: DefaultFirebaseOptions.currentPlatform,
      );
      final workerAuth = FirebaseAuth.instanceFor(app: workerApp);
      final aliasEmail =
          '$normPhone+${DateTime.now().millisecondsSinceEpoch}@phone.assistinteriors.in';
      final cred = await workerAuth.createUserWithEmailAndPassword(
        email: aliasEmail,
        password: newPassword,
      );
      final newUid = cred.user?.uid;
      await workerAuth.signOut().catchError((_) {});
      if (newUid != null && newUid.isNotEmpty) {
        final now = DateTime.now();
        final rebound = targetUser.copyWith(
          id: newUid,
          email: aliasEmail,
          updatedAt: now,
        );
        final idx = _approvedUsers.indexWhere(
          (u) => _isSameUserRecord(u, targetUser),
        );
        if (idx != -1) {
          _approvedUsers[idx] = rebound;
          unawaited(
            StorageService.saveApprovedUsers(
              _approvedUsers.map((u) => u.toMap()).toList(),
            ),
          );
        }
        await FirebaseFirestore.instance
            .collection('users')
            .doc(newUid)
            .set(rebound.toMap(), SetOptions(merge: true));
        if (targetUser.id != newUid && targetUser.id.isNotEmpty) {
          await BackendManager.instance.deleteDocument('users', targetUser.id);
        }
        await FirebaseFirestore.instance
            .collection('phone_aliases')
            .doc(normPhone)
            .set({
              'aliasEmail': aliasEmail,
              'updatedAt': now.toIso8601String(),
            });
      }
    } catch (e) {
      debugPrint('Password reset Firebase Auth sync note: $e');
    } finally {
      await workerApp?.delete().catchError((_) {});
    }
  }

  /// Sends a password reset email when Firebase Auth is connected.
  Future<String?> sendPasswordReset(String email) async {
    final cleanEmail = email.trim();
    if (!isValidEmailFormat(cleanEmail)) {
      return 'Enter a valid email address so we can send a reset link.';
    }
    if (Firebase.apps.isEmpty) {
      return 'Email password reset requires an active cloud connection. Ask the Proprietor to reset your password in Team.';
    }
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: cleanEmail);
      return null;
    } on FirebaseAuthException catch (e) {
      return e.message ?? 'Could not send password reset email.';
    } catch (_) {
      return 'Could not send password reset email right now.';
    }
  }

  void logout() {
    _lastAuthError = null;
    _currentUser = null;
    StorageService.isSessionSuspended = false;
    StorageService.saveCurrentUserId(null);
    _selfUserDocSub?.cancel();
    _selfUserDocSub = null;
    _watchedSelfUid = null;
    BackendManager.instance.stopRealtimeSync();
    BackendManager.setSyncState(CloudSyncState.offline);
    if (Firebase.apps.isNotEmpty) {
      FirebaseAuth.instance.signOut().catchError((_) {});
    }
    notifyListeners();
  }

  AppFontTheme get fontTheme => _fontTheme;

  void toggleTheme() {
    _themeMode = _themeMode == ThemeMode.dark
        ? ThemeMode.light
        : ThemeMode.dark;
    notifyListeners();
  }

  void setFontTheme(AppFontTheme theme) {
    _fontTheme = theme;
    AppTypography.activeTheme = theme;
    notifyListeners();
  }

  Future<void> setPhotoRetentionMonths(int months) async {
    if (!StorageService.supportedPhotoRetentionMonths.contains(months)) return;
    _photoRetentionMonths = months;
    await StorageService.setPhotoRetentionMonths(months);
    notifyListeners();
  }

  Future<void> setCadRetentionMonths(int months) async {
    if (!StorageService.supportedCadRetentionMonths.contains(months)) return;
    _cadRetentionMonths = months;
    await StorageService.setCadRetentionMonths(months);
    notifyListeners();
  }

  /// Strictly test-only session initializer for non-auth widget tests.
  /// Never callable from production code (`invalid_use_of_visible_for_testing_member`).
  @visibleForTesting
  void establishTestSession({
    UserRole role = UserRole.proprietor,
    AppUser? user,
    String password = 'TestPassword#123',
    bool seedTeamDirectory = false,
  }) {
    _suppressOnboardingTips = true;
    _clearLockoutState();
    _lastAuthError = null;

    if (seedTeamDirectory && _approvedUsers.isEmpty) {
      final roles = UserRole.values;
      for (int i = 0; i < roles.length; i++) {
        final r = roles[i];
        final salt = SecurityHash.generateSalt();
        final hash = SecurityHash.hashPassword(password, salt);
        _approvedUsers.add(
          AppUser(
            id: 'TEST-USR-${i + 1}',
            fullName: 'Test ${r.title}',
            email: '${r.name}@test.assistinteriors.in',
            phone: '+91 98100 0000${i + 1}',
            role: r,
            status: UserAccountStatus.approved,
            createdAt: DateTime(2026, 1, 1),
            passwordHash: hash,
            passwordSalt: salt,
            seenByProprietor: true,
          ),
        );
      }
    }

    AppUser activeUser;
    if (user != null) {
      if (user.passwordHash == null || user.passwordSalt == null) {
        final salt = SecurityHash.generateSalt();
        final hash = SecurityHash.hashPassword(password, salt);
        activeUser = user.copyWith(
          status: UserAccountStatus.approved,
          passwordHash: hash,
          passwordSalt: salt,
        );
      } else {
        activeUser = user;
      }
      final idx = _approvedUsers.indexWhere((u) => u.id == activeUser.id);
      if (idx == -1) {
        _approvedUsers.add(activeUser);
      } else {
        _approvedUsers[idx] = activeUser;
      }
    } else {
      final existing = _approvedUsers
          .where((u) => u.role == role && !u.hasCustomAccess)
          .toList();
      if (existing.isNotEmpty) {
        activeUser = existing.first;
      } else {
        final salt = SecurityHash.generateSalt();
        final hash = SecurityHash.hashPassword(password, salt);
        activeUser = AppUser(
          id: 'TEST-${role.name.toUpperCase()}',
          fullName: 'Test ${role.title}',
          email: '${role.name}@test.assistinteriors.in',
          phone: '+91 98100 99999',
          role: role,
          status: UserAccountStatus.approved,
          createdAt: DateTime(2026, 1, 1),
          passwordHash: hash,
          passwordSalt: salt,
          seenByProprietor: true,
        );
        _approvedUsers.add(activeUser);
      }
    }

    _currentUser = activeUser;
    StorageService.saveCurrentUserId(activeUser.id);
    _saveUsersToStorage();
    notifyListeners();
  }
}
