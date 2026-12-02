import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/utils/app_notification.dart';
import '../../../core/widgets/studio_dialog.dart';
import '../state/auth_provider.dart';

/// Dialog allowing the currently authenticated user to change their own password.
class ChangeOwnPasswordDialog extends StatefulWidget {
  final BuildContext parentContext;

  const ChangeOwnPasswordDialog({super.key, required this.parentContext});

  static Future<void> show(BuildContext context) {
    return showStudioDialog<void>(
      context: context,
      builder: (_) => ChangeOwnPasswordDialog(parentContext: context),
    );
  }

  @override
  State<ChangeOwnPasswordDialog> createState() =>
      _ChangeOwnPasswordDialogState();
}

class _ChangeOwnPasswordDialogState extends State<ChangeOwnPasswordDialog> {
  final TextEditingController _currentCtrl = TextEditingController();
  final TextEditingController _newCtrl = TextEditingController();
  final TextEditingController _confirmCtrl = TextEditingController();
  bool _obscure = true;
  bool _isSaving = false;
  String? _errorMsg;

  @override
  void dispose() {
    _currentCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSaving) return;
    final curr = _currentCtrl.text;
    final next = _newCtrl.text.trim();
    final confirm = _confirmCtrl.text.trim();

    if (curr.isEmpty) {
      setState(() => _errorMsg = 'Enter your current password.');
      return;
    }
    if (next.length < AuthProvider.minPasswordLength) {
      setState(
        () => _errorMsg =
            'New password must be at least ${AuthProvider.minPasswordLength} characters.',
      );
      return;
    }
    if (next != confirm) {
      setState(() => _errorMsg = 'New passwords do not match.');
      return;
    }

    setState(() {
      _errorMsg = null;
      _isSaving = true;
    });

    final auth = context.read<AuthProvider>();
    final ok = await auth.changeOwnPassword(
      currentPassword: curr,
      newPassword: next,
    );

    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
      if (widget.parentContext.mounted) {
        AppNotification.show(
          widget.parentContext,
          message: 'Your password has been updated.',
          backgroundColor: AppColors.success,
        );
      }
    } else {
      setState(() {
        _isSaving = false;
        _errorMsg = auth.lastAuthError ?? 'Could not update password.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return AlertDialog(
      backgroundColor: isDark ? AppColors.darkCard : AppColors.lightCard,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8.0)),
      title: Row(
        children: [
          const Icon(
            Icons.lock_outline_rounded,
            color: AppColors.brandPeach,
            size: 22,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              AppStrings.tr('Change Password'),
              style: AppTypography.titleLarge(isDark),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _currentCtrl,
              obscureText: _obscure,
              enabled: !_isSaving,
              decoration: InputDecoration(
                labelText: 'Current Password',
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  icon: Icon(
                    _obscure
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 18,
                  ),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _newCtrl,
              obscureText: _obscure,
              enabled: !_isSaving,
              decoration: const InputDecoration(
                labelText: 'New Password (min 6 chars)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _confirmCtrl,
              obscureText: _obscure,
              enabled: !_isSaving,
              onSubmitted: (_) => _submit(),
              decoration: const InputDecoration(
                labelText: 'Confirm New Password',
                border: OutlineInputBorder(),
              ),
            ),
            if (_errorMsg != null) ...[
              const SizedBox(height: 10),
              Text(
                _errorMsg!,
                style: const TextStyle(
                  color: AppColors.error,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: Text(AppStrings.tr('Cancel')),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.brandPeach,
            foregroundColor: Colors.black,
          ),
          icon: _isSaving
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.black,
                  ),
                )
              : const Icon(Icons.check_rounded, size: 16),
          label: const Text('Update Password'),
          onPressed: _isSaving ? null : _submit,
        ),
      ],
    );
  }
}
