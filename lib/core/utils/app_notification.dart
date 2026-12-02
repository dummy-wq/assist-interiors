import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../localization/app_strings.dart';
import '../theme/app_colors.dart';

/// Centralized utility for instant, non-queuing user feedback and notifications.
/// Always clears any previous or queued SnackBars so only the latest change is shown.
class AppNotification {
  AppNotification._();

  static const Duration defaultCooldown = Duration.zero;
  static const Duration defaultDuration = Duration(milliseconds: 2500);
  static const Duration defaultUndoDuration = Duration(seconds: 5);

  static OverlayEntry? _activeOverlayEntry;
  static VoidCallback? _activeOverlayDismissCommit;

  @visibleForTesting
  static void resetCooldown() {
    _dismissActiveOverlay(commitPending: false);
  }

  static void _dismissActiveOverlay({required bool commitPending}) {
    final entry = _activeOverlayEntry;
    final commit = _activeOverlayDismissCommit;
    _activeOverlayEntry = null;
    _activeOverlayDismissCommit = null;
    if (entry != null && entry.mounted) {
      entry.remove();
    }
    if (commitPending) {
      commit?.call();
    }
  }

  /// Shows a floating SnackBar after clearing any active or queued SnackBars,
  /// guaranteeing only the most recent status update appears on screen.
  /// Displays for 2.5 seconds by default with a tiny bottom progress bar
  /// that reduces from right to left.
  static ScaffoldFeatureController<SnackBar, SnackBarClosedReason>? show(
    BuildContext context, {
    required String message,
    Widget? content,
    Duration cooldown = defaultCooldown,
    Duration duration = defaultDuration,
    Color? backgroundColor,
    SnackBarAction? action,
    Key? actionKey,
    bool showCloseIcon = false,
    Color? closeIconColor,
  }) {
    _dismissActiveOverlay(commitPending: true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return null;

    final bool stackActionBelow =
        action != null && action.label.trim().length > 10;

    final Widget? compactAction = action == null
        ? null
        : Builder(
            builder: (btnCtx) => TextButton(
              key: actionKey,
              style: TextButton.styleFrom(
                foregroundColor:
                    action.textColor ??
                    (backgroundColor != null
                        ? Colors.white
                        : AppColors.brandPeach),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                minimumSize: const Size(0, 28),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
                textStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              onPressed: () {
                ScaffoldMessenger.maybeOf(btnCtx)
                    ?.hideCurrentSnackBar(reason: SnackBarClosedReason.action);
                action.onPressed();
              },
              child: Text(
                action.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          );

    messenger.clearSnackBars();
    return messenger.showSnackBar(
      SnackBar(
        padding: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        content: _NotificationContentWithProgress(
          duration: duration,
          action: compactAction,
          stackActionBelow: stackActionBelow,
          child:
              content ??
              Text(message, maxLines: 2, overflow: TextOverflow.ellipsis),
        ),
        duration: duration,
        persist: false,
        backgroundColor: backgroundColor,
        behavior: SnackBarBehavior.floating,
        showCloseIcon: showCloseIcon,
        closeIconColor: closeIconColor,
      ),
    );
  }

  /// Shows a consistent, undoable floating notification for any delete/remove
  /// action across the entire app.
  ///
  /// - Guarantees [onUndo] and [onCommit] are mutually exclusive (each fires at
  ///   most once).
  /// - Automatically renders inside the root [Overlay] when invoked from inside
  ///   a modal bottom sheet or dialog (`ModalRoute.of(context) is PopupRoute`),
  ///   so the Undo action is always visible and tappable above the modal sheet.
  /// - Uses a 5-second undo window by default ([defaultUndoDuration]).
  static void showUndo(
    BuildContext context, {
    required String message,
    required VoidCallback onUndo,
    VoidCallback? onCommit,
    Duration duration = defaultUndoDuration,
    Color? backgroundColor,
    String? undoLabel,
    bool forceOverlay = false,
  }) {
    _dismissActiveOverlay(commitPending: true);

    bool handled = false;
    void handleUndo() {
      if (handled) return;
      handled = true;
      onUndo();
    }

    void handleCommit() {
      if (handled) return;
      handled = true;
      onCommit?.call();
    }

    final resolvedUndoLabel = undoLabel ?? AppStrings.tr('Undo');
    final isInPopup = ModalRoute.of(context) is PopupRoute;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final rootOverlay = Overlay.maybeOf(context, rootOverlay: true);

    if ((forceOverlay || isInPopup || messenger == null) &&
        rootOverlay != null) {
      messenger?.clearSnackBars();
      late OverlayEntry entry;
      entry = OverlayEntry(
        builder: (overlayCtx) {
          final isDark = Theme.of(overlayCtx).brightness == Brightness.dark;
          final bottomInset =
              MediaQuery.viewInsetsOf(overlayCtx).bottom +
              MediaQuery.paddingOf(overlayCtx).bottom +
              14.0;
          final bg =
              backgroundColor ??
              (isDark ? const Color(0xFF1F2229) : const Color(0xFF23262F));

          return Positioned(
            left: 16,
            right: 16,
            bottom: bottomInset,
            child: Material(
              color: bg,
              elevation: 8,
              borderRadius: BorderRadius.circular(8.0),
              clipBehavior: Clip.antiAlias,
              child: DefaultTextStyle(
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
                child: _NotificationContentWithProgress(
                  duration: duration,
                  onExpired: () {
                    if (_activeOverlayEntry == entry) {
                      _activeOverlayEntry = null;
                      _activeOverlayDismissCommit = null;
                    }
                    if (entry.mounted) {
                      entry.remove();
                    }
                    handleCommit();
                  },
                  action: TextButton(
                    key: const Key('app_notification_undo_btn'),
                    style: TextButton.styleFrom(
                      foregroundColor: backgroundColor != null
                          ? Colors.white
                          : AppColors.brandPeach,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      minimumSize: const Size(0, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      textStyle: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    onPressed: () {
                      if (_activeOverlayEntry == entry) {
                        _activeOverlayEntry = null;
                        _activeOverlayDismissCommit = null;
                      }
                      if (entry.mounted) {
                        entry.remove();
                      }
                      handleUndo();
                    },
                    child: Text(resolvedUndoLabel),
                  ),
                  child: Text(
                    message,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),
          );
        },
      );
      _activeOverlayEntry = entry;
      _activeOverlayDismissCommit = handleCommit;
      rootOverlay.insert(entry);
      return;
    }

    if (messenger == null) {
      handleCommit();
      return;
    }

    final controller = show(
      context,
      message: message,
      duration: duration,
      backgroundColor: backgroundColor,
      actionKey: const Key('app_notification_undo_btn'),
      action: SnackBarAction(
        label: resolvedUndoLabel,
        textColor: backgroundColor != null
            ? Colors.white
            : AppColors.brandPeach,
        onPressed: handleUndo,
      ),
    );
    if (controller == null) {
      handleCommit();
      return;
    }
    controller.closed.then((reason) {
      if (reason == SnackBarClosedReason.action) return;
      handleCommit();
    });
  }
}

class _NotificationContentWithProgress extends StatefulWidget {
  final Widget child;
  final Widget? action;
  final bool stackActionBelow;
  final Duration duration;
  final VoidCallback? onExpired;

  const _NotificationContentWithProgress({
    required this.child,
    required this.duration,
    this.action,
    this.stackActionBelow = false,
    this.onExpired,
  });

  @override
  State<_NotificationContentWithProgress> createState() =>
      _NotificationContentWithProgressState();
}

class _NotificationContentWithProgressState
    extends State<_NotificationContentWithProgress> {
  static const Duration _tickInterval = Duration(milliseconds: 16);

  Duration? _startTimeStamp;
  Timer? _tickTimer;
  bool _didTriggerDismiss = false;

  double _computeProgress() {
    final totalMs = widget.duration.inMilliseconds;
    if (totalMs <= 0) return 0.0;
    final now = SchedulerBinding.instance.currentFrameTimeStamp;
    _startTimeStamp ??= now;
    final elapsedMs = (now - _startTimeStamp!).inMilliseconds;
    return (1.0 - (elapsedMs / totalMs)).clamp(0.0, 1.0);
  }

  @override
  void dispose() {
    _tickTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final progress = _computeProgress();
    if (progress > 0.0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (_tickTimer?.isActive ?? false) return;
        _tickTimer = Timer(_tickInterval, () {
          if (mounted) {
            setState(() {});
          }
        });
      });
    } else if (!_didTriggerDismiss) {
      _didTriggerDismiss = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        if (widget.onExpired != null) {
          widget.onExpired!();
        } else {
          ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
        }
      });
    }

    final foregroundColor =
        DefaultTextStyle.of(context).style.color ?? Colors.white;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            14,
            10,
            widget.action != null && !widget.stackActionBelow ? 8 : 14,
            widget.action != null && widget.stackActionBelow ? 6 : 9,
          ),
          child: widget.action == null
              ? widget.child
              : widget.stackActionBelow
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    widget.child,
                    const SizedBox(height: 2),
                    Align(
                      alignment: Alignment.centerRight,
                      child: widget.action!,
                    ),
                  ],
                )
              : Row(
                  children: [
                    Expanded(child: widget.child),
                    const SizedBox(width: 8),
                    widget.action!,
                  ],
                ),
        ),
        SizedBox(
          key: const Key('app_notification_progress_bar'),
          height: 2.5,
          width: double.infinity,
          child: ColoredBox(
            color: foregroundColor.withValues(alpha: 0.16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                key: const Key('app_notification_progress_fill'),
                alignment: Alignment.centerLeft,
                widthFactor: progress,
                heightFactor: 1.0,
                child: ColoredBox(
                  color: foregroundColor.withValues(alpha: 0.85),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
