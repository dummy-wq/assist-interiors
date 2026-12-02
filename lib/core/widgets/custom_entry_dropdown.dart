import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../services/storage_service.dart';
import '../theme/app_colors.dart';
import '../utils/app_notification.dart';
import '../theme/app_sizes.dart';
import '../theme/app_typography.dart';
import 'quick_fade_dropdown.dart';
import 'studio_dialog.dart';

/// Result of pattern-matching a proposed custom dropdown entry against existing options.
class CustomEntryMatch {
  final String existing;
  final bool isExact;

  const CustomEntryMatch({required this.existing, required this.isExact});
}

/// Pattern-matching helper that detects exact, case/whitespace/punctuation,
/// and minor typo (Levenshtein distance) duplicates against existing options.
class CustomEntryMatcher {
  CustomEntryMatcher._();

  static String _normalize(String value) =>
      value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  static String _compact(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  static int _levenshtein(String a, String b) {
    if (a == b) return 0;
    if (a.isEmpty) return b.length;
    if (b.isEmpty) return a.length;

    var prev = List<int>.generate(b.length + 1, (i) => i);
    var curr = List<int>.filled(b.length + 1, 0);

    for (var i = 1; i <= a.length; i++) {
      curr[0] = i;
      for (var j = 1; j <= b.length; j++) {
        final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
        curr[j] = math.min(
          math.min(curr[j - 1] + 1, prev[j] + 1),
          prev[j - 1] + cost,
        );
      }
      final tmp = prev;
      prev = curr;
      curr = tmp;
    }
    return prev[b.length];
  }

  /// Checks whether [candidate] matches or closely resembles any entry in
  /// [existingOptions] (exact, case/punctuation-insensitive, or minor typo).
  static CustomEntryMatch? findMatch(
    String candidate,
    List<String> existingOptions,
  ) {
    final trimmed = candidate.trim();
    if (trimmed.isEmpty) return null;

    // 1. Exact string match
    for (final opt in existingOptions) {
      if (opt == trimmed) {
        return CustomEntryMatch(existing: opt, isExact: true);
      }
    }

    final normInput = _normalize(trimmed);
    final compactInput = _compact(trimmed);

    // 2. Case, whitespace, or punctuation-insensitive match (e.g. "rajesh" vs "Rajesh")
    for (final opt in existingOptions) {
      final normOpt = _normalize(opt);
      final compactOpt = _compact(opt);
      if (normInput == normOpt ||
          (compactInput.isNotEmpty && compactInput == compactOpt)) {
        return CustomEntryMatch(existing: opt, isExact: false);
      }
    }

    // 3. Fuzzy edit-distance match for minor typos (e.g. "Rajes" vs "Rajesh")
    if (compactInput.length >= 4) {
      final maxDist = compactInput.length >= 7 ? 2 : 1;
      String? bestOpt;
      int bestDist = maxDist + 1;
      for (final opt in existingOptions) {
        final compactOpt = _compact(opt);
        if (compactOpt.length < 4) continue;
        if ((compactInput.length - compactOpt.length).abs() > maxDist) {
          continue;
        }
        final dist = _levenshtein(compactInput, compactOpt);
        if (dist > 0 && dist <= maxDist && dist < bestDist) {
          bestDist = dist;
          bestOpt = opt;
        }
      }
      if (bestOpt != null) {
        return CustomEntryMatch(existing: bestOpt, isExact: false);
      }
    }

    return null;
  }
}

/// A dropdown selector built on [QuickFadeDropdown] that:
/// - Appends a `'Custom...'` option to [options], revealing an inline input + Add button.
/// - Persists added custom options in [StorageService] under [persistenceKey]
///   (auto-derived from [customFieldLabel] / [decoration] if omitted).
/// - Displays a remove (`×`) button next to every persisted custom option in the dropdown.
/// - Runs [CustomEntryMatcher.findMatch] before saving a new custom entry, prompting
///   the user when a similar entry already exists.
class CustomEntryDropdown extends StatefulWidget {
  final String value;
  final List<String> options;
  final ValueChanged<String> onChanged;
  final InputDecoration? decoration;
  final TextStyle? style;
  final BorderRadius? borderRadius;
  final String customOptionLabel;
  final String customFieldLabel;
  final String customFieldHint;
  final Widget Function(String option)? itemLabelBuilder;

  /// Optional explicit key for persisting custom entries in [StorageService].
  /// When omitted, a stable key is derived from [customFieldLabel] / [decoration].
  final String? persistenceKey;

  const CustomEntryDropdown({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.decoration,
    this.style,
    this.borderRadius,
    this.customOptionLabel = 'Custom...',
    this.customFieldLabel = 'Custom Entry',
    this.customFieldHint = 'Type custom value...',
    this.itemLabelBuilder,
    this.persistenceKey,
  });

  @override
  State<CustomEntryDropdown> createState() => _CustomEntryDropdownState();
}

class _CustomEntryDropdownState extends State<CustomEntryDropdown> {
  static const String _customSentinel = '__assist_custom_entry__';

  late final TextEditingController _customController;
  List<String> _customOptions = <String>[];
  bool _isCustomMode = false;

  String get _effectivePersistenceKey {
    final explicit = widget.persistenceKey?.trim();
    if (explicit != null && explicit.isNotEmpty) return explicit;
    final fromLabel = widget.decoration?.labelText?.trim();
    if (fromLabel != null && fromLabel.isNotEmpty) return fromLabel;
    return widget.customFieldLabel;
  }

  List<String> get _mergedOptions {
    final merged = <String>[];
    for (final opt in widget.options) {
      if (!merged.contains(opt)) merged.add(opt);
    }
    for (final custom in _customOptions) {
      if (!merged.contains(custom)) merged.add(custom);
    }
    return merged;
  }

  @override
  void initState() {
    super.initState();
    _customOptions = StorageService.getCustomDropdownOptions(
      _effectivePersistenceKey,
    );
    final matchesAny = _mergedOptions.contains(widget.value);
    _isCustomMode = !matchesAny && widget.value.isNotEmpty;
    _customController = TextEditingController(
      text: _isCustomMode ? widget.value : '',
    );
  }

  @override
  void didUpdateWidget(covariant CustomEntryDropdown oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.persistenceKey != oldWidget.persistenceKey) {
      _customOptions = StorageService.getCustomDropdownOptions(
        _effectivePersistenceKey,
      );
    }
    if (widget.value != oldWidget.value) {
      if (_mergedOptions.contains(widget.value)) {
        _isCustomMode = false;
      } else if (!_isCustomMode && widget.value.isNotEmpty) {
        _isCustomMode = true;
        _customController.text = widget.value;
      }
    }
  }

  @override
  void dispose() {
    _customController.dispose();
    super.dispose();
  }

  Future<void> _saveAndSelectCustomOption(String trimmed) async {
    await StorageService.addCustomDropdownOption(
      _effectivePersistenceKey,
      trimmed,
    );
    if (!mounted) return;
    setState(() {
      _customOptions = StorageService.getCustomDropdownOptions(
        _effectivePersistenceKey,
      );
      _isCustomMode = false;
      _customController.clear();
    });
    widget.onChanged(trimmed);
  }

  Future<void> _handleCommitCustomEntry() async {
    final trimmed = _customController.text.trim();
    if (trimmed.isEmpty) return;

    final match = CustomEntryMatcher.findMatch(trimmed, _mergedOptions);
    if (match != null) {
      if (match.isExact) {
        setState(() {
          _isCustomMode = false;
          _customController.clear();
        });
        widget.onChanged(match.existing);
        return;
      }

      // Pattern-matched an existing option (e.g. "rajesh" vs "Rajesh")
      final isDark = Theme.of(context).brightness == Brightness.dark;
      final createNew = await showStudioDialog<bool>(
        context: context,
        builder: (dialogCtx) => AlertDialog(
          backgroundColor: isDark ? AppColors.darkCard : AppColors.lightCard,
          shape: const RoundedRectangleBorder(
            borderRadius: AppSizes.borderRadiusMd,
          ),
          title: Row(
            children: [
              const Icon(
                Icons.info_outline_rounded,
                color: AppColors.brandPeach,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Similar Entry Found',
                  style: AppTypography.titleLarge(isDark),
                ),
              ),
            ],
          ),
          content: Text(
            '"$trimmed" is already present as "${match.existing}". Would you like to create a new entry?',
            style: AppTypography.bodyMedium(isDark),
          ),
          actions: [
            TextButton(
              key: const Key('custom_entry_use_existing_btn'),
              onPressed: () => Navigator.of(dialogCtx).pop(false),
              child: Text('Use "${match.existing}"'),
            ),
            ElevatedButton(
              key: const Key('custom_entry_create_anyway_btn'),
              onPressed: () => Navigator.of(dialogCtx).pop(true),
              child: const Text('Create New Entry'),
            ),
          ],
        ),
      );

      if (!mounted || createNew == null) return;
      if (createNew) {
        await _saveAndSelectCustomOption(trimmed);
      } else {
        setState(() {
          _isCustomMode = false;
          _customController.clear();
        });
        widget.onChanged(match.existing);
      }
      return;
    }

    await _saveAndSelectCustomOption(trimmed);
  }

  Future<void> _handleRemoveCustomOption(String option) async {
    final previousValue = widget.value;
    await StorageService.removeCustomDropdownOption(
      _effectivePersistenceKey,
      option,
    );
    if (!mounted) return;
    final updated = StorageService.getCustomDropdownOptions(
      _effectivePersistenceKey,
    );
    setState(() {
      _customOptions = updated;
    });
    if (previousValue == option) {
      final remaining = _mergedOptions;
      if (remaining.isNotEmpty) {
        widget.onChanged(remaining.first);
      } else {
        widget.onChanged('');
      }
    }
    AppNotification.showUndo(
      context,
      message: 'Removed "$option"',
      forceOverlay: true,
      onUndo: () async {
        await StorageService.addCustomDropdownOption(
          _effectivePersistenceKey,
          option,
        );
        if (!mounted) return;
        setState(() {
          _customOptions = StorageService.getCustomDropdownOptions(
            _effectivePersistenceKey,
          );
        });
        if (previousValue == option) {
          widget.onChanged(option);
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final allOptions = _mergedOptions;
    final dropdownValue = _isCustomMode
        ? _customSentinel
        : (allOptions.contains(widget.value)
              ? widget.value
              : (allOptions.isNotEmpty ? allOptions.first : _customSentinel));

    final items = <DropdownMenuItem<String>>[
      for (final option in allOptions)
        DropdownMenuItem<String>(
          value: option,
          child: widget.itemLabelBuilder != null
              ? widget.itemLabelBuilder!(option)
              : Text(
                  option,
                  overflow: TextOverflow.ellipsis,
                  style: widget.style,
                ),
        ),
      DropdownMenuItem<String>(
        value: _customSentinel,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.edit_outlined,
              size: 14,
              color: AppColors.brandPeach,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                widget.customOptionLabel,
                overflow: TextOverflow.ellipsis,
                style: (widget.style ?? const TextStyle()).copyWith(
                  color: AppColors.brandPeach,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        QuickFadeDropdown<String>(
          value: dropdownValue,
          isExpanded: true,
          decoration: widget.decoration,
          borderRadius: widget.borderRadius,
          style: widget.style,
          items: items,
          canRemoveItem: (val) =>
              val != _customSentinel &&
              !widget.options.contains(val) &&
              _customOptions.contains(val),
          onRemoveItem: _handleRemoveCustomOption,
          onChanged: (val) {
            if (val == null) return;
            if (val == _customSentinel) {
              setState(() => _isCustomMode = true);
              final currentCustom = _customController.text.trim();
              if (currentCustom.isNotEmpty) {
                widget.onChanged(currentCustom);
              }
            } else {
              setState(() => _isCustomMode = false);
              widget.onChanged(val);
            }
          },
        ),
        if (_isCustomMode) ...[
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: SizedBox(
                  height: AppSizes.buttonHeight,
                  child: TextField(
                    controller: _customController,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.done,
                    style: const TextStyle(fontSize: 13.5),
                    decoration: InputDecoration(
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(widget.customFieldLabel),
                      ),
                      hintText: widget.customFieldHint,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                      prefixIcon: const Icon(Icons.edit_note_rounded, size: 18),
                      filled: true,
                      fillColor: isDark
                          ? AppColors.darkBackground
                          : AppColors.lightBackground,
                    ),
                    onChanged: (text) {
                      final trimmed = text.trim();
                      if (trimmed.isNotEmpty) {
                        widget.onChanged(trimmed);
                      }
                    },
                    onSubmitted: (_) => _handleCommitCustomEntry(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                height: AppSizes.buttonHeight,
                child: ElevatedButton.icon(
                  key: const Key('custom_entry_add_btn'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.brandPeach,
                    foregroundColor: Colors.black,
                    minimumSize: const Size(84, AppSizes.buttonHeight),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    shape: const RoundedRectangleBorder(
                      borderRadius: AppSizes.borderRadiusMd,
                    ),
                  ),
                  onPressed: _handleCommitCustomEntry,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text(
                    'Add',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
