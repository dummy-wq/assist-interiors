import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/permissions/app_permissions.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/app_sizes.dart';
import '../../../core/services/storage_service.dart';
import '../../../core/utils/app_notification.dart';
import '../../../core/utils/currency_utils.dart';
import '../../../core/widgets/app_modal_sheet.dart';
import '../../../core/widgets/quick_fade_dropdown.dart';
import '../../auth/state/auth_provider.dart';
import '../../dashboard/widgets/mobile_action_sheets.dart';

class AddExpenseSheet {
  AddExpenseSheet._();

  static const List<String> _categories = [
    'Site Execution',
    'Materials & Hardware',
    'Site Labour',
    'Transport & Logistics',
    'Studio Overhead',
  ];

  static void show(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context, listen: false);
    if (!AppPermissions.canManageAccounts(
      auth.currentRole,
      user: auth.currentUser,
    )) {
      AppNotification.show(
        context,
        message: 'Action restricted: Only Accounts & Proprietor can create outgoing payments.',
      );
      return;
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final titleController = TextEditingController();
    final amountController = TextEditingController();
    final vendorController = TextEditingController();

    final storedProjects = StorageService.getProjects();
    final projectNames = <String>{
      for (final p in storedProjects)
        if ((p['name'] ?? '').toString().trim().isNotEmpty)
          p['name'].toString().trim(),
      for (final name in AppConstants.preExistingProjects)
        if (name.trim().isNotEmpty) name.trim(),
      'General Studio',
    }.toList();

    String selectedProject = projectNames.first;
    String selectedCategory = _categories.first;

    showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? AppColors.darkCard : AppColors.lightCard,
      shape: AppSizes.sheetShape,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return AnimatedPadding(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: AppSizes.sheetBottomPadding(context),
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: AppColors.brandPeach.withValues(
                                    alpha: 0.15,
                                  ),
                                  borderRadius: BorderRadius.circular(4.0),
                                ),
                                child: const Icon(
                                  Icons.receipt_long_rounded,
                                  color: AppColors.brandPeach,
                                  size: 20,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    'Add Outgoing',
                                    style: AppTypography.titleLarge(isDark),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: titleController,
                      keyboardType: TextInputType.text,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        label: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'Expense Description (e.g. Hardware fittings, Petty cash)',
                          ),
                        ),
                        prefixIcon: Icon(Icons.description_outlined),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: QuickFadeDropdown<String>(
                            value: selectedProject,
                            isExpanded: true,
                            borderRadius: AppSizes.menuBorderRadius,
                            decoration: const InputDecoration(
                              labelText: 'Project',
                              prefixIcon: Icon(
                                Icons.apartment_rounded,
                                size: 18,
                              ),
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 11,
                              ),
                            ),
                            items: [
                              for (final p in projectNames)
                                DropdownMenuItem(
                                  value: p,
                                  child: Text(
                                    p,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12.5),
                                  ),
                                ),
                            ],
                            onChanged: (val) {
                              if (val != null) {
                                setModalState(() => selectedProject = val);
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: QuickFadeDropdown<String>(
                            value: selectedCategory,
                            isExpanded: true,
                            borderRadius: AppSizes.menuBorderRadius,
                            decoration: const InputDecoration(
                              labelText: 'Category',
                              prefixIcon: Icon(
                                Icons.category_outlined,
                                size: 18,
                              ),
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 11,
                              ),
                            ),
                            items: [
                              for (final c in _categories)
                                DropdownMenuItem(
                                  value: c,
                                  child: Text(
                                    c,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12.5),
                                  ),
                                ),
                            ],
                            onChanged: (val) {
                              if (val != null) {
                                setModalState(() => selectedCategory = val);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: amountController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                      ],
                      decoration: const InputDecoration(
                        label: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text('Amount (₹)'),
                        ),
                        prefixIcon: Icon(Icons.currency_rupee_rounded),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: vendorController,
                      keyboardType: TextInputType.name,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(
                        label: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text('Paid To / Vendor'),
                        ),
                        prefixIcon: Icon(Icons.store_outlined),
                      ),
                    ),
                    const SizedBox(height: 20),
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.brandPeach,
                        foregroundColor: Colors.black,
                      ),
                      onPressed: () {
                        final title = titleController.text.trim();
                        final amountRaw = amountController.text.trim();
                        final vendor = vendorController.text.trim();
                        if (title.isEmpty) return;

                        final parsedAmt = CurrencyUtils.parseAmount(amountRaw);
                        final formattedAmt = parsedAmt > 0
                            ? CurrencyUtils.formatInr(parsedAmt)
                            : (amountRaw.isNotEmpty ? '₹ $amountRaw' : '₹ 0');

                        final matchedProject = storedProjects
                            .cast<Map<String, dynamic>?>()
                            .firstWhere(
                              (p) =>
                                  p != null &&
                                  (p['name'] ?? '').toString().trim() ==
                                      selectedProject,
                              orElse: () => null,
                            );

                        final newExpense = <String, dynamic>{
                          'id': 'EXP-${DateTime.now().millisecondsSinceEpoch}',
                          'title': title,
                          'project': selectedProject,
                          if (matchedProject?['id'] != null)
                            'projectId': matchedProject!['id'],
                          'category': selectedCategory,
                          'amount': formattedAmt,
                          'direction': 'outgoing',
                          'source': 'accounts',
                          'vendor': vendor.isNotEmpty
                              ? vendor
                              : 'Direct Site Purchase',
                          'date': DateFormat('dd MMM yyyy')
                              .format(DateTime.now()),
                          'status': 'Approved',
                          'color': AppColors.warning,
                        };
                        final allExpenses = StorageService.getExpenses();
                        allExpenses.insert(0, newExpense);
                        StorageService.saveExpenses(allExpenses);
                        MobileActionSheets.expenseCreatedNotifier.value =
                            newExpense;

                        Navigator.pop(context);
                        AppNotification.show(
                          context,
                          message: 'Expense "$title" recorded in ledger!',
                          backgroundColor: AppColors.success,
                        );
                      },
                      icon: const Icon(Icons.check_circle_outline_rounded),
                      label: const Text(
                        'Save Outgoing',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}
