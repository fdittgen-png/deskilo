// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/trace/trace_logger.dart';
import '../../../profile/providers/profile_providers.dart';

/// Resolves occupant profile photos for the plan canvas (#618): takes
/// seat id → the photo path the occupant's profile names (only occupants
/// whose profile carries a photo) and hands the builder the decoded
/// images, seat by seat, as their downloads land. Decodes ONCE per photo
/// at marker size — the canvas repaints per frame and must never
/// re-decode.
class SeatPhotoLoader extends ConsumerStatefulWidget {
  const SeatPhotoLoader({
    required this.seatPhotoPaths,
    required this.builder,
    super.key,
  });

  /// Seat id → the occupant's photo path (`Profile.avatarPath`),
  /// pre-filtered to photo-carrying profiles; empty disables the whole
  /// machinery.
  final Map<String, String> seatPhotoPaths;

  final Widget Function(BuildContext, Map<String, ui.Image>) builder;

  @override
  ConsumerState<SeatPhotoLoader> createState() => _SeatPhotoLoaderState();
}

class _SeatPhotoLoaderState extends ConsumerState<SeatPhotoLoader> {
  /// Decoded marker bitmaps per photo path (occupants move seats; the
  /// decode follows the photo, not the chair).
  final _decoded = <String, ui.Image>{};
  final _decoding = <String>{};
  final _failed = <String>{};

  /// Decode at 3× the largest marker radius — crisp on the wall
  /// tablet, still tiny (a marker tops out at 16 px radius).
  static const _targetWidth = 96;

  Future<void> _decode(String path, Uint8List bytes) async {
    _decoding.add(path);
    try {
      final codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: _targetWidth,
      );
      final frame = await codec.getNextFrame();
      if (!mounted) {
        frame.image.dispose();
        return;
      }
      setState(() => _decoded[path] = frame.image);
    } on Object catch (e, st) {
      // A corrupt photo falls back to the initial marker — the canvas
      // must never fail on someone's upload; remembered so the build
      // never retries a hopeless decode in a loop.
      _failed.add(path);
      debugPrint('avatar decode failed: $e\n$st');
      TraceLogger.instance.warn('plan', 'avatar decode failed', error: e);
    } finally {
      _decoding.remove(path);
    }
  }

  @override
  void dispose() {
    for (final image in _decoded.values) {
      image.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    for (final path in {...widget.seatPhotoPaths.values}) {
      if (_decoded.containsKey(path) ||
          _decoding.contains(path) ||
          _failed.contains(path)) {
        continue;
      }
      final bytes = ref.watch(memberAvatarProvider(path)).value;
      if (bytes != null) unawaited(_decode(path, bytes));
    }
    return widget.builder(context, {
      for (final entry in widget.seatPhotoPaths.entries)
        entry.key: ?_decoded[entry.value],
    });
  }
}
