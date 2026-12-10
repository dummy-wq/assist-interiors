import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_sizes.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/quick_fade_dropdown.dart';
import '../models/user_model.dart';
import '../state/auth_provider.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _isSignUp = false;
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _identifierController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  UserRole _selectedRole = UserRole.supervisor;
  String? _selectedCustomRoleId;
  String? _selectedCustomRoleName;

  bool _obscurePassword = true;
  bool _isSubmitting = false;
  String? _errorMessage;
  AppUser? _justRegisteredUser;

  @override
  void dispose() {
    _nameController.dispose();
    _identifierController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit() async {
    if (_isSubmitting) return;
    FocusScope.of(context).unfocus();
    setState(() => _errorMessage = null);
    if (!_formKey.currentState!.validate()) return;

    final auth = context.read<AuthProvider>();

    setState(() => _isSubmitting = true);

    try {
      if (_isSignUp) {
        try {
          final newUser = auth.signUp(
            fullName: _nameController.text,
            email: _emailController.text,
            phone: _phoneController.text,
            requestedRole: _selectedRole,
            password: _passwordController.text,
            customRoleId: _selectedCustomRoleId,
            customRoleName: _selectedCustomRoleName,
          );
          if (!mounted) return;
          setState(() {
            _isSubmitting = false;
            _justRegisteredUser = newUser;
          });
        } catch (e) {
          if (!mounted) return;
          setState(() {
            _isSubmitting = false;
            _errorMessage = auth.lastAuthError ?? e.toString();
          });
        }
        return;
      }

      final success = await auth.loginAsync(
        _identifierController.text,
        _passwordController.text,
      );

      if (!mounted) return;
      if (success) {
        TextInput.finishAutofillContext();
      } else {
        setState(() {
          _isSubmitting = false;
          _errorMessage =
              auth.lastAuthError ??
              'Unable to sign in. Verify your credentials and try again.';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage = auth.lastAuthError ?? 'Sign-in failed: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: Tooltip(
              message: 'Toggle Theme',
              child: Material(
                color: isDark
                    ? AppColors.darkCardElevated
                    : AppColors.lightCard,
                borderRadius: BorderRadius.circular(AppSizes.topActionRadius),
                child: InkWell(
                  onTap: auth.toggleTheme,
                  borderRadius: BorderRadius.circular(AppSizes.topActionRadius),
                  child: Container(
                    width: AppSizes.topActionButtonSize,
                    height: AppSizes.topActionButtonSize,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(
                        AppSizes.topActionRadius,
                      ),
                      border: Border.all(
                        color:
                            (isDark
                                    ? AppColors.darkBorder
                                    : AppColors.lightBorder)
                                .withValues(alpha: 0.7),
                        width: 0.8,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      auth.isDarkMode
                          ? Icons.light_mode_outlined
                          : Icons.dark_mode_outlined,
                      size: AppSizes.topActionIconSize,
                      color: isDark
                          ? AppColors.textLightPrimary
                          : AppColors.textDarkPrimary,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: _justRegisteredUser != null
                ? _buildPendingApprovalCard(isDark, _justRegisteredUser!)
                : _buildAuthCard(context, isDark, auth),
          ),
        ),
      ),
    );
  }

  Widget _buildAuthCard(BuildContext context, bool isDark, AuthProvider auth) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkCard : AppColors.lightCard,
        borderRadius: BorderRadius.circular(6.0),
        border: Border.all(
          color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.05),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: AutofillGroup(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Company Logo & Header
              Center(
                child: Image.asset(
                  AppConstants.logoPath,
                  height: 52,
                  errorBuilder: (context, error, stackTrace) => Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.brandPeach,
                          borderRadius: BorderRadius.circular(4.0),
                        ),
                        child: const Text(
                          'ASSIST',
                          style: TextStyle(
                            color: Colors.black,
                            fontWeight: FontWeight.w700,
                            fontSize: 20,
                            letterSpacing: 2,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Text(
                        'INTERIORS',
                        style: TextStyle(fontSize: 18, letterSpacing: 2.5),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 22),

              // Mode Selector Tabs (Sign In / Request Access)
              Container(
                decoration: BoxDecoration(
                  color: isDark
                      ? AppColors.darkCardElevated
                      : AppColors.lightBackground,
                  borderRadius: BorderRadius.circular(4.0),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: _isSubmitting
                            ? null
                            : () => setState(() {
                                _isSignUp = false;
                                _errorMessage = null;
                              }),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          decoration: BoxDecoration(
                            color: !_isSignUp
                                ? AppColors.brandPeach
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(4.0),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            'Staff Sign In',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                              color: !_isSignUp
                                  ? Colors.black
                                  : (isDark
                                        ? AppColors.textLightMuted
                                        : AppColors.textDarkMuted),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: GestureDetector(
                        onTap: _isSubmitting
                            ? null
                            : () => setState(() {
                                _isSignUp = true;
                                _errorMessage = null;
                              }),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          decoration: BoxDecoration(
                            color: _isSignUp
                                ? AppColors.brandPeach
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(4.0),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            'Request Access',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                              color: _isSignUp
                                  ? Colors.black
                                  : (isDark
                                        ? AppColors.textLightMuted
                                        : AppColors.textDarkMuted),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              if ((_errorMessage ?? (!_isSignUp ? auth.lastAuthError : null))
                  case final activeError?) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.error.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(4.0),
                    border: Border.all(
                      color: AppColors.error.withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.info_outline,
                        color: AppColors.error,
                        size: 19,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          activeError,
                          style: const TextStyle(
                            color: AppColors.error,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],

              if (_isSignUp) ...[
                TextFormField(
                  key: const Key('signup_name_field'),
                  controller: _nameController,
                  enabled: !_isSubmitting,
                  keyboardType: TextInputType.name,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.name],
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Full Name',
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                  validator: (val) => val == null || val.trim().isEmpty
                      ? 'Enter your full name'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('signup_email_field'),
                  controller: _emailController,
                  enabled: !_isSubmitting,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.email],
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'Email Address (Optional)',
                    prefixIcon: Icon(Icons.email_outlined),
                  ),
                  validator: (val) {
                    final clean = (val ?? '').trim();
                    if (clean.isNotEmpty &&
                        !AuthProvider.isValidEmailFormat(clean)) {
                      return 'Enter a valid email address';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('signup_phone_field'),
                  controller: _phoneController,
                  enabled: !_isSubmitting,
                  keyboardType: TextInputType.phone,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [AutofillHints.telephoneNumber],
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9+\- ]')),
                  ],
                  decoration: const InputDecoration(
                    labelText: 'Phone Number',
                    hintText: '10-digit mobile number',
                    prefixIcon: Icon(Icons.phone_outlined),
                  ),
                  validator: (val) {
                    if (val == null ||
                        AuthProvider.normalizePhone(val).length != 10) {
                      return 'Enter a valid 10-digit phone number';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
              ] else ...[
                TextFormField(
                  key: const Key('login_identifier_field'),
                  controller: _identifierController,
                  enabled: !_isSubmitting,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  autofillHints: const [
                    AutofillHints.username,
                    AutofillHints.email,
                    AutofillHints.telephoneNumber,
                  ],
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'Phone Number or Email',
                    prefixIcon: Icon(Icons.person_outline),
                  ),
                  validator: (val) {
                    final clean = (val ?? '').trim();
                    if (clean.isEmpty) {
                      return 'Enter your phone number or email';
                    }
                    final isEmail = clean.contains('@');
                    if (isEmail && !AuthProvider.isValidEmailFormat(clean)) {
                      return 'Enter a valid email address';
                    }
                    if (!isEmail &&
                        AuthProvider.normalizePhone(clean).length != 10) {
                      return 'Enter a valid 10-digit phone number or email';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
              ],

              if (_isSignUp) ...[
                QuickFadeDropdown<String>(
                  initialValue: _selectedCustomRoleId != null
                      ? 'custom:$_selectedCustomRoleId'
                      : 'builtin:${_selectedRole.name}',
                  decoration: const InputDecoration(
                    labelText: 'Requested Role',
                    prefixIcon: Icon(Icons.badge_outlined),
                  ),
                  items: [
                    ...UserRole.values
                        .where((r) => r != UserRole.proprietor)
                        .map((role) {
                          return DropdownMenuItem<String>(
                            value: 'builtin:${role.name}',
                            child: Text(role.title),
                          );
                        }),
                    ...auth.customRoles.map((custom) {
                      return DropdownMenuItem<String>(
                        value: 'custom:${custom.id}',
                        child: Text('${custom.name} (Custom)'),
                      );
                    }),
                  ],
                  onChanged: (val) {
                    if (val == null || _isSubmitting) return;
                    setState(() {
                      if (val.startsWith('custom:')) {
                        final id = val.substring('custom:'.length);
                        final match = auth.customRoles
                            .where((r) => r.id == id)
                            .toList();
                        if (match.isNotEmpty) {
                          _selectedCustomRoleId = match.first.id;
                          _selectedCustomRoleName = match.first.name;
                          _selectedRole = UserRole.supervisor;
                        }
                      } else if (val.startsWith('builtin:')) {
                        final name = val.substring('builtin:'.length);
                        _selectedCustomRoleId = null;
                        _selectedCustomRoleName = null;
                        _selectedRole = UserRole.values.firstWhere(
                          (r) => r.name == name,
                          orElse: () => UserRole.supervisor,
                        );
                      }
                    });
                  },
                ),
                const SizedBox(height: 12),
              ],

              TextFormField(
                key: const Key('login_password_field'),
                controller: _passwordController,
                enabled: !_isSubmitting,
                keyboardType: TextInputType.visiblePassword,
                textInputAction: _isSignUp
                    ? TextInputAction.next
                    : TextInputAction.done,
                autofillHints: [
                  _isSignUp
                      ? AutofillHints.newPassword
                      : AutofillHints.password,
                ],
                obscureText: _obscurePassword,
                autocorrect: false,
                onFieldSubmitted: (_) {
                  if (!_isSignUp) {
                    _handleSubmit();
                  }
                },
                decoration: InputDecoration(
                  labelText: 'Password',
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                    onPressed: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                  ),
                ),
                validator: (val) =>
                    val == null || val.length < AuthProvider.minPasswordLength
                    ? 'Password must be at least ${AuthProvider.minPasswordLength} characters'
                    : null,
              ),

              if (_isSignUp) ...[
                const SizedBox(height: 12),
                TextFormField(
                  key: const Key('signup_confirm_password_field'),
                  controller: _confirmPasswordController,
                  enabled: !_isSubmitting,
                  keyboardType: TextInputType.visiblePassword,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.newPassword],
                  obscureText: _obscurePassword,
                  autocorrect: false,
                  onFieldSubmitted: (_) => _handleSubmit(),
                  decoration: const InputDecoration(
                    labelText: 'Confirm Password',
                    prefixIcon: Icon(Icons.lock_person_outlined),
                  ),
                  validator: (val) {
                    if (val == null || val.isEmpty) {
                      return 'Confirm your password';
                    }
                    if (val != _passwordController.text) {
                      return 'Passwords do not match';
                    }
                    return null;
                  },
                ),
              ],

              const SizedBox(height: 16),

              // Submit Button
              SizedBox(
                height: 44,
                child: ElevatedButton(
                  key: const Key('auth_submit_btn'),
                  onPressed: _isSubmitting ? null : _handleSubmit,
                  child: _isSubmitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.black,
                          ),
                        )
                      : Text(
                          _isSignUp
                              ? 'Submit Request to Proprietor'
                              : 'Sign In',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPendingApprovalCard(bool isDark, AppUser user) {
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkCard : AppColors.lightCard,
        borderRadius: BorderRadius.circular(6.0),
        border: Border.all(
          color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
          width: 1,
        ),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.warning.withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.hourglass_top_rounded,
              color: AppColors.warning,
              size: 44,
            ),
          ),
          const SizedBox(height: 18),
          Text('Request Submitted', style: AppTypography.displaySmall(isDark)),
          const SizedBox(height: 10),
          Text(
            'Your request for ${user.fullName} (${user.effectiveRoleTitle}) has been submitted.',
            textAlign: TextAlign.center,
            style: AppTypography.titleMedium(isDark),
          ),
          const SizedBox(height: 8),
          Text(
            'You can sign in as soon as the Proprietor approves your account.',
            textAlign: TextAlign.center,
            style: AppTypography.bodySmall(isDark),
          ),
          const SizedBox(height: 22),
          ElevatedButton(
            onPressed: () {
              setState(() {
                _justRegisteredUser = null;
                _isSignUp = false;
              });
            },
            child: const Text('Back to Sign In'),
          ),
        ],
      ),
    );
  }
}
