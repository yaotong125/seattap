import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/services/chat_download_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/utils/formatters.dart';
import '../../model/flyer_chat_mapper.dart';

/// WhatsApp-style full-screen image viewer supporting pinch/pan zoom,
/// double-tap zoom, tap-to-toggle overlay chrome, and direct device download.
class FullScreenImageViewerPage extends ConsumerStatefulWidget {
  const FullScreenImageViewerPage({
    super.key,
    required this.heroTag,
    required this.source,
    required this.senderName,
    this.sentAt,
    this.fileName,
    this.mimeType,
    this.caption,
  });

  final String heroTag;
  final String source;
  final String senderName;
  final DateTime? sentAt;
  final String? fileName;
  final String? mimeType;
  final String? caption;

  @override
  ConsumerState<FullScreenImageViewerPage> createState() => _FullScreenImageViewerPageState();
}

class _FullScreenImageViewerPageState extends ConsumerState<FullScreenImageViewerPage> {
  final TransformationController _transformCtrl = TransformationController();
  bool _showChrome = true;
  bool _isDownloading = false;

  @override
  void dispose() {
    _transformCtrl.dispose();
    super.dispose();
  }

  void _toggleZoom() {
    final currentScale = _transformCtrl.value.getMaxScaleOnAxis();
    if (currentScale > 1.2) {
      _transformCtrl.value = Matrix4.identity();
    } else {
      _transformCtrl.value = Matrix4.diagonal3Values(2.4, 2.4, 1.0);
    }
  }

  Future<void> _downloadImage() async {
    if (_isDownloading) return;
    setState(() => _isDownloading = true);

    final downloader = ref.read(chatDownloadServiceProvider);
    final outcome = await downloader.saveImage(
      source: widget.source,
      fileName: widget.fileName ?? '',
      mimeType: widget.mimeType,
    );

    if (!mounted) return;
    setState(() => _isDownloading = false);

    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    if (outcome.saved) {
      messenger.showSnackBar(
        SnackBar(
          margin: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, 76),
          content: Text('Saved to ${outcome.displayLocation ?? 'Pictures/SeatTap'}'),
          action: outcome.contentUri == null
              ? null
              : SnackBarAction(
                  label: 'Open',
                  textColor: AppColors.white,
                  onPressed: () {
                    downloader.openSavedUri(
                      outcome.contentUri!,
                      mimeType: widget.mimeType ?? 'image/*',
                    );
                  },
                ),
        ),
      );
    } else {
      messenger.showSnackBar(
        SnackBar(
          margin: const EdgeInsets.fromLTRB(Gap.lg, 0, Gap.lg, 76),
          content: Text(outcome.error ?? 'Could not download image.'),
        ),
      );
    }
  }

  ImageProvider _resolveImageProvider() {
    final custom = FlyerChatMapper.resolveCustomImageProvider(widget.source);
    if (custom != null) return custom;
    return NetworkImage(widget.source);
  }

  @override
  Widget build(BuildContext context) {
    final timeText = widget.sentAt == null ? '' : Fmt.time(widget.sentAt!.toLocal());

    return Scaffold(
      backgroundColor: AppColors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          GestureDetector(
            onTap: () => setState(() => _showChrome = !_showChrome),
            onDoubleTap: _toggleZoom,
            child: InteractiveViewer(
              transformationController: _transformCtrl,
              minScale: 1.0,
              maxScale: 4.0,
              child: Center(
                child: Hero(
                  tag: widget.heroTag,
                  child: Image(
                    image: _resolveImageProvider(),
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.broken_image_outlined, color: AppColors.grayTertiary, size: 44),
                        SizedBox(height: Gap.sm),
                        Text(
                          'Unable to load image',
                          style: TextStyle(color: AppColors.white, fontSize: 14),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),

          // Top WhatsApp-style scrim & action bar
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: IgnorePointer(
              ignoring: !_showChrome,
              child: AnimatedOpacity(
                opacity: _showChrome ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 180),
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xB8000000), Color(0x00000000)],
                    ),
                  ),
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: Gap.sm, vertical: Gap.xs),
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: 'Back',
                            icon: const Icon(Icons.arrow_back_rounded, color: AppColors.white),
                            onPressed: () => Navigator.of(context).pop(),
                          ),
                          const SizedBox(width: Gap.xs),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  widget.senderName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: AppColors.white,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (timeText.isNotEmpty)
                                  Text(
                                    timeText,
                                    style: TextStyle(
                                      color: AppColors.white.withValues(alpha: 0.78),
                                      fontSize: 12,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          IconButton(
                            key: const ValueKey('fullscreen-image-download'),
                            tooltip: 'Download image',
                            onPressed: _isDownloading ? null : _downloadImage,
                            icon: _isDownloading
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: AppColors.white,
                                    ),
                                  )
                                : const Icon(Icons.download_rounded, color: AppColors.white),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),

          // Optional caption overlay at bottom
          if (widget.caption != null && widget.caption!.trim().isNotEmpty)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: IgnorePointer(
                ignoring: !_showChrome,
                child: AnimatedOpacity(
                  opacity: _showChrome ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 180),
                  child: DecoratedBox(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [Color(0xB8000000), Color(0x00000000)],
                      ),
                    ),
                    child: SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(Gap.xl, Gap.lg, Gap.xl, Gap.lg),
                        child: Text(
                          widget.caption!.trim(),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: AppColors.white,
                            fontSize: 14,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
