import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_sizes.dart';
import '../../utils/app_notification.dart';
import '../../widgets/studio_dialog.dart';
import 'pdf_file_utils.dart';

/// Modal dialog for previewing, saving to Downloads, and opening generated PDFs.
class PdfPreviewDialog extends StatefulWidget {
  final String title;
  final Future<Uint8List> Function() documentBuilder;

  const PdfPreviewDialog({
    super.key,
    required this.title,
    required this.documentBuilder,
  });

  @override
  State<PdfPreviewDialog> createState() => _PdfPreviewDialogState();
}

class _PdfPreviewDialogState extends State<PdfPreviewDialog> {
  final TransformationController _zoomController = TransformationController();
  double _zoomScale = 1.0;
  static const double _minZoom = 0.75;
  static const double _maxZoom = 4.0;

  Future<Uint8List>? _bytesFuture;
  Uint8List? _cachedBytes;
  String? _savedLocation;
  String? _savedFilePath;
  bool _isSaving = false;
  bool _isOpening = false;

  @override
  void initState() {
    super.initState();
    _zoomController.addListener(_onZoomChanged);
    _bytesFuture = _buildAndCacheBytes();
  }

  @override
  void dispose() {
    _zoomController.removeListener(_onZoomChanged);
    _zoomController.dispose();
    super.dispose();
  }

  void _onZoomChanged() {
    final nextScale = _zoomController.value.getMaxScaleOnAxis();
    if ((nextScale - _zoomScale).abs() > 0.01 && mounted) {
      setState(() => _zoomScale = nextScale);
    }
  }

  void _setZoom(double targetScale) {
    final clamped = targetScale.clamp(_minZoom, _maxZoom);
    _zoomController.value = Matrix4.diagonal3Values(clamped, clamped, 1.0);
    if (mounted) {
      setState(() => _zoomScale = clamped);
    }
  }

  Widget _buildZoomBar(bool isDark) {
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final fgColor = isDark
        ? AppColors.textLightPrimary
        : AppColors.textDarkPrimary;
    final pct = (_zoomScale * 100).round();

    return Container(
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: isDark ? AppColors.darkBackground : AppColors.lightBackground,
        border: Border(
          bottom: BorderSide(
            color: isDark ? AppColors.darkDivider : AppColors.lightDivider,
            width: 1,
          ),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Tooltip(
            message: 'Zoom Out',
            child: IconButton(
              key: const Key('pdf_zoom_out_btn'),
              onPressed: _zoomScale <= _minZoom + 0.01
                  ? null
                  : () => _setZoom(_zoomScale - 0.25),
              icon: const Icon(Icons.zoom_out_rounded, size: 18),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              color: fgColor,
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              borderRadius: AppSizes.borderRadiusSm,
              border: Border.all(color: borderColor, width: 0.8),
            ),
            child: Text(
              '$pct%',
              key: const Key('pdf_zoom_percent_label'),
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: fgColor,
              ),
            ),
          ),
          Tooltip(
            message: 'Zoom In',
            child: IconButton(
              key: const Key('pdf_zoom_in_btn'),
              onPressed: _zoomScale >= _maxZoom - 0.01
                  ? null
                  : () => _setZoom(_zoomScale + 0.25),
              icon: const Icon(Icons.zoom_in_rounded, size: 18),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              color: fgColor,
            ),
          ),
          if ((_zoomScale - 1.0).abs() > 0.02) ...[
            const SizedBox(width: 4),
            TextButton(
              key: const Key('pdf_zoom_reset_btn'),
              onPressed: () => _setZoom(1.0),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.brandPeach,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 28),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: const Text(
                'Reset',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<Uint8List> _buildAndCacheBytes() async {
    final bytes = await widget.documentBuilder();
    _cachedBytes = bytes;
    return bytes;
  }

  Future<Uint8List> _ensureBytes() {
    final cached = _cachedBytes;
    if (cached != null) return Future<Uint8List>.value(cached);
    return _bytesFuture ??= _buildAndCacheBytes();
  }

  Future<void> _handleSaveToDownloads() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);

    try {
      final bytes = _cachedBytes ?? await _ensureBytes();
      final cleanName = PdfFileUtils.sanitizeFileName(widget.title);
      final outcome = await PdfFileUtils.savePdfToDownloads(
        bytes: bytes,
        fileName: cleanName,
      );

      if (!mounted) return;

      if (outcome.saved) {
        final location = outcome.displayLocation ?? 'Downloads/$cleanName';
        setState(() {
          _savedLocation = location;
          _savedFilePath = outcome.filePath;
          _isSaving = false;
        });
        unawaited(HapticFeedback.lightImpact());
        PdfFileUtils.showExportSuccessSnackBar(
          context,
          displayLocation: location,
          bytes: bytes,
          fileName: cleanName,
          filePath: outcome.filePath,
        );
      } else {
        setState(() => _isSaving = false);
        if (!outcome.canceled) {
          AppNotification.show(
            context,
            message:
                outcome.errorMessage ??
                'Could not save PDF to Downloads. Please try again.',
            backgroundColor: AppColors.error,
          );
        }
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      AppNotification.show(
        context,
        message: 'Failed to save PDF: $e',
        backgroundColor: AppColors.error,
      );
    }
  }

  Future<void> _handleOpenInViewer() async {
    if (_isOpening) return;
    setState(() => _isOpening = true);

    try {
      final bytes = _cachedBytes ?? await _ensureBytes();
      final cleanName = PdfFileUtils.sanitizeFileName(widget.title);
      final opened = await PdfFileUtils.openPdfInViewer(
        bytes: bytes,
        fileName: cleanName,
        existingFilePath: _savedFilePath,
      );

      if (!mounted) return;
      setState(() => _isOpening = false);

      if (opened) {
        unawaited(HapticFeedback.selectionClick());
        AppNotification.show(
          context,
          message: 'Opened "${widget.title}" in PDF viewer.',
          backgroundColor: AppColors.info,
        );
      } else {
        unawaited(
          _FullScreenPdfViewerDialog.show(
            context,
            title: widget.title,
            bytes: bytes,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isOpening = false);
      final fallbackBytes = _cachedBytes;
      if (fallbackBytes != null) {
        unawaited(
          _FullScreenPdfViewerDialog.show(
            context,
            title: widget.title,
            bytes: fallbackBytes,
          ),
        );
      } else {
        AppNotification.show(
          context,
          message: 'Could not open PDF viewer: $e',
          backgroundColor: AppColors.error,
        );
      }
    }
  }

  Widget _buildPdfIconBadge() {
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: AppColors.brandPeach.withValues(alpha: 0.16),
        borderRadius: AppSizes.borderRadiusMd,
        border: Border.all(
          color: AppColors.brandPeach.withValues(alpha: 0.35),
          width: AppSizes.borderWidth,
        ),
      ),
      alignment: Alignment.center,
      child: const Icon(
        Icons.picture_as_pdf_rounded,
        color: AppColors.brandPeach,
        size: 18,
      ),
    );
  }

  Widget _buildSaveButton({
    required bool isCompact,
    Key buttonKey = const Key('pdf_save_downloads_btn'),
  }) {
    final bool isSaved = _savedLocation != null;
    final String label = _isSaving
        ? 'Saving...'
        : isSaved
        ? (isCompact ? 'Saved' : 'Saved to Downloads')
        : 'Save to Downloads';

    return SizedBox(
      height: AppSizes.topActionButtonSize,
      child: ElevatedButton.icon(
        key: buttonKey,
        onPressed: _isSaving ? null : _handleSaveToDownloads,
        icon: _isSaving
            ? const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.black,
                ),
              )
            : Icon(
                isSaved ? Icons.check_circle_rounded : Icons.download_rounded,
                size: 16,
              ),
        label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        style: ElevatedButton.styleFrom(
          backgroundColor: isSaved ? AppColors.success : AppColors.brandPeach,
          foregroundColor: isSaved ? Colors.white : Colors.black,
          elevation: 0,
          minimumSize: const Size(0, AppSizes.topActionButtonSize),
          maximumSize: const Size(
            double.infinity,
            AppSizes.topActionButtonSize,
          ),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.standard,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          shape: const RoundedRectangleBorder(
            borderRadius: AppSizes.borderRadiusMd,
          ),
          textStyle: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            height: 1.1,
          ),
        ),
      ),
    );
  }

  Widget _buildOpenViewerButton({
    required bool isDark,
    Key buttonKey = const Key('pdf_open_viewer_btn'),
  }) {
    final fgColor = isDark
        ? AppColors.textLightPrimary
        : AppColors.textDarkPrimary;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;

    return SizedBox(
      height: AppSizes.topActionButtonSize,
      child: OutlinedButton.icon(
        key: buttonKey,
        onPressed: _isOpening ? null : _handleOpenInViewer,
        icon: _isOpening
            ? SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: fgColor,
                ),
              )
            : const Icon(Icons.open_in_new_rounded, size: 16),
        label: Text(
          _isOpening ? 'Opening...' : 'Open in Viewer',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: fgColor,
          backgroundColor: isDark
              ? AppColors.darkCardElevated
              : AppColors.lightBackground,
          elevation: 0,
          side: BorderSide(color: borderColor, width: 1.0),
          minimumSize: const Size(0, AppSizes.topActionButtonSize),
          maximumSize: const Size(
            double.infinity,
            AppSizes.topActionButtonSize,
          ),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          visualDensity: VisualDensity.standard,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          shape: const RoundedRectangleBorder(
            borderRadius: AppSizes.borderRadiusMd,
          ),
          textStyle: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            height: 1.1,
          ),
        ),
      ),
    );
  }

  Widget _buildCloseButton(BuildContext context, {required bool isDark}) {
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;
    final iconColor = isDark
        ? AppColors.textLightSecondary
        : AppColors.textDarkSecondary;

    return SizedBox(
      width: AppSizes.topActionButtonSize,
      height: AppSizes.topActionButtonSize,
      child: Tooltip(
        message: 'Close',
        child: OutlinedButton(
          key: const Key('pdf_close_btn'),
          onPressed: () => Navigator.of(context).pop(),
          style: OutlinedButton.styleFrom(
            foregroundColor: iconColor,
            backgroundColor: isDark
                ? AppColors.darkCardElevated
                : AppColors.lightBackground,
            elevation: 0,
            padding: EdgeInsets.zero,
            side: BorderSide(color: borderColor, width: 1.0),
            minimumSize: const Size.square(AppSizes.topActionButtonSize),
            maximumSize: const Size.square(AppSizes.topActionButtonSize),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.standard,
            shape: const RoundedRectangleBorder(
              borderRadius: AppSizes.borderRadiusMd,
            ),
          ),
          child: const Icon(Icons.close_rounded, size: 18),
        ),
      ),
    );
  }

  Widget _buildTopBar(
    BuildContext context, {
    required bool isDark,
    required bool isCompact,
  }) {
    final titleColor = isDark
        ? AppColors.textLightPrimary
        : AppColors.textDarkPrimary;

    if (isCompact) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _buildPdfIconBadge(),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    widget.title,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                      height: 1.25,
                      color: titleColor,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                _buildCloseButton(context, isDark: isDark),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(child: _buildSaveButton(isCompact: true)),
                const SizedBox(width: 8),
                Expanded(child: _buildOpenViewerButton(isDark: isDark)),
              ],
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _buildPdfIconBadge(),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    widget.title,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 15.5,
                      height: 1.2,
                      color: titleColor,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _buildSaveButton(isCompact: false),
              const SizedBox(width: 8),
              _buildOpenViewerButton(isDark: isDark),
              const SizedBox(width: 8),
              _buildCloseButton(context, isDark: isDark),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cleanFileName = PdfFileUtils.sanitizeFileName(widget.title);

    return Dialog(
      backgroundColor: isDark ? AppColors.darkCard : AppColors.lightCard,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: AppSizes.borderRadiusMd,
        side: BorderSide(
          color: isDark ? AppColors.darkBorder : AppColors.lightBorder,
          width: AppSizes.borderWidth,
        ),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 880, maxHeight: 740),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isCompact = constraints.maxWidth < 640;

            return Column(
              children: [
                _buildTopBar(context, isDark: isDark, isCompact: isCompact),
                Divider(
                  height: 1,
                  thickness: 1,
                  color: isDark
                      ? AppColors.darkDivider
                      : AppColors.lightDivider,
                ),
                _buildZoomBar(isDark),
                Expanded(
                  child: InteractiveViewer(
                    transformationController: _zoomController,
                    minScale: _minZoom,
                    maxScale: _maxZoom,
                    panEnabled: true,
                    scaleEnabled: true,
                    boundaryMargin: const EdgeInsets.all(48),
                    child: PdfPreview(
                      build: (_) => _ensureBytes(),
                      canChangeOrientation: false,
                      canChangePageFormat: false,
                      canDebug: false,
                      pdfFileName: cleanFileName,
                    actionBarTheme: PdfActionBarTheme(
                      backgroundColor: isDark
                          ? AppColors.darkBackground
                          : AppColors.lightBackground,
                      iconColor: isDark
                          ? AppColors.textLightPrimary
                          : AppColors.textDarkPrimary,
                      elevation: 0,
                      height: 44,
                    ),
                    loadingWidget: const Center(
                      child: CircularProgressIndicator(),
                    ),
                    onError: (context, error) {
                      return Center(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.all(16),
                          child: Container(
                            constraints: const BoxConstraints(maxWidth: 460),
                            padding: const EdgeInsets.all(24),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? AppColors.darkBackground
                                  : AppColors.lightBackground,
                              borderRadius: AppSizes.borderRadiusMd,
                              border: Border.all(
                                color: isDark
                                    ? AppColors.darkBorder
                                    : AppColors.lightBorder,
                              ),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(16),
                                  decoration: BoxDecoration(
                                    color: AppColors.brandPeach.withValues(
                                      alpha: 0.15,
                                    ),
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    Icons.picture_as_pdf_rounded,
                                    size: 44,
                                    color: AppColors.brandPeach,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  widget.title,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  'Document ready for export. Save directly to your Downloads folder or open in your PDF viewer.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: isDark
                                        ? AppColors.textLightSecondary
                                        : AppColors.textDarkSecondary,
                                  ),
                                ),
                                const SizedBox(height: 20),
                                Wrap(
                                  alignment: WrapAlignment.center,
                                  spacing: 10,
                                  runSpacing: 10,
                                  children: [
                                    _buildSaveButton(
                                      isCompact: false,
                                      buttonKey: const Key(
                                        'pdf_fallback_save_btn',
                                      ),
                                    ),
                                    _buildOpenViewerButton(
                                      isDark: isDark,
                                      buttonKey: const Key(
                                        'pdf_fallback_open_btn',
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Full-screen interactive zoomable PDF viewer fallback when no external OS/browser
/// viewer is registered in the current environment.
class _FullScreenPdfViewerDialog extends StatefulWidget {
  final String title;
  final Uint8List bytes;

  const _FullScreenPdfViewerDialog({required this.title, required this.bytes});

  static Future<void> show(
    BuildContext context, {
    required String title,
    required Uint8List bytes,
  }) {
    return showStudioDialog<void>(
      context: context,
      builder: (_) => _FullScreenPdfViewerDialog(title: title, bytes: bytes),
    );
  }

  @override
  State<_FullScreenPdfViewerDialog> createState() =>
      _FullScreenPdfViewerDialogState();
}

class _FullScreenPdfViewerDialogState
    extends State<_FullScreenPdfViewerDialog> {
  final TransformationController _zoomController = TransformationController();

  @override
  void dispose() {
    _zoomController.dispose();
    super.dispose();
  }

  void _resetZoom() {
    _zoomController.value = Matrix4.identity();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.lightBorder;

    return Dialog(
      key: const Key('pdf_fullscreen_viewer_dialog'),
      backgroundColor: isDark ? AppColors.darkBackground : AppColors.lightCard,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.all(10),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: AppSizes.borderRadiusMd,
        side: BorderSide(color: borderColor, width: AppSizes.borderWidth),
      ),
      child: SizedBox(
        width: double.infinity,
        height: double.infinity,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.picture_as_pdf_rounded,
                    color: AppColors.brandPeach,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: AppSizes.topActionButtonSize,
                    child: OutlinedButton.icon(
                      onPressed: _resetZoom,
                      icon: const Icon(Icons.zoom_out_map_rounded, size: 15),
                      label: const Text('Reset Zoom'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(
                          0,
                          AppSizes.topActionButtonSize,
                        ),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        side: BorderSide(color: borderColor),
                        shape: const RoundedRectangleBorder(
                          borderRadius: AppSizes.borderRadiusMd,
                        ),
                        textStyle: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: AppSizes.topActionButtonSize,
                    height: AppSizes.topActionButtonSize,
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        padding: EdgeInsets.zero,
                        minimumSize: const Size.square(
                          AppSizes.topActionButtonSize,
                        ),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        side: BorderSide(color: borderColor),
                        shape: const RoundedRectangleBorder(
                          borderRadius: AppSizes.borderRadiusMd,
                        ),
                      ),
                      child: const Icon(Icons.close_rounded, size: 18),
                    ),
                  ),
                ],
              ),
            ),
            Divider(
              height: 1,
              thickness: 1,
              color: isDark ? AppColors.darkDivider : AppColors.lightDivider,
            ),
            Expanded(
              child: InteractiveViewer(
                transformationController: _zoomController,
                minScale: 0.75,
                maxScale: 4.0,
                child: PdfPreview(
                  build: (_) async => widget.bytes,
                  useActions: false,
                  canChangeOrientation: false,
                  canChangePageFormat: false,
                  canDebug: false,
                  maxPageWidth: 1080,
                  onError: (context, _) => Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        '${widget.title} (${(widget.bytes.length / 1024).toStringAsFixed(1)} KB PDF)',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
