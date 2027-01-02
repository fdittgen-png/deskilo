// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:share_plus/share_plus.dart';

import '../trace/trace_logger.dart';

part 'text_sharer.g.dart';

/// What became of a text a person wanted to share.
enum TextShareOutcome {
  /// It went to what the person picked, or to a share window that does not say what was picked.
  shared,

  /// The person closed the share window: nothing left the device.
  closed,

  /// The device has no way to share a text, or its way failed. The page says so and offers to copy.
  notPossible,
}

/// Hands a text to the platform share sheet and answers what became of it. It never throws.
typedef TextSharing = Future<TextShareOutcome> Function(String text);

/// Shares a text for a page that says what became of it. Where a browser has no share window the answer is
/// [TextShareOutcome.notPossible]: the package would open a mail program instead, which many a computer does not have, and
/// nothing would tell the page.
@Riverpod(keepAlive: true)
TextSharing textSharing(Ref ref) => (text) async {
  try {
    final result = await SharePlus.instance.share(ShareParams(text: text, mailToFallbackEnabled: false));
    return result.status == ShareResultStatus.dismissed ? TextShareOutcome.closed : TextShareOutcome.shared;
  } on Object catch (e, st) {
    TraceLogger.instance.warn('share', 'a text could not be shared', error: e, stackTrace: st);
    return TextShareOutcome.notPossible;
  }
};

/// Hands [text] to the platform share sheet.
typedef TextSharer = Future<void> Function(String text);

/// Injectable seam over `share_plus` text sharing so widget tests can
/// capture the exact message the app would share — the text twin of
/// [linkLauncherProvider] and [fileSaverProvider]. It does not say what
/// became of the text: a page that tells the person uses [textSharing].
@Riverpod(keepAlive: true)
TextSharer textSharer(Ref ref) =>
    (text) => SharePlus.instance.share(ShareParams(text: text));
