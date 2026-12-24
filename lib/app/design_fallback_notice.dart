// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Tells the person that a business's own design could not be printed and that
// another one was used, on whatever page is open: beside `PdfGlyphGapNoticeHost`
// in the app's builder, so that no screen that prints has to remember it.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/l10n/context_l10n.dart';
import '../core/ui/app_snack.dart';
import '../features/money/presentation/design_fallbacks.dart';
import 'page_opening.dart';

/// The page on which a design is repaired.
const String _designer = '/report-editor';

/// Listens to [DesignFallbacks] and says them once the documents are made.
class DesignFallbackNoticeHost extends StatefulWidget {
  const DesignFallbackNoticeHost({
    required this.router,
    required this.child,
    this.fallbacks,
    super.key,
  });

  /// Whose navigator gives the notice a page to show on, and which opens the
  /// designer.
  final GoRouter router;

  /// The page tree, returned untouched.
  final Widget child;

  /// The holder to listen to; null is the app's [designFallbacks].
  final DesignFallbacks? fallbacks;

  /// How long the host waits after the last report. The documents of a batch
  /// are laid out one after the other, each in well under a second: waiting
  /// that long says it once for all of them.
  static const settle = Duration(seconds: 1);

  @override
  State<DesignFallbackNoticeHost> createState() => _DesignFallbackNoticeHostState();
}

/// Waits for the reports to stop, then shows the one notice.
class _DesignFallbackNoticeHostState extends State<DesignFallbackNoticeHost> {
  late final DesignFallbacks _fallbacks = widget.fallbacks ?? designFallbacks;
  Timer? _wait;

  @override
  void initState() {
    super.initState();
    _fallbacks.addListener(_held);
  }

  @override
  void dispose() {
    _wait?.cancel();
    _fallbacks.removeListener(_held);
    super.dispose();
  }

  /// Restarts the wait on every report; see [DesignFallbackNoticeHost.settle].
  void _held() {
    _wait?.cancel();
    _wait = Timer(DesignFallbackNoticeHost.settle, _say);
  }

  /// Says it on the open page: with the way to the designer for whoever may
  /// open it, else as a fact about the business. Without a page yet it stays
  /// held and is said with the next one.
  void _say() {
    final at = widget.router.routerDelegate.navigatorKey.currentContext;
    if (!mounted || at == null || !at.mounted) return;
    if (!_fallbacks.take()) return;
    final l10n = at.l10n;
    final mayDesign = pageOpens(at, _designer);
    // A passing notice, queued: one that waits for the person would be taken
    // away by the "Saved to ..." of the same document.
    AppSnack.info(
      at,
      mayDesign ? l10n.reportOwnDesignNotPrinted : l10n.reportBusinessDesignNotPrinted,
      action: mayDesign
          ? SnackBarAction(
              key: const ValueKey('design-fallback-open'),
              label: l10n.reportOpenEditor,
              onPressed: () => unawaited(widget.router.push<void>(_designer)),
            )
          : null,
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
