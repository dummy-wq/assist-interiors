import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:assist_interiors_dashboard/core/theme/app_colors.dart';
import 'package:assist_interiors_dashboard/core/theme/app_sizes.dart';

/// A dropdown selector wrapper that:
/// 1. Immediately dismisses the software keyboard and waits for the viewport
///    to restore to regular dimensions BEFORE displaying the dropdown, so the
///    menu comfortably expands downwards rather than being squeezed upwards.
/// 2. Replaces the default Material 300ms "red carpet" expansion animation
///    with a clean, crisp, instantaneous fade-in (100ms) and fade-out (90ms).
/// 3. Maintains full finder compatibility with existing tests targeting
///    [DropdownButtonFormField].
class QuickFadeDropdown<T> extends StatelessWidget {
  final T? value;
  final T? initialValue;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final InputDecoration? decoration;
  final Widget? icon;
  final Color? dropdownColor;
  final bool isExpanded;
  final BorderRadius? borderRadius;
  final double? menuMaxHeight;
  final FormFieldValidator<T>? validator;
  final TextStyle? style;
  final bool Function(T value)? canRemoveItem;
  final ValueChanged<T>? onRemoveItem;

  const QuickFadeDropdown({
    super.key,
    this.value,
    this.initialValue,
    required this.items,
    required this.onChanged,
    this.decoration,
    this.icon,
    this.dropdownColor,
    this.isExpanded = true,
    this.borderRadius,
    this.menuMaxHeight,
    this.validator,
    this.style,
    this.canRemoveItem,
    this.onRemoveItem,
  });

  @override
  Widget build(BuildContext context) {
    return _QuickFadeDropdownBody<T>(
      value: value,
      initialValue: initialValue,
      items: items,
      onChanged: onChanged,
      decoration: decoration,
      icon: icon,
      dropdownColor: dropdownColor,
      isExpanded: isExpanded,
      borderRadius: borderRadius,
      menuMaxHeight: menuMaxHeight,
      validator: validator,
      style: style,
      canRemoveItem: canRemoveItem,
      onRemoveItem: onRemoveItem,
    );
  }
}

class _QuickFadeDropdownBody<T> extends StatefulWidget {
  final T? value;
  final T? initialValue;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final InputDecoration? decoration;
  final Widget? icon;
  final Color? dropdownColor;
  final bool isExpanded;
  final BorderRadius? borderRadius;
  final double? menuMaxHeight;
  final FormFieldValidator<T>? validator;
  final TextStyle? style;
  final bool Function(T value)? canRemoveItem;
  final ValueChanged<T>? onRemoveItem;

  const _QuickFadeDropdownBody({
    super.key,
    this.value,
    this.initialValue,
    required this.items,
    required this.onChanged,
    this.decoration,
    this.icon,
    this.dropdownColor,
    this.isExpanded = true,
    this.borderRadius,
    this.menuMaxHeight,
    this.validator,
    this.style,
    this.canRemoveItem,
    this.onRemoveItem,
  });

  @override
  State<_QuickFadeDropdownBody<T>> createState() =>
      _QuickFadeDropdownBodyState<T>();
}

class _QuickFadeDropdownBodyState<T> extends State<_QuickFadeDropdownBody<T>> {
  bool _isOpen = false;

  Future<void> _handleTap() async {
    if (widget.onChanged == null || widget.items.isEmpty) return;
    if (_isOpen) return;

    // 1. If software keyboard is open or a TextField is focused, dismiss it first
    final currentInsets = MediaQuery.of(context).viewInsets.bottom;
    final primaryFocus = FocusManager.instance.primaryFocus;
    final hasFocus = primaryFocus != null && primaryFocus.hasFocus;
    final keyboardOpen = currentInsets > 0;

    if (hasFocus || keyboardOpen) {
      FocusScope.of(context).unfocus();
      FocusManager.instance.primaryFocus?.unfocus();
      unawaited(SystemChannels.textInput.invokeMethod('TextInput.hide'));

      if (keyboardOpen) {
        // Wait for keyboard dismissal animation to complete and viewport to restore regular height
        await Future.delayed(const Duration(milliseconds: 180));
        if (!mounted) return;
      }
    }

    final RenderBox? renderBox = context.findRenderObject() as RenderBox?;
    if (renderBox == null || !renderBox.hasSize) return;

    final Offset offset = renderBox.localToGlobal(Offset.zero);
    final Rect buttonRect = Rect.fromLTWH(
      offset.dx,
      offset.dy,
      renderBox.size.width,
      renderBox.size.height,
    );

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final effectiveValue = widget.value ?? widget.initialValue;

    _isOpen = true;
    try {
      final T? selected = await Navigator.of(context).push<T>(
        _QuickFadePopupRoute<T>(
          buttonRect: buttonRect,
          items: widget.items,
          selectedValue: effectiveValue,
          dropdownColor: widget.dropdownColor,
          borderRadius: widget.borderRadius,
          isDark: isDark,
          menuMaxHeight: widget.menuMaxHeight,
          canRemoveItem: widget.canRemoveItem,
          onRemoveItem: widget.onRemoveItem,
          capturedThemes: InheritedTheme.capture(
            from: context,
            to: Navigator.of(context).context,
          ),
        ),
      );

      if (selected != null && widget.onChanged != null) {
        widget.onChanged!(selected);
      }
    } finally {
      _isOpen = false;
    }
  }

  InputDecoration? _stripLabelDecoration(InputDecoration? dec) {
    if (dec == null || (dec.labelText == null && dec.label == null)) {
      return dec;
    }
    return InputDecoration(
      icon: dec.icon,
      iconColor: dec.iconColor,
      labelStyle: dec.labelStyle,
      floatingLabelStyle: dec.floatingLabelStyle,
      helperText: dec.helperText,
      helperStyle: dec.helperStyle,
      hintText: dec.hintText,
      hintStyle: dec.hintStyle,
      errorText: dec.errorText,
      errorStyle: dec.errorStyle,
      floatingLabelBehavior: dec.floatingLabelBehavior,
      floatingLabelAlignment: dec.floatingLabelAlignment,
      isCollapsed: dec.isCollapsed,
      isDense: dec.isDense,
      contentPadding: dec.contentPadding,
      prefixIcon: dec.prefixIcon,
      prefixIconConstraints: dec.prefixIconConstraints,
      prefix: dec.prefix,
      prefixText: dec.prefixText,
      prefixStyle: dec.prefixStyle,
      prefixIconColor: dec.prefixIconColor,
      suffixIcon: dec.suffixIcon,
      suffix: dec.suffix,
      suffixText: dec.suffixText,
      suffixStyle: dec.suffixStyle,
      suffixIconColor: dec.suffixIconColor,
      suffixIconConstraints: dec.suffixIconConstraints,
      counter: dec.counter,
      counterText: dec.counterText,
      counterStyle: dec.counterStyle,
      filled: dec.filled,
      fillColor: dec.fillColor,
      focusColor: dec.focusColor,
      hoverColor: dec.hoverColor,
      errorBorder: dec.errorBorder,
      focusedBorder: dec.focusedBorder,
      focusedErrorBorder: dec.focusedErrorBorder,
      disabledBorder: dec.disabledBorder,
      enabledBorder: dec.enabledBorder,
      border: dec.border,
      enabled: dec.enabled,
      semanticCounterText: dec.semanticCounterText,
      alignLabelWithHint: dec.alignLabelWithHint,
      constraints: dec.constraints,
    );
  }

  @override
  Widget build(BuildContext context) {
    final effectiveValue = widget.value ?? widget.initialValue;
    final dec = widget.decoration;
    final Widget? aboveLabel = dec?.label ??
        (dec?.labelText != null
            ? Text(
                dec!.labelText!,
                style: dec.labelStyle ??
                    Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
              )
            : null);

    final dropdownStack = Stack(
      alignment: Alignment.centerLeft,
      children: [
        IgnorePointer(
          ignoring: true,
          child: DropdownButtonFormField<T>(
            key: ValueKey<T?>(effectiveValue),
            initialValue: effectiveValue,
            items: widget.items,
            onChanged: widget.onChanged != null ? (_) {} : null,
            decoration: _stripLabelDecoration(dec),
            icon:
                widget.icon ??
                const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: AppColors.brandPeach,
                ),
            dropdownColor: widget.dropdownColor,
            isExpanded: widget.isExpanded,
            borderRadius: widget.borderRadius ?? AppSizes.borderRadiusMd,
            validator: widget.validator,
            style: widget.style,
          ),
        ),
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _handleTap,
          ),
        ),
      ],
    );

    if (aboveLabel == null) return dropdownStack;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        aboveLabel,
        const SizedBox(height: 6),
        dropdownStack,
      ],
    );
  }
}

class _QuickFadePopupRoute<T> extends PopupRoute<T> {
  _QuickFadePopupRoute({
    required this.buttonRect,
    required this.items,
    required this.selectedValue,
    required this.dropdownColor,
    required this.borderRadius,
    required this.isDark,
    required this.menuMaxHeight,
    required this.capturedThemes,
    this.canRemoveItem,
    this.onRemoveItem,
  });

  final Rect buttonRect;
  final List<DropdownMenuItem<T>> items;
  final T? selectedValue;
  final Color? dropdownColor;
  final BorderRadius? borderRadius;
  final bool isDark;
  final double? menuMaxHeight;
  final CapturedThemes capturedThemes;
  final bool Function(T value)? canRemoveItem;
  final ValueChanged<T>? onRemoveItem;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 100);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 90);

  @override
  bool get barrierDismissible => true;

  @override
  Color? get barrierColor => Colors.transparent;

  @override
  String? get barrierLabel => 'Dismiss dropdown';

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return FadeTransition(
      opacity: CurvedAnimation(
        parent: animation,
        curve: Curves.easeOut,
        reverseCurve: Curves.easeIn,
      ),
      child: child,
    );
  }

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) {
    return capturedThemes.wrap(
      _QuickFadeMenu<T>(
        buttonRect: buttonRect,
        items: items,
        selectedValue: selectedValue,
        dropdownColor: dropdownColor,
        borderRadius: borderRadius,
        isDark: isDark,
        menuMaxHeight: menuMaxHeight,
        canRemoveItem: canRemoveItem,
        onRemoveItem: onRemoveItem,
      ),
    );
  }
}

class _QuickFadeMenu<T> extends StatefulWidget {
  const _QuickFadeMenu({
    required this.buttonRect,
    required this.items,
    required this.selectedValue,
    required this.dropdownColor,
    required this.borderRadius,
    required this.isDark,
    required this.menuMaxHeight,
    this.canRemoveItem,
    this.onRemoveItem,
  });

  final Rect buttonRect;
  final List<DropdownMenuItem<T>> items;
  final T? selectedValue;
  final Color? dropdownColor;
  final BorderRadius? borderRadius;
  final bool isDark;
  final double? menuMaxHeight;
  final bool Function(T value)? canRemoveItem;
  final ValueChanged<T>? onRemoveItem;

  @override
  State<_QuickFadeMenu<T>> createState() => _QuickFadeMenuState<T>();
}

class _QuickFadeMenuState<T> extends State<_QuickFadeMenu<T>> {
  late List<DropdownMenuItem<T>> _visibleItems;

  @override
  void initState() {
    super.initState();
    _visibleItems = List<DropdownMenuItem<T>>.from(widget.items);
  }

  @override
  Widget build(BuildContext context) {
    final mediaQuery = MediaQuery.of(context);
    final screenSize = mediaQuery.size;
    final padding = mediaQuery.padding;

    final double availableHeightBelow =
        screenSize.height - widget.buttonRect.bottom - padding.bottom - 12.0;
    final double availableHeightAbove =
        widget.buttonRect.top - padding.top - 12.0;

    final double desiredHeight = _visibleItems.length * 46.0 + 10.0;
    final double maxHeightLimit = widget.menuMaxHeight ?? 360.0;
    final double computedMaxHeight = math.min(desiredHeight, maxHeightLimit);

    final double menuTop;
    final double menuHeight;

    if (availableHeightBelow >= computedMaxHeight) {
      menuTop = widget.buttonRect.bottom + 4.0;
      menuHeight = computedMaxHeight;
    } else if (availableHeightAbove >= computedMaxHeight) {
      menuHeight = computedMaxHeight;
      menuTop = math.max(
        padding.top + 8.0,
        widget.buttonRect.top - menuHeight - 4.0,
      );
    } else if (availableHeightBelow >= availableHeightAbove) {
      menuTop = widget.buttonRect.bottom + 4.0;
      menuHeight = math.max(80.0, availableHeightBelow);
    } else {
      menuHeight = math.max(80.0, availableHeightAbove);
      menuTop = math.max(
        padding.top + 8.0,
        widget.buttonRect.top - menuHeight - 4.0,
      );
    }

    final double maxAllowedWidth = math.max(0.0, screenSize.width - 8.0);
    final double menuWidth = math.min(widget.buttonRect.width, maxAllowedWidth);
    double menuLeft = widget.buttonRect.left;

    if (menuLeft + menuWidth > screenSize.width - 4.0) {
      menuLeft = screenSize.width - 4.0 - menuWidth;
    }
    if (menuLeft < 4.0) {
      menuLeft = 4.0;
    }

    final BorderRadius effectiveRadius =
        widget.borderRadius ?? AppSizes.menuBorderRadius;
    final Color bgColor =
        widget.dropdownColor ??
        (widget.isDark ? AppColors.darkCardElevated : AppColors.lightCard);
    final Color borderColor = widget.isDark
        ? AppColors.darkBorder
        : AppColors.lightBorder;

    return Stack(
      children: [
        Positioned(
          left: menuLeft,
          top: menuTop,
          width: menuWidth,
          child: DecoratedBox(
            key: const Key('quick_fade_dropdown_menu_surface'),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: effectiveRadius,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(
                    alpha: widget.isDark ? 0.48 : 0.14,
                  ),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: effectiveRadius,
              child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  borderRadius: effectiveRadius,
                  border: Border.all(color: borderColor, width: 1.0),
                ),
                child: Material(
                  color: Colors.transparent,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: menuHeight),
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(vertical: 5.0),
                      shrinkWrap: true,
                      itemCount: _visibleItems.length,
                      separatorBuilder: (context, index) => Divider(
                        height: 1,
                        thickness: 0.5,
                        indent: 12,
                        endIndent: 12,
                        color: widget.isDark
                            ? AppColors.darkDivider.withValues(alpha: 0.7)
                            : AppColors.lightDivider,
                      ),
                      itemBuilder: (context, index) {
                        final item = _visibleItems[index];
                        final isSelected = item.value == widget.selectedValue;
                        final itemValue = item.value;
                        final isRemovable =
                            itemValue != null &&
                            (widget.canRemoveItem?.call(itemValue) ?? false);

                        return Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5.0,
                            vertical: 1.5,
                          ),
                          child: InkWell(
                            borderRadius: AppSizes.menuItemBorderRadius,
                            onTap: () {
                              Navigator.of(context).pop(item.value);
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10.0,
                                vertical: 10.5,
                              ),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? (widget.isDark
                                          ? AppColors.brandPeach.withValues(
                                              alpha: 0.15,
                                            )
                                          : AppColors.brandPeach.withValues(
                                              alpha: 0.10,
                                            ))
                                    : Colors.transparent,
                                borderRadius: AppSizes.menuItemBorderRadius,
                              ),
                              child: Row(
                                children: [
                                  Expanded(child: item.child),
                                  if (isSelected) ...[
                                    const SizedBox(width: 8),
                                    const Icon(
                                      Icons.check_rounded,
                                      size: 16,
                                      color: AppColors.brandPeach,
                                    ),
                                  ],
                                  if (isRemovable) ...[
                                    const SizedBox(width: 6),
                                    Tooltip(
                                      message: 'Remove custom entry',
                                      child: InkWell(
                                        key: Key(
                                          'remove_custom_option_$itemValue',
                                        ),
                                        borderRadius: AppSizes.borderRadiusSm,
                                        onTap: () {
                                          widget.onRemoveItem?.call(itemValue);
                                          setState(() {
                                            _visibleItems.removeAt(index);
                                          });
                                        },
                                        child: Padding(
                                          padding: const EdgeInsets.all(4.0),
                                          child: Icon(
                                            Icons.close_rounded,
                                            size: 15,
                                            color: AppColors.error.withValues(
                                              alpha: 0.85,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
