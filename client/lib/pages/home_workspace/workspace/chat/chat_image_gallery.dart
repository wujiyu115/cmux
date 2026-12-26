import 'package:flutter/material.dart';

import '../../../../l10n/l10n_extensions.dart';
import '../../../../services/chat/chat_image_pipeline.dart';
import '../../../../services/chat/chat_image_source.dart';
import 'chat_image_thumbnail.dart';
import 'chat_image_viewer.dart';

/// The images of one message: a wrapped row of bounded thumbnails that opens
/// [ChatImageViewer] on tap.
///
/// Only the first [maxVisible] tiles are mounted; the rest stay reachable
/// through the viewer (the last tile carries a `+N` badge). Every tile shares
/// [pipeline], so an image-dense conversation is bounded by the pipeline's
/// concurrency and cache budgets instead of the message length.
class ChatImageGallery extends StatelessWidget {
  const ChatImageGallery({
    super.key,
    required this.sources,
    this.thumbnailSize = 132,
    this.maxVisible = 6,
    this.spacing = 8,
    this.pipeline,
  });

  final List<ChatImageSource> sources;
  final double thumbnailSize;
  final int maxVisible;
  final double spacing;

  /// Defaults to [ChatImagePipeline.shared].
  final ChatImagePipeline? pipeline;

  @override
  Widget build(BuildContext context) {
    if (sources.isEmpty) return const SizedBox.shrink();
    final limit = maxVisible < 1 ? sources.length : maxVisible;
    final visible = sources.length > limit ? limit : sources.length;
    final hidden = sources.length - visible;

    return Wrap(
      spacing: spacing,
      runSpacing: spacing,
      children: [
        for (var i = 0; i < visible; i++)
          _GalleryTile(
            source: sources[i],
            size: thumbnailSize,
            pipeline: pipeline,
            badge: i == visible - 1 && hidden > 0 ? hidden : null,
            onTap: () => showChatImagePreview(
              context,
              sources: sources,
              initialIndex: i,
              pipeline: pipeline,
            ),
          ),
      ],
    );
  }
}

class _GalleryTile extends StatelessWidget {
  const _GalleryTile({
    required this.source,
    required this.size,
    required this.pipeline,
    required this.onTap,
    this.badge,
  });

  final ChatImageSource source;
  final double size;
  final ChatImagePipeline? pipeline;
  final VoidCallback onTap;
  final int? badge;

  @override
  Widget build(BuildContext context) {
    final thumbnail = ChatImageThumbnail(
      source: source,
      width: size,
      height: size,
      maxSide: size,
      pipeline: pipeline,
      semanticLabel: source.name,
      onTap: onTap,
    );
    final count = badge;
    if (count == null) return thumbnail;
    return Stack(
      children: [
        thumbnail,
        Positioned(
          right: 4,
          bottom: 4,
          child: IgnorePointer(
            child: Tooltip(
              message: context.l10n.chatImageGalleryMore,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  child: Text(
                    '+$count',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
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
