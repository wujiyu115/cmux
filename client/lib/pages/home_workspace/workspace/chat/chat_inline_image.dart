import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../../services/chat/chat_image_source.dart';
import 'chat_image_gallery.dart';

/// Only data already embedded in the transcript may become an image.
/// Bound the Base64 step separately from the native decoder's queue.
class ChatInlineImage extends StatefulWidget {
  const ChatInlineImage({super.key, required this.data, required this.label});
  final String data;
  final String label;

  @override
  State<ChatInlineImage> createState() => _ChatInlineImageState();
}

ChatImageSource? _parseInline(String data) {
  final image = ChatImageSource.tryParse(data);
  // Resolve the content key on the worker as well for large screenshots.
  if (image != null && image.key.isNotEmpty) return image;
  return null;
}

class _ChatInlineImageState extends State<ChatInlineImage> {
  static final _queue = <_ChatInlineImageState>{};
  static int _running = 0;
  ChatImageSource? _image;
  int _epoch = 0;
  bool _requested = false;
  bool _failed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _schedule();
  }

  @override
  void didUpdateWidget(ChatInlineImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.data != widget.data) {
      _reset();
      _schedule();
    }
  }

  void _reset() {
    _queue.remove(this);
    _epoch++;
    _requested = _failed = false;
    _image = null;
  }

  void _schedule() {
    if (!TickerMode.valuesOf(context).enabled) {
      _reset();
      return;
    }
    if (_requested) return;
    _requested = true;
    final data = widget.data;
    if (!data.startsWith('data:image/') ||
        data.length > ChatImageSource.maxEncodedLength ||
        _queue.length >= 24) {
      _failed = true;
      return;
    }
    _queue.add(this);
    _drain();
  }

  static void _drain() {
    while (_running < 2 && _queue.isNotEmpty) {
      final next = _queue.first;
      _queue.remove(next);
      _running++;
      unawaited(next._load(next._epoch, next.widget.data));
    }
  }

  Future<void> _load(int epoch, String data) async {
    ChatImageSource? image;
    try {
      image = await compute(
        _parseInline,
        data,
        debugLabel: 'Chat inline image',
      );
    } on Object {
      image = null;
    } finally {
      _running--;
      _drain();
    }
    if (!mounted || epoch != _epoch) return;
    setState(() {
      _image = image;
      _failed = image == null;
    });
  }

  @override
  void dispose() {
    _reset();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) {
      return widget.label.isEmpty
          ? const Icon(Icons.broken_image_outlined)
          : Text(widget.label);
    }
    return SizedBox(
      width: 132,
      height: 132,
      child: _image == null
          ? null
          : Semantics(
              label: widget.label,
              child: ChatImageGallery(sources: [_image!]),
            ),
    );
  }
}
