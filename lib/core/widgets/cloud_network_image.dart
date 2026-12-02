import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Displays a network image from Firebase Storage.
/// On Flutter Web (CanvasKit), uses a native HTML `<img>` element via
/// [HtmlElementView.fromTagName] so images load even when bucket CORS is not
/// configured for `localhost`.
class CloudNetworkImage extends StatelessWidget {
  final String url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final Widget Function(BuildContext, Object, StackTrace?)? errorBuilder;

  const CloudNetworkImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.errorBuilder,
  });

  /// Returns true when at least one local file, base64 payload, or remote URL
  /// can render an image preview.
  static bool hasAttachmentSource({
    String? localPath,
    String? base64Data,
    String? networkUrl,
  }) {
    if (localPath != null &&
        localPath.isNotEmpty &&
        !localPath.startsWith('http') &&
        !kIsWeb &&
        File(localPath).existsSync()) {
      return true;
    }
    if (base64Data != null && base64Data.isNotEmpty) return true;
    if (networkUrl != null && networkUrl.isNotEmpty) return true;
    return false;
  }

  /// Resolves an image widget from local path, base64 data, or cloud URL.
  static Widget? buildAttachment({
    String? localPath,
    String? base64Data,
    String? networkUrl,
    double? width,
    double? height,
    BoxFit fit = BoxFit.cover,
  }) {
    if (localPath != null &&
        localPath.isNotEmpty &&
        !localPath.startsWith('http') &&
        !kIsWeb &&
        File(localPath).existsSync()) {
      return Image.file(
        File(localPath),
        width: width,
        height: height,
        fit: fit,
      );
    }
    if (base64Data != null && base64Data.isNotEmpty) {
      try {
        return Image.memory(
          base64Decode(base64Data),
          width: width,
          height: height,
          fit: fit,
        );
      } catch (_) {}
    }
    if (networkUrl != null && networkUrl.isNotEmpty) {
      return CloudNetworkImage(
        url: networkUrl,
        width: width,
        height: height,
        fit: fit,
      );
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) {
      return SizedBox(
        width: width,
        height: height,
        child: HtmlElementView.fromTagName(
          tagName: 'img',
          onElementCreated: (Object element) {
            final dynamic img = element;
            img.src = url;
            img.style.width = '100%';
            img.style.height = '100%';
            img.style.objectFit = fit == BoxFit.contain ? 'contain' : 'cover';
            img.style.display = 'block';
          },
        ),
      );
    }

    return Image.network(
      url,
      width: width,
      height: height,
      fit: fit,
      gaplessPlayback: true,
      errorBuilder: errorBuilder,
    );
  }
}
