// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 S7 -- Me's peek: one item looked at without leaving the page. On a desk it is a panel at the end edge that
// glides in, the page still in view beside it; on a phone it is a tall sheet. Esc, a tap beside it or its own Back
// closes it. It opens through the app's modal gates (showAppDialog, showAppSheet), so it opens once however many
// times it is asked for while it is open.
import 'package:flutter/material.dart';

import '../../../../core/ui/adaptive/window_class.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/open_modal.dart';
import 'me_tokens.dart';

abstract final class MePeek {
  /// How much of a phone's height the sheet may take: the page's top stays in view.
  // content-fit: the sheet leaves the page's header visible above it
  static const double sheetHeightFactor = 0.92;

  /// How far the panel glides in from, as a share of its width.
  // content-fit: a short glide reads as "from the side" without crossing the page
  static const double glide = 0.2;

  /// Shows [builder]'s content in the peek; answers what it is closed with.
  static Future<T?> show<T>(
    BuildContext context, {
    required WidgetBuilder builder,
  }) => WindowClass.of(context).atLeast(WindowClass.expanded)
      ? showAppDialog<T>(
          context: context,
          builder: (dialog) => _Panel(child: builder(dialog)),
        )
      : showAppSheet<T>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          showDragHandle: true,
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * sheetHeightFactor,
          ),
          builder: (sheet) => SizedBox(
            key: const ValueKey('me-peek'),
            // a page in the sheet (its own Scaffold) needs a height to lay out in
            height: MediaQuery.sizeOf(sheet).height * sheetHeightFactor,
            child: builder(sheet),
          ),
        );
}

/// The desk's peek: a panel at the end edge, gliding in (at once under reduced motion).
class _Panel extends StatelessWidget {
  const _Panel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = MeTokens.of(context);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: Padding(
        padding: const EdgeInsets.all(MeLayout.dockInset),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: MePeek.glide, end: 0),
          duration: MeMotion.standardOf(context),
          curve: MeMotion.standardCurve,
          builder: (_, shift, panel) => FractionalTranslation(
            translation: Offset(rtl ? -shift : shift, 0),
            child: panel,
          ),
          child: Container(
            key: const ValueKey('me-peek'),
            width: MeLayout.peekWidth,
            height: double.infinity,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: MeRadius.panelAll,
              boxShadow: MeElevation.e3(t),
            ),
            // a dialog route gives no Material: the page inside brings its own Scaffold
            child: child,
          ),
        ),
      ),
    );
  }
}
